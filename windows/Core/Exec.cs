using System.Diagnostics;
using System.Text;

namespace MirrorBay;

sealed record ExecResult(int Code, byte[] Out, string Err)
{
    public string Text => Encoding.UTF8.GetString(Out).Replace("\r", "");
    public string All => (Text + "\n" + Err).Trim();
}

/// Runs console tools without a console window.
static class Exec
{
    public static ProcessStartInfo Info(string file, IEnumerable<string> args)
    {
        var i = new ProcessStartInfo(file) { UseShellExecute = false, CreateNoWindow = true };
        foreach (var a in args) i.ArgumentList.Add(a);
        return i;
    }

    /// Never throws for a failing tool: a timeout or a missing file gives Code -1.
    public static async Task<ExecResult> Run(string file, IEnumerable<string> args, int timeoutMs = 10_000)
    {
        var info = Info(file, args);
        info.RedirectStandardInput = info.RedirectStandardOutput = info.RedirectStandardError = true;
        using var p = new Process { StartInfo = info };
        try { p.Start(); }
        catch (Exception e) { return new(-1, [], e.Message); }
        p.StandardInput.Close();

        var stdout = new Sink();
        var stderr = new Sink();
        var reads = Task.WhenAll(stdout.Read(p.StandardOutput.BaseStream), stderr.Read(p.StandardError.BaseStream));
        var code = -1;
        using (var cts = new CancellationTokenSource(timeoutMs))
        {
            try { await p.WaitForExitAsync(cts.Token); code = p.ExitCode; }
            catch (OperationCanceledException) { try { p.Kill(); } catch { /* already gone */ } }
        }
        // If this command had to start the adb server, the server may hold on to our pipes:
        // don't wait for the end of the stream for ever
        await Task.WhenAny(reads, Task.Delay(2000));
        return new(code, stdout.Bytes(), Encoding.UTF8.GetString(stderr.Bytes()).Replace("\r", ""));
    }

    /// Runs without pipes, for `adb start-server` (see above).
    public static async Task RunDetached(string file, IEnumerable<string> args, int timeoutMs)
    {
        try
        {
            using var p = Process.Start(Info(file, args));
            using var cts = new CancellationTokenSource(timeoutMs);
            if (p != null) await p.WaitForExitAsync(cts.Token);
        }
        catch { /* the next adb command reports the problem */ }
    }

    sealed class Sink
    {
        readonly MemoryStream buffer = new();

        public async Task Read(Stream s)
        {
            var chunk = new byte[64 * 1024];
            try
            {
                int n;
                while ((n = await s.ReadAsync(chunk).ConfigureAwait(false)) > 0)
                    lock (buffer) buffer.Write(chunk, 0, n);
            }
            catch { /* closed while reading */ }
        }

        public byte[] Bytes() { lock (buffer) return buffer.ToArray(); }
    }
}
