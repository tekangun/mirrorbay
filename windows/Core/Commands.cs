using System.Diagnostics;
using System.Text.RegularExpressions;

namespace MirrorBay;

/// What the commands need from the app around them.
interface IFeedback
{
    void Notify(string text, string title);
    void Alert(string text);
    void CopyImage(string file);
    void Reveal(string file);
}

/// Things to do with one device; the side panel and the menus call these.
sealed partial class Commands(Adb adb, IFeedback ui, string saveDir)
{
    const string RemoteRecording = "/sdcard/mirrorbay-recording.mp4";
    readonly Dictionary<string, (Device Device, Task Done)> recordings = [];   // by hardware serial, UI thread only

    public event Action? RecordingChanged;
    public bool IsRecording(Device d) => recordings.ContainsKey(d.Hw);

    public Task Key(Device d, string key) => adb.Shell(d.Serial, "input keyevent KEYCODE_" + key);
    public Task Notifications(Device d) => adb.Shell(d.Serial, "cmd statusbar expand-notifications");
    public Task QuickSettings(Device d) => adb.Shell(d.Serial, "cmd statusbar expand-settings");
    public Task AutoRotate(Device d) => adb.Shell(d.Serial, "wm user-rotation free");
    public Task Reboot(Device d) => adb.On(d.Serial, 15_000, "reboot");
    public Task PowerOff(Device d) => adb.Shell(d.Serial, "svc power shutdown || reboot -p", 15_000);

    /// With a PIN this brings up the PIN pad.
    public Task Unlock(Device d) => adb.Shell(d.Serial, "input keyevent KEYCODE_WAKEUP; sleep 0.4; wm dismiss-keyguard");

    // ── Rotation ──

    /// Orientation 0–3 of the phone's own display in `dumpsys input` output.
    public static int? ParseOrientation(string text) =>
        Orientation().Match(text) is { Success: true } m ? m.Groups[1].Value[0] - '0' : null;

    async Task<int?> CurrentOrientation(Device d) =>
        ParseOrientation((await adb.Shell(d.Serial, "dumpsys input")).Text);

    /// Turns the device as if by hand: locks the rotation one step from where it is now (left =
    /// counter-clockwise). Screens that only work one way stay as they are; then the rotation
    /// setting goes back to what it was.
    public async Task Rotate(Device d, bool left)
    {
        var now = await CurrentOrientation(d) ?? 0;
        var before = (await adb.Shell(d.Serial, "wm user-rotation")).Text.Trim();   // "free" or "lock N"
        await adb.Shell(d.Serial, $"wm user-rotation lock {(now + (left ? 1 : 3)) % 4}");
        for (var i = 0; i < 6; i++)
        {
            await Task.Delay(300);
            if (await CurrentOrientation(d) is { } o && o != now) return;
        }
        if (RotationSetting().IsMatch(before)) await adb.Shell(d.Serial, "wm user-rotation " + before);
        ui.Notify(Lang.L("This screen doesn't rotate: the open app (or home screen) only works in one orientation.",
                         "Bu ekran dönmüyor: açık uygulama (ya da ana ekran) yalnızca tek yönde çalışıyor."), d.Name);
    }

    // ── Screenshot and recording ──

    string NewFile(string name, string extension)
    {
        Directory.CreateDirectory(saveDir);
        return Path.Combine(saveDir, $"{name} {DateTime.Now:yyyy-MM-dd HH.mm.ss}.{extension}");
    }

    /// Some phones print a warning before the image: start at the PNG signature.
    public static byte[]? PngIn(byte[] data)
    {
        ReadOnlySpan<byte> signature = [0x89, (byte)'P', (byte)'N', (byte)'G', 0x0D, 0x0A, 0x1A, 0x0A];
        var at = data.AsSpan().IndexOf(signature);
        return at < 0 ? null : data[at..];
    }

    public async Task Screenshot(Device d)
    {
        var png = PngIn((await adb.On(d.Serial, 20_000, "exec-out", "screencap", "-p")).Out);
        if (png == null) { ui.Alert(Lang.L("Couldn't take a screenshot.", "Ekran görüntüsü alınamadı.")); return; }
        var file = NewFile(d.Name, "png");
        await File.WriteAllBytesAsync(file, png);
        ui.CopyImage(file);
        ui.Notify(Lang.L($"Saved and copied to clipboard: {Path.GetFileName(file)}",
                         $"Kaydedildi ve panoya kopyalandı: {Path.GetFileName(file)}"), d.Name);
    }

    public async Task ToggleRecording(Device d)
    {
        if (recordings.TryGetValue(d.Hw, out var r)) { await StopRecorder(r.Device); return; }
        recordings[d.Hw] = (d, Record(d));
        RecordingChanged?.Invoke();
    }

    Task StopRecorder(Device d) => adb.Shell(d.Serial, "pkill -INT screenrecord");

    /// Runs until the recording is stopped or the phone ends it (3 minutes), then fetches the file.
    async Task Record(Device d)
    {
        try
        {
            await adb.Shell(d.Serial, "rm -f " + RemoteRecording);
            ui.Notify(Lang.L("Screen recording started (3 min max). Press the record button again to stop.",
                             "Ekran kaydı başladı (en fazla 3 dk). Durdurmak için kayıt düğmesine tekrar bas."), d.Name);
            await adb.Shell(d.Serial, "screenrecord --bit-rate 8000000 " + RemoteRecording, 60 * 60_000);
            await Task.Delay(1000);
            var file = NewFile($"{d.Name} {Lang.L("recording", "kayıt")}", "mp4");
            var pull = await adb.On(d.Serial, 10 * 60_000, "pull", RemoteRecording, file);
            if (pull.Code != 0)
            {
                ui.Alert(Lang.L("Couldn't fetch the recording.", "Kayıt dosyası alınamadı.") + "\n\n" + pull.All);
                return;
            }
            await adb.Shell(d.Serial, "rm -f " + RemoteRecording);
            ui.Notify(Lang.L($"Recording saved: {Path.GetFileName(file)}", $"Kayıt kaydedildi: {Path.GetFileName(file)}"), d.Name);
            ui.Reveal(file);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { ui.Alert(e.Message); }
        finally
        {
            recordings.Remove(d.Hw);
            RecordingChanged?.Invoke();
        }
    }

    /// Before quitting: save what is being recorded.
    public async Task FinishRecordings()
    {
        var running = recordings.Values.ToList();
        if (running.Count == 0) return;
        await Task.WhenAll(running.Select(r => StopRecorder(r.Device)));
        await Task.WhenAny(Task.WhenAll(running.Select(r => r.Done)), Task.Delay(30_000));
    }

    // ── APK ──

    public async Task InstallApk(Device d, string file)
    {
        var name = Path.GetFileName(file);
        ui.Notify(Lang.L($"Installing: {name}", $"Yükleniyor: {name}"), d.Name);
        var r = await adb.On(d.Serial, 10 * 60_000, "install", "-r", "-d", file);
        if (r.All.Contains("Success")) ui.Notify(Lang.L($"Installed: {name}", $"Yüklendi: {name}"), d.Name);
        else ui.Alert(Lang.L("Install failed:", "Yüklenemedi:") + "\n" + string.Join("\n", r.All.Split('\n').TakeLast(3)));
    }

    [GeneratedRegex(@"Viewport INTERNAL[^\n]*?orientation=([0-3])")]
    private static partial Regex Orientation();
    [GeneratedRegex(@"^(free|lock [0-3])$")]
    private static partial Regex RotationSetting();
}
