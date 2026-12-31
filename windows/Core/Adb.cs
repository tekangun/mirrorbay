using System.Collections.Concurrent;
using System.Text.RegularExpressions;

namespace MirrorBay;

sealed partial class Adb(string path, Store store)
{
    public string Path { get; } = path;
    readonly ConcurrentDictionary<string, (string Hw, string Name)> info = new();

    public Task<ExecResult> Run(int timeoutMs, params string[] args) => Exec.Run(Path, args, timeoutMs);
    public Task<ExecResult> On(string serial, int timeoutMs, params string[] args) =>
        Exec.Run(Path, ["-s", serial, .. args], timeoutMs);

    /// `command` is one line for the phone's shell.
    public Task<ExecResult> Shell(string serial, string command, int timeoutMs = 5000) =>
        On(serial, timeoutMs, "shell", command);

    public Task StartServer() => Exec.RunDetached(Path, ["start-server"], 15_000);

    // ── Device list ──

    /// `adb devices` output → (serial, state). Serials found over the network may contain spaces.
    public static List<(string Serial, string State)> ParseDevices(string text) =>
        text.Split('\n').Select(l => l.TrimEnd('\r').Split('\t')).Where(f => f.Length >= 2)
            .Select(f => (f[0].Trim(), f[1].Trim())).ToList();

    /// Connected devices, USB first; a phone on both USB and Wi-Fi is listed once. The second value
    /// tells whether a phone is waiting for "Allow USB debugging?".
    public async Task<(List<Device> Devices, bool Unauthorized)> List()
    {
        var all = ParseDevices((await Run(10_000, "devices")).Text);
        var ready = all.Where(d => d.State == "device").Select(d => d.Serial)
                       .OrderBy(s => Device.IsUsbSerial(s) ? 0 : 1).ToList();
        foreach (var gone in info.Keys.Except(ready)) info.TryRemove(gone, out _);
        var found = await Task.WhenAll(ready.Select(Describe));
        return (found.DistinctBy(d => d.Hw).ToList(), all.Any(d => d.State == "unauthorized"));
    }

    async Task<Device> Describe(string serial)
    {
        if (!info.TryGetValue(serial, out var i))
        {
            var r = await Shell(serial, "getprop ro.serialno; getprop ro.product.brand; getprop ro.product.model; settings get global device_name");
            var f = r.Text.Split('\n').Select(l => l.Trim()).Concat(["", "", "", ""]).Take(4).ToArray();
            i = (f[0].Length > 0 ? f[0] : serial, DeviceName.Friendly(f[3], f[1], f[2]));
            if (r.Code == 0 && f[0].Length > 0) info[serial] = i;   // otherwise ask again next time
        }
        var name = store.CustomName(i.Hw) is { } custom ? DeviceName.Clean(custom) : i.Name;
        return new(serial, i.Hw, name);
    }

    // ── Wireless ──

    /// Addresses of one service type in `adb mdns services` output.
    public static List<string> ParseMdns(string text, string type) =>
        text.Split('\n').Where(l => l.Contains(type)).Select(l => Address().Match(l))
            .Where(m => m.Success).Select(m => m.Value).Distinct().ToList();

    public async Task<List<string>> FindServices(string type) =>
        ParseMdns((await Run(5000, "mdns", "services")).Text, type);

    /// Phones with wireless debugging on this network, and addresses used before.
    public async Task ConnectWireless()
    {
        var addresses = (await FindServices("_adb-tls-connect")).Concat(store.KnownAddresses).Distinct();
        await Task.WhenAll(addresses.Select(a => Run(4000, "connect", a)));
    }

    /// `adb connect` exits with 0 even when it fails, so its text decides.
    public static bool Connected(string text) =>
        text.Contains("connected to ") && !text.Contains("failed") && !text.Contains("cannot");

    /// Moves a USB device to Wi-Fi; returns null on success, otherwise the message to show.
    public async Task<(string? Address, string? Error)> ToWifi(string serial)
    {
        var ip = Inet().Match((await Shell(serial, "ip -f inet addr show wlan0")).Text).Groups[1].Value;
        if (ip.Length == 0)
            return (null, Lang.L("The device doesn't seem to be on Wi-Fi.", "Cihaz Wi-Fi'ye bağlı görünmüyor."));
        await On(serial, 5000, "tcpip", "5555");
        await Task.Delay(2000);
        var address = ip + ":5555";
        if (!Connected((await Run(8000, "connect", address)).All))
            return (null, Lang.L($"Could not connect wirelessly ({ip}).", $"Kablosuz bağlantı kurulamadı ({ip})."));
        store.Remember(address);
        return (address, null);
    }

    public async Task<bool> Pair(string address, string code) =>
        (await Run(15_000, "pair", address, code)).All.Contains("Successfully paired", StringComparison.OrdinalIgnoreCase);

    public static bool IsAddress(string s) => Address().Match(s) is { Success: true } m && m.Length == s.Length;

    [GeneratedRegex(@"\d{1,3}(\.\d{1,3}){3}:\d{1,5}")]
    private static partial Regex Address();
    [GeneratedRegex(@"inet (\d{1,3}(?:\.\d{1,3}){3})")]
    private static partial Regex Inet();
}
