using System.Diagnostics;

namespace MirrorBay;

/// A running scrcpy window with its side panel.
sealed class Mirror(Device device, bool screenOff, Process process)
{
    public Device Device { get; } = device;
    public bool ScreenOff { get; } = screenOff;
    public Process Process { get; } = process;
    public DateTime Started { get; } = DateTime.Now;
    public Queue<string> Output { get; } = new();
    public TaskCompletionSource Ended { get; } = new();
    public bool Closing;
    public IntPtr Window;
    public PanelForm? Panel;
    public IntPtr Hook;
    public Native.WinEventProc? HookProc;   // kept here so that it isn't collected while hooked
}

/// Starts, follows and stops the mirror windows. Used from the UI thread only.
sealed class Mirrors : IDisposable
{
    readonly Scrcpy scrcpy;
    readonly Store store;
    readonly Commands commands;
    readonly IFeedback ui;
    readonly Action<Func<Task>> act;
    readonly Action<Device, Control> showMenu;
    readonly SynchronizationContext context = SynchronizationContext.Current!;
    readonly Dictionary<string, Mirror> running = [];   // by hardware serial
    readonly System.Windows.Forms.Timer timer = new() { Interval = 200 };
    int ticks;

    public Mirrors(Scrcpy scrcpy, Store store, Commands commands, IFeedback ui, Action<Func<Task>> act, Action<Device, Control> showMenu)
    {
        (this.scrcpy, this.store, this.commands, this.ui, this.act, this.showMenu) = (scrcpy, store, commands, ui, act, showMenu);
        commands.RecordingChanged += () =>
        {
            foreach (var m in running.Values) m.Panel?.SetRecording(commands.IsRecording(m.Device));
        };
        timer.Tick += (_, _) => Tick();
        timer.Start();
    }

    public bool Any => running.Count > 0;
    public Mirror? Of(Device d) => running.GetValueOrDefault(d.Hw);

    public void Start(Device d, bool? screenOff = null)
    {
        if (Of(d) is { } open) { if (open.Window != 0) Native.Activate(open.Window); return; }
        var off = screenOff ?? !store.KeepScreenOn(d.Hw);
        var frame = store.LoadFrame(d.Hw);
        // Ignore a position that is no longer on any screen
        if (frame != null && !Screen.AllScreens.Any(s => s.WorkingArea.Contains(frame.X + 50, frame.Y + 10))) frame = null;

        var info = Exec.Info(scrcpy.Exe, Scrcpy.Arguments(d, off, frame));
        info.RedirectStandardOutput = info.RedirectStandardError = true;
        info.Environment["ADB"] = scrcpy.AdbExe;
        var p = new Process { StartInfo = info, EnableRaisingEvents = true };
        var m = new Mirror(d, off, p);
        void Line(object _, DataReceivedEventArgs e)
        {
            if (e.Data == null) return;
            lock (m.Output) { m.Output.Enqueue(e.Data); if (m.Output.Count > 200) m.Output.Dequeue(); }
        }
        p.OutputDataReceived += Line;
        p.ErrorDataReceived += Line;
        p.Exited += (_, _) => context.Post(_ => Ended(m), null);
        running[d.Hw] = m;
        try { p.Start(); }
        catch (System.ComponentModel.Win32Exception e) { running.Remove(d.Hw); ui.Alert(e.Message); return; }
        p.BeginOutputReadLine();
        p.BeginErrorReadLine();
    }

    void Ended(Mirror m)
    {
        if (running.GetValueOrDefault(m.Device.Hw) == m) running.Remove(m.Device.Hw);
        if (m.Hook != 0) Native.UnhookWinEvent(m.Hook);
        m.Panel?.Dispose();
        string[] output;
        lock (m.Output) output = [.. m.Output];
        try { File.WriteAllLines(store.Log, output); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        // It never got a window: say why
        if (!m.Closing && m.Window == 0)
            ui.Alert(Lang.L($"Couldn't mirror {m.Device.Name}.", $"{m.Device.Name} yansıtılamadı.") + "\n\n"
                     + string.Join("\n", output.Where(l => l.Contains("ERROR")).DefaultIfEmpty(output.LastOrDefault() ?? "").TakeLast(4)));
        m.Process.Dispose();
        m.Ended.TrySetResult();
    }

    void Tick()
    {
        ticks++;
        foreach (var m in running.Values.ToList())
        {
            if (m.Window == 0 && !Attach(m)) continue;
            m.Panel!.Follow();
            if (ticks % 10 == 0) SaveFrame(m);
        }
    }

    bool Attach(Mirror m)
    {
        try { m.Window = Native.WindowOf(m.Process.Id); }
        catch (InvalidOperationException) { return false; }
        if (m.Window == 0) return false;
        m.Panel = new PanelForm(m.Window, m.ScreenOff, commands, m.Device, act,
            () => act(() => Restart(m.Device, !m.ScreenOff)), at => showMenu(m.Device, at));
        // Follow every move as it happens; the timer only catches the rest (order, minimizing)
        m.HookProc = (_, _, hwnd, idObject, _, _, _) =>
        {
            if (hwnd == m.Window && idObject == 0 && m.Panel is { IsDisposed: false } p) p.Follow();
        };
        m.Hook = Native.SetWinEventHook(Native.EVENT_OBJECT_LOCATIONCHANGE, Native.EVENT_OBJECT_LOCATIONCHANGE,
                                        0, m.HookProc, (uint)m.Process.Id, 0, 0);
        return true;
    }

    void SaveFrame(Mirror m)
    {
        if (!Native.IsWindowVisible(m.Window) || Native.IsIconic(m.Window) || Native.IsZoomed(m.Window)) return;
        var c = Native.Client(m.Window);
        if (c.Width < 150 || c.Height < 150 || c == Screen.FromRectangle(c).Bounds) return;
        var f = new Frame(c.X, c.Y, c.Width, c.Height);
        if (f != store.LoadFrame(m.Device.Hw)) store.SaveFrame(m.Device.Hw, f);
    }

    /// Closes the window like its close button does, or ends the process if that doesn't work.
    public async Task Stop(Mirror m)
    {
        m.Closing = true;
        if (m.Window != 0) Native.Close(m.Window);
        if (m.Window == 0 || await Task.WhenAny(m.Ended.Task, Task.Delay(3000)) != m.Ended.Task)
        {
            try { m.Process.Kill(); } catch (InvalidOperationException) { } catch (System.ComponentModel.Win32Exception) { }
            await Task.WhenAny(m.Ended.Task, Task.Delay(2000));
        }
    }

    public Task StopAll() => Task.WhenAll(running.Values.ToList().Select(Stop));

    /// Switching the phone's screen on or off needs a new scrcpy session.
    public async Task Restart(Device d, bool screenOff)
    {
        if (Of(d) is { } m) { if (m.Closing) return; await Stop(m); }
        Start(d, screenOff);
        if (screenOff) return;
        // The old session locked the phone when it closed
        await Task.Delay(2500);
        await commands.Key(d, "WAKEUP");
    }

    public void ShowAll()
    {
        foreach (var m in running.Values) if (m.Window != 0) Native.Activate(m.Window);
    }

    public void Dispose() => timer.Dispose();
}
