using System.Runtime.InteropServices;

namespace MirrorBay;

/// The few Win32 calls needed to follow another program's window.
static class Native
{
    [StructLayout(LayoutKind.Sequential)]
    struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)]
    struct POINT { public int X, Y; }

    public delegate void WinEventProc(IntPtr hook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint time);
    delegate bool EnumProc(IntPtr hwnd, IntPtr param);

    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc proc, IntPtr param);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hwnd, out RECT r);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr hwnd, out RECT r);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr hwnd, ref POINT p);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int cmd);
    [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hwnd, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr hwnd, int index);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, int attribute, out RECT r, int size);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);

    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr module, WinEventProc proc, uint pid, uint thread, uint flags);
    [DllImport("user32.dll")] public static extern bool UnhookWinEvent(IntPtr hook);

    public const uint EVENT_OBJECT_LOCATIONCHANGE = 0x800B;

    /// The visible top-level window of a process, or zero.
    public static IntPtr WindowOf(int pid)
    {
        var found = IntPtr.Zero;
        EnumWindows((h, _) =>
        {
            GetWindowThreadProcessId(h, out var owner);
            if (owner != pid || !IsWindowVisible(h)) return true;
            found = h;
            return false;
        }, IntPtr.Zero);
        return found;
    }

    /// Outer frame as seen on screen, without the invisible resize borders.
    public static Rectangle Bounds(IntPtr hwnd)
    {
        if (DwmGetWindowAttribute(hwnd, 9 /* EXTENDED_FRAME_BOUNDS */, out var r, Marshal.SizeOf<RECT>()) != 0)
            GetWindowRect(hwnd, out r);
        return Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
    }

    /// Content area in screen coordinates (what scrcpy's --window-x/y/width/height mean).
    public static Rectangle Client(IntPtr hwnd)
    {
        var p = new POINT();
        if (!GetClientRect(hwnd, out var r) || !ClientToScreen(hwnd, ref p)) return Rectangle.Empty;
        return new(p.X, p.Y, r.Right, r.Bottom);
    }

    public static void Activate(IntPtr hwnd)
    {
        if (IsIconic(hwnd)) ShowWindow(hwnd, 9 /* SW_RESTORE */);
        SetForegroundWindow(hwnd);
    }

    public static void Close(IntPtr hwnd) => PostMessageW(hwnd, 0x0010 /* WM_CLOSE */, 0, 0);

    public static void RoundCorners(IntPtr hwnd)
    {
        var round = 2;   // Windows 11; ignored on Windows 10
        DwmSetWindowAttribute(hwnd, 33 /* WINDOW_CORNER_PREFERENCE */, ref round, sizeof(int));
    }

    const uint NoSizeMoveActivate = 0x0001 | 0x0002 | 0x0010;
    static bool IsTopMost(IntPtr hwnd) => (GetWindowLongW(hwnd, -20 /* GWL_EXSTYLE */) & 0x8 /* WS_EX_TOPMOST */) != 0;

    /// Floats `panel` above everything, or puts it just above `target` in the window order, so that
    /// windows covering the mirror cover its panel too.
    public static void Stack(IntPtr panel, IntPtr target, bool floating)
    {
        if (floating)
        {
            if (!IsTopMost(panel)) SetWindowPos(panel, -1 /* HWND_TOPMOST */, 0, 0, 0, 0, NoSizeMoveActivate);
            return;
        }
        if (IsTopMost(panel)) SetWindowPos(panel, -2 /* HWND_NOTOPMOST */, 0, 0, 0, 0, NoSizeMoveActivate);
        var above = GetWindow(target, 3 /* GW_HWNDPREV */);
        if (above == panel) return;
        if (above == IntPtr.Zero || IsTopMost(above)) above = 0;   // HWND_TOP
        SetWindowPos(panel, above, 0, 0, 0, 0, NoSizeMoveActivate);
    }
}
