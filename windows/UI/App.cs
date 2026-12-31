using System.Diagnostics;
using System.Runtime.InteropServices;

namespace MirrorBay;

/// The icon in the notification area: device menu, start-up and quitting.
sealed class App : ApplicationContext, IFeedback
{
    readonly NotifyIcon tray;
    readonly ContextMenuStrip trayMenu = new();
    readonly System.Windows.Forms.Timer refresh = new() { Interval = 5000 };
    readonly Store store = new();
    Adb? adb;
    Commands commands = null!;
    Mirrors mirrors = null!;
    List<Device> devices = [];
    bool unauthorized, refreshing, busy, quitting;
    DevicesDialog? devicesDialog;
    PairDialog? pairDialog;
    ContextMenuStrip? commandMenu;

    public App()
    {
        tray = new NotifyIcon { Icon = LoadIcon(16), Text = "MirrorBay", Visible = true, ContextMenuStrip = trayMenu };
        trayMenu.Opening += (_, e) => { BuildTrayMenu(); e.Cancel = false; };
        tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) Open(); };
        refresh.Tick += (_, _) => Act(Refresh);
        // Once the message loop runs: quitting from the set-up window needs it
        SynchronizationContext.Current!.Post(_ => Act(Start), null);
    }

    public static Icon LoadIcon(int size)
    {
        using var s = typeof(App).Assembly.GetManifestResourceStream("MirrorBay.ico")!;
        var scaled = size * GetDpiForSystem() / 96;
        return new Icon(s, (int)scaled, (int)scaled);
    }
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();

    /// Runs a command from a click; a failure is shown instead of ending the app.
    async void Act(Func<Task> what)
    {
        try { await what(); }
        catch (Exception e) { Alert(e.Message); }
    }

    // ── Start ──

    async Task Start()
    {
        busy = true;
        try
        {
            var scrcpy = Scrcpy.Find();
            if (scrcpy == null)
            {
                using var setup = new SetupDialog();
                if (setup.ShowDialog() == DialogResult.OK) scrcpy = Scrcpy.Find();
                if (scrcpy == null) { await Quit(); return; }
            }
            adb = new Adb(scrcpy.AdbExe, store);
            commands = new Commands(adb, this, SaveDir());
            mirrors = new Mirrors(scrcpy, store, commands, this, Act, ShowCommandMenu);
            await adb.StartServer();
            await adb.ConnectWireless();
            await Refresh();
            refresh.Start();
        }
        finally { busy = false; }
        Flow();
    }

    /// Left click on the icon, or MirrorBay started a second time: show the mirrors, or pick devices.
    public void Open()
    {
        if (busy || quitting || adb == null) return;
        if (mirrors.Any) { mirrors.ShowAll(); return; }
        Act(async () => { await Refresh(); Flow(); });
    }

    /// One device: mirror it right away. Otherwise ask.
    void Flow()
    {
        if (adb == null || quitting || mirrors.Any) return;
        if (devices.Count == 1 && !unauthorized) { mirrors.Start(devices[0]); return; }
        if (devicesDialog != null) { devicesDialog.Activate(); return; }
        devicesDialog = new DevicesDialog(picked => { foreach (var d in picked) mirrors.Start(d); }, Pair);
        devicesDialog.FormClosed += (_, _) => { devicesDialog = null; refresh.Interval = 5000; };
        devicesDialog.SetDevices(devices, unauthorized);
        refresh.Interval = 2000;
        devicesDialog.Show();
    }

    async Task Refresh()
    {
        if (refreshing || adb == null) return;
        refreshing = true;
        try
        {
            (devices, unauthorized) = await adb.List();
            devicesDialog?.SetDevices(devices, unauthorized);
        }
        finally { refreshing = false; }
    }

    // ── Menus ──

    static ToolStripMenuItem Item(string text, Action click, bool check = false)
    {
        // & would underline the next letter
        var i = new ToolStripMenuItem(text.Replace("&", "&&")) { Checked = check };
        i.Click += (_, _) => click();
        return i;
    }

    static void Clear(ToolStripItemCollection items)
    {
        var old = items.Cast<ToolStripItem>().ToList();
        items.Clear();
        foreach (var i in old) i.Dispose();
    }

    void BuildTrayMenu()
    {
        var m = trayMenu.Items;
        Clear(m);
        if (adb != null && !busy)
        {
            Act(Refresh);   // for next time; this menu uses the list from a few seconds ago
            if (devices.Count == 0)
                m.Add(new ToolStripMenuItem(Lang.L("No device connected", "Bağlı cihaz yok")) { Enabled = false });
            foreach (var d in devices)
                m.Add(Item(d.Label, () => mirrors.Start(d), mirrors.Of(d) != null));
            if (devices.Count > 1 && devices.Any(d => mirrors.Of(d) == null))
                m.Add(Item(Lang.L("Mirror All", "Hepsini Yansıt"), () => { foreach (var d in devices) if (mirrors.Of(d) == null) mirrors.Start(d); }));
            if (devices.Count > 0)
            {
                m.Add(new ToolStripSeparator());
                var all = new ToolStripMenuItem(Lang.L("Device Commands", "Cihaz Komutları"));
                foreach (var d in devices)
                {
                    var one = new ToolStripMenuItem(d.Name.Replace("&", "&&"));
                    AddCommands(one.DropDownItems, d);
                    all.DropDownItems.Add(one);
                }
                m.Add(all);
            }
            var usb = devices.Where(d => d.IsUsb).ToList();
            if (usb.Count > 0)
            {
                var wifi = new ToolStripMenuItem(Lang.L("Switch to Wireless", "Kablosuza Geçir"));
                foreach (var d in usb) wifi.DropDownItems.Add(Item(d.Name, () => Act(() => ToWifi(d))));
                m.Add(wifi);
            }
            m.Add(Item(Lang.L("Pair a New Device Wirelessly…", "Yeni Cihazı Kablosuz Eşleştir…"), Pair));
            m.Add(Item(Lang.L("Refresh Device List", "Cihaz Listesini Yenile"), () => Act(async () => { await adb.ConnectWireless(); await Refresh(); })));
            m.Add(new ToolStripSeparator());
        }
        m.Add(Item(Lang.L("Quit MirrorBay", "MirrorBay'den Çık"), () => Act(Quit)));
    }

    void ShowCommandMenu(Device d, Control at)
    {
        commandMenu?.Dispose();
        commandMenu = new ContextMenuStrip();
        AddCommands(commandMenu.Items, d);
        // Without this the menu stays open when you click elsewhere
        Native.SetForegroundWindow(at.FindForm()!.Handle);
        commandMenu.Show(at, new Point(at.Width, 0));
    }

    void AddCommands(ToolStripItemCollection m, Device d)
    {
        void Add(string text, Func<Task> what) => m.Add(Item(text, () => Act(what)));
        var open = mirrors.Of(d);
        if (open != null)
        {
            if (open.ScreenOff) Add(Lang.L("Turn phone screen on (keeps mirroring)", "Telefon ekranını aç (yansıtma sürer)"), () => mirrors.Restart(d, false));
            else Add(Lang.L("Turn phone screen off, keep mirroring", "Telefon ekranını kapat, yansıtma sürsün"), () => mirrors.Restart(d, true));
        }
        var keep = store.KeepScreenOn(d.Hw);
        m.Add(Item(Lang.L("Keep phone screen off while mirroring", "Yansıtırken telefon ekranı kapalı kalsın"), () => store.SetKeepScreenOn(d.Hw, !keep), !keep));
        Add(Lang.L("Wake and dismiss lock screen", "Ekranı aç ve kilidi kaldır"), () => commands.Unlock(d));
        Add(Lang.L("Lock device", "Cihazı kilitle"), () => commands.Key(d, "SLEEP"));
        m.Add(new ToolStripSeparator());
        Add(Lang.L("Take screenshot", "Ekran görüntüsü al"), () => commands.Screenshot(d));
        Add(commands.IsRecording(d) ? Lang.L("Stop and save screen recording", "Ekran kaydını durdur ve kaydet")
                                    : Lang.L("Start screen recording", "Ekran kaydını başlat"), () => commands.ToggleRecording(d));
        m.Add(new ToolStripSeparator());
        Add(Lang.L("Home", "Ana ekran"), () => commands.Key(d, "HOME"));
        Add(Lang.L("Back", "Geri"), () => commands.Key(d, "BACK"));
        Add(Lang.L("Recent apps", "Son uygulamalar"), () => commands.Key(d, "APP_SWITCH"));
        Add(Lang.L("Open notifications", "Bildirimleri aç"), () => commands.Notifications(d));
        Add(Lang.L("Open quick settings", "Hızlı ayarları aç"), () => commands.QuickSettings(d));
        m.Add(new ToolStripSeparator());
        Add(Lang.L("Volume up", "Sesi aç"), () => commands.Key(d, "VOLUME_UP"));
        Add(Lang.L("Volume down", "Sesi kıs"), () => commands.Key(d, "VOLUME_DOWN"));
        Add(Lang.L("Mute / unmute", "Sesi kapat / aç"), () => commands.Key(d, "VOLUME_MUTE"));
        m.Add(new ToolStripSeparator());
        Add(Lang.L("Rotate screen left", "Ekranı sola çevir"), () => commands.Rotate(d, true));
        Add(Lang.L("Rotate screen right", "Ekranı sağa çevir"), () => commands.Rotate(d, false));
        Add(Lang.L("Turn auto-rotate on", "Otomatik döndürmeyi aç"), () => commands.AutoRotate(d));
        m.Add(new ToolStripSeparator());
        Add(Lang.L("Install APK…", "APK yükle…"), () => InstallApk(d));
        Add(Lang.L("Restart device…", "Cihazı yeniden başlat…"), async () =>
        {
            if (Confirm(Lang.L($"Restart {d.Name}?", $"{d.Name} yeniden başlatılsın mı?"))) await commands.Reboot(d);
        });
        Add(Lang.L("Power off device…", "Cihazı kapat…"), async () =>
        {
            if (Confirm(Lang.L($"Power off {d.Name}? You will need the device's power button to turn it back on.",
                               $"{d.Name} kapatılsın mı? Tekrar açmak için cihazın güç tuşuna basman gerekir."))) await commands.PowerOff(d);
        });
        m.Add(new ToolStripSeparator());
        if (open != null) Add(Lang.L("Stop mirroring", "Yansıtmayı durdur"), () => mirrors.Stop(open));
        else m.Add(Item(Lang.L("Mirror", "Yansıt"), () => mirrors.Start(d)));
        m.Add(Item(Lang.L("Keyboard shortcuts", "Klavye kısayolları"), Shortcuts));
    }

    // ── Actions with a dialog ──

    async Task InstallApk(Device d)
    {
        using var open = new OpenFileDialog
        {
            Title = Lang.L("APK file to install", "Yüklenecek APK dosyası"),
            Filter = "APK (*.apk)|*.apk",
        };
        if (open.ShowDialog() == DialogResult.OK) await commands.InstallApk(d, open.FileName);
    }

    async Task ToWifi(Device d)
    {
        var (address, error) = await adb!.ToWifi(d.Serial);
        if (error != null) { Alert(error); return; }
        Notify(Lang.L($"{address} is ready over Wi-Fi, you can unplug the cable", $"{address} kablosuz hazır, kabloyu çıkarabilirsin"), d.Name);
        await Refresh();
    }

    void Pair()
    {
        if (pairDialog != null) { pairDialog.Activate(); return; }
        pairDialog = new PairDialog(adb!);
        pairDialog.FormClosed += (s, _) =>
        {
            var ok = ((Form)s!).DialogResult == DialogResult.OK;
            pairDialog = null;
            if (!ok) return;
            Notify(Lang.L("Paired. No cable needed from now on.", "Eşleştirildi. Artık kablo gerekmez."), "MirrorBay");
            Act(async () => { await Task.Delay(2000); await adb!.ConnectWireless(); await Refresh(); });
        };
        pairDialog.Show();
    }

    void Shortcuts() => Message(Lang.L(
        """
        With the mirror window in front (the left Windows key works instead of Alt too):

        Alt+P   Power button (screen on/off)
        Alt+O   Turn the phone screen off, keep mirroring
        Alt+Shift+O   Turn the phone screen on
        Alt+H   Home
        Alt+B   Back
        Alt+S   Recent apps
        Alt+N   Open notifications
        Alt+Shift+N   Close them
        Alt+↑ / Alt+↓   Volume up / down
        Alt+R   Rotate the window only
        Alt+F   Full screen
        Alt+G   Pixel-perfect size (1:1)
        Alt+W   Remove black borders
        Ctrl+C / Ctrl+V   Clipboard (PC ↔ phone)
        Right click   Back (turns the screen on if it is off)
        Drop an APK on the window   Install it
        Drop any other file   Copy to the phone's Download folder
        """,
        """
        Yansıtma penceresi öndeyken (Alt yerine sol Windows tuşu da olur):

        Alt+P   Güç tuşu (ekranı aç/kapat)
        Alt+O   Telefonun ekranını kapat, yansıtma sürsün
        Alt+Shift+O   Telefonun ekranını aç
        Alt+H   Ana ekran
        Alt+B   Geri
        Alt+S   Son uygulamalar
        Alt+N   Bildirimleri aç
        Alt+Shift+N   Bildirimleri kapat
        Alt+↑ / Alt+↓   Sesi aç / kıs
        Alt+R   Yalnızca pencereyi döndür
        Alt+F   Tam ekran
        Alt+G   Gerçek boyut (1:1)
        Alt+W   Siyah kenarları at
        Ctrl+C / Ctrl+V   Pano (bilgisayar ↔ telefon)
        Sağ tık   Geri (ekran kapalıysa ekranı açar)
        APK dosyasını pencereye sürükle   Yükle
        Başka dosya sürükle   Telefonun İndirilenler klasörüne kopyala
        """), MessageBoxIcon.None);

    async Task Quit()
    {
        if (quitting) return;
        quitting = true;
        refresh.Stop();
        try
        {
            if (adb != null)
            {
                await commands.FinishRecordings();
                await mirrors.StopAll();
                mirrors.Dispose();
            }
        }
        finally
        {
            tray.Visible = false;
            tray.Dispose();
            ExitThread();
        }
    }

    // ── Feedback ──

    /// Windows' screenshot folder, else Pictures.
    static string SaveDir()
    {
        if (SHGetKnownFolderPath(new Guid("b7bede81-df94-4682-a7d8-57a52620b86f"), 0, 0, out var p) == 0)
        {
            var dir = Marshal.PtrToStringUni(p);
            Marshal.FreeCoTaskMem(p);
            if (Directory.Exists(dir)) return dir;
        }
        return Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
    }
    [DllImport("shell32.dll")]
    static extern int SHGetKnownFolderPath([MarshalAs(UnmanagedType.LPStruct)] Guid id, uint flags, IntPtr token, out IntPtr path);

    public void Notify(string text, string title)
    {
        if (!quitting) tray.ShowBalloonTip(4000, title, text.Length > 250 ? text[..250] : text, ToolTipIcon.None);
    }

    static DialogResult Message(string text, MessageBoxIcon icon, MessageBoxButtons buttons = MessageBoxButtons.OK)
    {
        // An owner that is on top keeps the message from opening behind other windows
        using var owner = new Form { TopMost = true, ShowInTaskbar = false };
        return MessageBox.Show(owner, text, "MirrorBay", buttons, icon,
            buttons == MessageBoxButtons.OK ? MessageBoxDefaultButton.Button1 : MessageBoxDefaultButton.Button2);
    }

    public void Alert(string text) => Message(text, MessageBoxIcon.Warning);
    static bool Confirm(string text) => Message(text, MessageBoxIcon.Warning, MessageBoxButtons.OKCancel) == DialogResult.OK;

    public void CopyImage(string file)
    {
        try { using var image = Image.FromFile(file); Clipboard.SetImage(image); }
        catch (ExternalException) { /* another program is using the clipboard; the file is saved */ }
    }

    public void Reveal(string file)
    {
        if (!quitting) Process.Start("explorer.exe", $"/select,\"{file}\"")?.Dispose();
    }
}
