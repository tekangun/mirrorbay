using System.Text.RegularExpressions;

namespace MirrorBay;

/// Serial: what adb calls it (changes between USB and Wi-Fi). Hw: the phone's own serial number.
sealed record Device(string Serial, string Hw, string Name)
{
    public bool IsUsb => IsUsbSerial(Serial);
    public string Label => $"{Name} — {(IsUsb ? "USB" : Lang.L("Wireless", "Kablosuz"))}";

    public static bool IsUsbSerial(string serial) => !serial.Contains(':') && !serial.Contains("_adb-tls-connect");
}

static partial class DeviceName
{
    /// Strips owner prefixes ("John's …", "X adlı kişiye ait …"), adds "Galaxy" to short Samsung
    /// names and falls back to brand + model.
    public static string Friendly(string? deviceName, string brand, string model)
    {
        var n = (deviceName ?? "").Trim();
        if (n == "null") n = "";
        n = OwnerPrefix().Replace(n, "");
        if (n.Length is > 0 and <= 10 && brand == "samsung" && !n.Contains("galaxy", StringComparison.OrdinalIgnoreCase))
            n = "Galaxy " + n;
        if (n.Length == 0) n = $"{brand} {(model.Length > 0 ? model : "Android")}".Trim();
        return Clean(n);
    }

    /// The name is also used in file names (screenshots), so characters Windows forbids go.
    public static string Clean(string n)
    {
        n = new string(n.Where(c => c >= ' ' && !"<>:\"/\\|?*".Contains(c)).ToArray()).Trim();
        if (n.Length > 40) n = n[..40].Trim();
        return n.Length > 0 ? n : "Android";
    }

    public static string FileName(string s) => Unsafe().Replace(s, "_");

    [GeneratedRegex(@"^.* adlı kişiye ait |^.*[’']s ")]
    private static partial Regex OwnerPrefix();
    [GeneratedRegex("[^A-Za-z0-9._-]")]
    private static partial Regex Unsafe();
}
