namespace MirrorBay;

/// Settings as small text files in %APPDATA%\MirrorBay (same names as in the macOS app).
sealed class Store
{
    public string Dir { get; }
    string Names => Path.Combine(Dir, "names");                 // SERIAL=Name, edited by hand
    string ScreenOn => Path.Combine(Dir, "screen-on");          // devices whose own screen stays on
    string Known => Path.Combine(Dir, "wireless-addresses");    // ip:port
    string Windows => Path.Combine(Dir, "windows");             // last window frame per device
    public string Log => Path.Combine(Dir, "last.log");

    public Store(string? dir = null)
    {
        Dir = dir ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "MirrorBay");
        Directory.CreateDirectory(Windows);
    }

    static string[] Lines(string file)
    {
        try { return File.ReadAllLines(file).Select(l => l.Trim()).Where(l => l.Length > 0).ToArray(); }
        catch (IOException) { return []; }
        catch (UnauthorizedAccessException) { return []; }
    }

    static void Write(string file, string text)
    {
        try { File.WriteAllText(file, text); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    static void SetLine(string file, string line, bool present)
    {
        var lines = Lines(file).Where(l => l != line).ToList();
        if (present) lines.Add(line);
        Write(file, string.Concat(lines.Select(l => l + Environment.NewLine)));
    }

    public string? CustomName(string hw) =>
        Lines(Names).Where(l => l.StartsWith(hw + "=", StringComparison.Ordinal))
                    .Select(l => l[(hw.Length + 1)..].Trim()).FirstOrDefault(n => n.Length > 0);

    public bool KeepScreenOn(string hw) => Lines(ScreenOn).Contains(hw);
    public void SetKeepScreenOn(string hw, bool on) => SetLine(ScreenOn, hw, on);

    public string[] KnownAddresses => Lines(Known);
    public void Remember(string address) => SetLine(Known, address, true);

    string FrameFile(string hw) => Path.Combine(Windows, DeviceName.FileName(hw));

    public Frame? LoadFrame(string hw) => Frame.Parse(Lines(FrameFile(hw)).FirstOrDefault());
    public void SaveFrame(string hw, Frame f) => Write(FrameFile(hw), f.ToString());
}

/// Position and size of a mirror window's content area, in pixels.
sealed record Frame(int X, int Y, int W, int H)
{
    public override string ToString() => FormattableString.Invariant($"{X} {Y} {W} {H}");

    public static Frame? Parse(string? s)
    {
        var p = (s ?? "").Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var n = new int[4];
        if (p.Length != 4) return null;
        for (var i = 0; i < 4; i++)
            if (!int.TryParse(p[i], System.Globalization.CultureInfo.InvariantCulture, out n[i])) return null;
        return n[2] >= 150 && n[3] >= 150 ? new(n[0], n[1], n[2], n[3]) : null;
    }
}
