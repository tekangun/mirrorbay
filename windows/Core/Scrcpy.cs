using System.IO.Compression;
using System.Security.Cryptography;

namespace MirrorBay;

/// Finds scrcpy (its Windows package brings adb along), or downloads the official release.
sealed record Scrcpy(string Exe, string AdbExe)
{
    // To update: change all three; the SHA-256 is in scrcpy's release notes (doc/windows.md)
    const string Version = "5.2";
    const string Sha256 = "f5f70ed1f7fa09577f1b6d79743623bfd52f325c5e4d3c37eec6771d8234e0fa";
    public const string Url = $"https://github.com/Genymobile/scrcpy/releases/download/v{Version}/scrcpy-win64-v{Version}.zip";

    static string Home => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MirrorBay", "scrcpy");

    public static Scrcpy? Find()
    {
        var path = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)
            .Select(d => d.Trim().Trim('"')).Where(d => d.Length > 0).ToList();
        foreach (var dir in new[] { Path.Combine(Home, $"scrcpy-win64-v{Version}") }.Concat(path))
        {
            try
            {
                var exe = Path.Combine(dir, "scrcpy.exe");
                if (!File.Exists(exe)) continue;
                // winget puts a link on the PATH. scoop and choco put a launcher there that starts
                // another process; those have no scrcpy-server next to them and are skipped.
                exe = File.ResolveLinkTarget(exe, true)?.FullName ?? exe;
                var real = Path.GetDirectoryName(exe)!;
                if (!File.Exists(Path.Combine(real, "scrcpy-server"))) continue;
                var adb = new[] { real }.Concat(path).Select(d => Path.Combine(d, "adb.exe")).FirstOrDefault(File.Exists);
                if (adb != null) return new(exe, adb);
            }
            catch (Exception e) when (e is IOException or ArgumentException or UnauthorizedAccessException) { }
        }
        return null;
    }

    /// Downloads, checks and unpacks scrcpy. Throws when anything is not as expected.
    public static async Task Download(IProgress<int> progress, CancellationToken cancel)
    {
        Directory.CreateDirectory(Home);
        var zip = Path.Combine(Home, "download.zip");
        var unpacked = Path.Combine(Home, "unpack");
        try
        {
            using var http = new HttpClient();
            using var response = await http.GetAsync(Url, HttpCompletionOption.ResponseHeadersRead, cancel);
            response.EnsureSuccessStatusCode();
            var total = response.Content.Headers.ContentLength ?? 0;
            await using (var from = await response.Content.ReadAsStreamAsync(cancel))
            await using (var to = File.Create(zip))
            {
                var chunk = new byte[128 * 1024];
                long done = 0;
                int n;
                while ((n = await from.ReadAsync(chunk, cancel)) > 0)
                {
                    await to.WriteAsync(chunk.AsMemory(0, n), cancel);
                    done += n;
                    if (total > 0) progress.Report((int)(done * 100 / total));
                }
            }
            await using (var file = File.OpenRead(zip))
            {
                var hash = Convert.ToHexStringLower(await SHA256.HashDataAsync(file, cancel));
                if (hash != Sha256)
                    throw new InvalidDataException(Lang.L("The downloaded file is not the expected one; it was not used.",
                                                          "İnen dosya beklenen dosya değil; kullanılmadı."));
            }
            // Unpack aside, then move into place: a half-unpacked folder is never taken for scrcpy
            if (Directory.Exists(unpacked)) Directory.Delete(unpacked, true);
            await Task.Run(() => ZipFile.ExtractToDirectory(zip, unpacked), cancel);
            var folder = $"scrcpy-win64-v{Version}";
            var target = Path.Combine(Home, folder);
            if (Directory.Exists(target)) Directory.Delete(target, true);
            Directory.Move(Path.Combine(unpacked, folder), target);
        }
        finally
        {
            try { File.Delete(zip); if (Directory.Exists(unpacked)) Directory.Delete(unpacked, true); }
            catch (IOException) { }
        }
    }

    /// Limited bit rate and size keep wireless mirroring smooth. With the phone's screen off it stays
    /// dark while you use it from the PC, and is left locked when the window closes.
    public static List<string> Arguments(Device d, bool screenOff, Frame? frame)
    {
        List<string> a = ["-s", d.Serial, "--window-title=" + d.Label, "--video-bit-rate=8M", "--max-size=1920", "--stay-awake"];
        if (frame is { } f) a.AddRange([$"--window-x={f.X}", $"--window-y={f.Y}", $"--window-width={f.W}", $"--window-height={f.H}"]);
        if (screenOff) a.AddRange(["--turn-screen-off", "--power-off-on-close"]);
        return a;
    }
}
