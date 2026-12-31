namespace MirrorBay;

/// The strip of buttons at the side of a mirror window. Never takes the keyboard focus.
sealed class PanelForm : Form
{
    static readonly Color Back_ = Color.FromArgb(38, 38, 41);
    static readonly Color Hover = Color.FromArgb(70, 70, 75);
    static readonly Color Teal = Color.FromArgb(90, 200, 225);
    static readonly Color Red = Color.FromArgb(255, 90, 80);

    readonly IntPtr mirror;
    readonly List<Control> items = [];
    readonly ToolTip tips = new() { ShowAlways = true, InitialDelay = 250, ReshowDelay = 50 };
    readonly PanelButton recordButton;
    uint dpi;

    /// `act` runs a command; `menu` shows the command menu next to the given button.
    public PanelForm(IntPtr mirror, bool screenOff, Commands commands, Device device,
                     Action<Func<Task>> act, Action toggleScreen, Action<Control> menu)
    {
        this.mirror = mirror;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        AutoScaleMode = AutoScaleMode.None;
        BackColor = Back_;
        Text = $"{device.Name} — MirrorBay";

        var screen = Add(screenOff ? Glyph.ScreenOff : Glyph.ScreenOn, screenOff
            ? Lang.L("Phone screen is off (mirroring continues). Click to turn it on", "Telefon ekranı kapalı (yansıtma sürüyor). Tıkla: telefon ekranını aç")
            : Lang.L("Phone screen is on. Click to turn it off and keep mirroring", "Telefon ekranı açık. Tıkla: kapat, yansıtma sürsün"), toggleScreen);
        if (screenOff) screen.ForeColor = Teal;
        Add(Glyph.Lock, Lang.L("Lock device", "Cihazı kilitle"), () => act(() => commands.Key(device, "SLEEP")));
        Separator();
        Add(Glyph.Camera, Lang.L("Screenshot (file + clipboard)", "Ekran görüntüsü (dosya + pano)"), () => act(() => commands.Screenshot(device)));
        recordButton = Add(Glyph.Record, "", () => act(() => commands.ToggleRecording(device)));
        SetRecording(commands.IsRecording(device));
        Separator();
        Add(Glyph.Home, Lang.L("Home", "Ana ekran"), () => act(() => commands.Key(device, "HOME")));
        Add(Glyph.Back, Lang.L("Back", "Geri"), () => act(() => commands.Key(device, "BACK")));
        Add(Glyph.Recents, Lang.L("Recent apps", "Son uygulamalar"), () => act(() => commands.Key(device, "APP_SWITCH")));
        Add(Glyph.Bell, Lang.L("Notifications", "Bildirimler"), () => act(() => commands.Notifications(device)));
        Separator();
        Add(Glyph.VolumeUp, Lang.L("Volume up", "Sesi aç"), () => act(() => commands.Key(device, "VOLUME_UP")));
        Add(Glyph.VolumeDown, Lang.L("Volume down", "Sesi kıs"), () => act(() => commands.Key(device, "VOLUME_DOWN")));
        Separator();
        Add(Glyph.RotateLeft, Lang.L("Rotate screen left (like turning the device)", "Ekranı sola çevir (cihazı çevirmiş gibi)"), () => act(() => commands.Rotate(device, true)));
        Add(Glyph.RotateRight, Lang.L("Rotate screen right (like turning the device)", "Ekranı sağa çevir (cihazı çevirmiş gibi)"), () => act(() => commands.Rotate(device, false)));
        Separator();
        PanelButton more = null!;
        more = Add(Glyph.More, Lang.L("More commands…", "Diğer komutlar…"), () => menu(more));
        Arrange(96);
    }

    public void SetRecording(bool on)
    {
        recordButton.Glyph = on ? Glyph.Stop : Glyph.Record;
        recordButton.ForeColor = on ? Red : Color.White;
        Describe(recordButton, on ? Lang.L("Stop and save screen recording", "Ekran kaydını durdur ve kaydet")
                                  : Lang.L("Start screen recording", "Ekran kaydını başlat"));
        recordButton.Invalidate();
    }

    PanelButton Add(Glyph glyph, string tip, Action click)
    {
        var b = new PanelButton(Hover) { Glyph = glyph, ForeColor = Color.White, BackColor = Back_ };
        b.Click += (_, _) => click();
        Describe(b, tip);
        items.Add(b);
        Controls.Add(b);
        return b;
    }

    void Describe(Control c, string tip) { c.AccessibleName = tip; tips.SetToolTip(c, tip); }

    void Separator()
    {
        var s = new Control { BackColor = Color.FromArgb(75, 75, 80), Enabled = false };
        items.Add(s);
        Controls.Add(s);
    }

    void Arrange(uint newDpi)
    {
        dpi = newDpi;
        int S(int v) => (int)Math.Round(v * dpi / 96.0);
        SuspendLayout();
        var y = S(6);
        foreach (var c in items)
        {
            if (c is PanelButton b) { b.GlyphSize = S(16); b.SetBounds(S(3), y, S(32), S(28)); y += S(30); }
            else { c.SetBounds(S(8), y + S(2), S(22), Math.Max(1, S(1))); y += S(6); }
        }
        ClientSize = new Size(S(38), y + S(4));
        ResumeLayout();
    }

    /// Follows the mirror window: beside it, just below its title bar.
    public void Follow()
    {
        var client = Native.Client(mirror);
        var frame = Native.Bounds(mirror);
        var screen = Screen.FromRectangle(frame);
        // Hidden with the mirror; and in full screen, where there is no room beside it
        var show = Native.IsWindowVisible(mirror) && !Native.IsIconic(mirror) && client.Width > 0
                   && client != screen.Bounds;
        if (!show) { if (Visible) Hide(); return; }

        var now = Native.GetDpiForWindow(mirror);
        if (now != 0 && now != dpi) Arrange(now);
        var gap = 6 * (int)dpi / 96;
        var area = screen.WorkingArea;
        var x = frame.Right + gap;
        if (x + Width > area.Right) x = frame.Left - Width - gap;
        if (x < area.Left) x = Math.Min(frame.Right, area.Right) - Width - gap;   // maximized: over its edge
        var y = Math.Max(area.Top, Math.Min(client.Top, area.Bottom - Height));
        if (Location != new Point(x, y)) Location = new Point(x, y);
        if (!Visible) Show();
        Native.Stack(Handle, mirror, Native.GetForegroundWindow() == mirror);
    }

    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Native.RoundCorners(Handle); }
    protected override bool ShowWithoutActivation => true;
    protected override CreateParams CreateParams
    {
        get
        {
            var p = base.CreateParams;
            p.ExStyle |= 0x08000000 | 0x80;   // WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
            return p;
        }
    }
    // The size comes from Arrange, never from Windows' own scaling when the panel changes monitors
    protected override void OnDpiChanged(DpiChangedEventArgs e) => e.Cancel = true;
    protected override void Dispose(bool disposing) { if (disposing) tips.Dispose(); base.Dispose(disposing); }
}

sealed class PanelButton : Control
{
    readonly Color hoverColor;
    bool hover;
    [System.ComponentModel.DesignerSerializationVisibility(System.ComponentModel.DesignerSerializationVisibility.Hidden)]
    public Glyph Glyph { get; set; }
    [System.ComponentModel.DesignerSerializationVisibility(System.ComponentModel.DesignerSerializationVisibility.Hidden)]
    public float GlyphSize { get; set; } = 16;

    public PanelButton(Color hoverColor)
    {
        this.hoverColor = hoverColor;
        AccessibleRole = AccessibleRole.PushButton;
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        SetStyle(ControlStyles.Selectable | ControlStyles.StandardDoubleClick, false);   // fast clicks all count
    }

    protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.Clear(hover && Enabled ? hoverColor : BackColor);
        Icons.Draw(e.Graphics, Glyph, ClientRectangle, Enabled ? ForeColor : Color.Gray, GlyphSize);
    }
}
