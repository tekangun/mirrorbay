namespace MirrorBay;

static class Program
{
    [STAThread]
    static void Main()
    {
        ApplicationConfiguration.Initialize();
        using var opened = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\MirrorBay.Open", out var first);
        if (!first) { opened.Set(); return; }   // already running: it shows its windows

        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
        Application.ThreadException += (_, e) => MessageBox.Show(e.Exception.Message, "MirrorBay", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
        var ui = SynchronizationContext.Current!;
        var app = new App();
        var wait = ThreadPool.RegisterWaitForSingleObject(opened, (_, _) => ui.Post(_ => app.Open(), null), null, Timeout.Infinite, false);
        Application.Run(app);
        wait.Unregister(null);
    }
}
