namespace MirrorBay;

/// Common look of the small windows: system font, laid out by content, fixed size.
class Dialog : Form
{
    protected readonly FlowLayoutPanel Body = new()
    {
        FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true,
        AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new(14),
    };

    protected Dialog(string title)
    {
        Text = title;
        Icon = App.LoadIcon(32);
        Font = SystemFonts.MessageBoxFont!;
        AutoScaleMode = AutoScaleMode.Dpi;
        AutoScaleDimensions = new(96, 96);
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        Controls.Add(Body);
        Shown += (_, _) => { Activate(); Native.SetForegroundWindow(Handle); };
    }

    protected Label Add(string text)
    {
        var l = new Label { Text = text, AutoSize = true, MaximumSize = new(400, 0), Margin = new(3, 3, 3, 10) };
        Body.Controls.Add(l);
        return l;
    }

    protected static Button NewButton(string text, Action click)
    {
        var b = new Button { Text = text, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new(8, 3, 8, 3) };
        b.Click += (_, _) => click();
        return b;
    }

    protected FlowLayoutPanel Row(params Control[] controls)
    {
        var row = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Margin = new(0, 6, 0, 0) };
        row.Controls.AddRange(controls);
        Body.Controls.Add(row);
        return row;
    }
}

/// Which devices to mirror. The list stays up to date while the window is open.
sealed class DevicesDialog : Dialog
{
    readonly CheckedListBox list = new() { CheckOnClick = true, IntegralHeight = false, Size = new(400, 130) };
    readonly Label prompt;
    readonly Button mirror;
    List<Device> devices = [];

    public DevicesDialog(Action<List<Device>> start, Action pair) : base("MirrorBay")
    {
        prompt = Add("");
        Body.Controls.Add(list);
        list.Format += (_, e) => e.Value = ((Device)e.ListItem!).Label;
        list.FormattingEnabled = true;
        mirror = NewButton(Lang.L("Mirror", "Yansıt"), () =>
        {
            var picked = list.CheckedItems.Cast<Device>().ToList();
            Close();
            start(picked.Count > 0 ? picked : devices);
        });
        Row(mirror, NewButton(Lang.L("Pair a new device…", "Yeni cihaz eşleştir…"), pair),
            NewButton(Lang.L("Cancel", "Vazgeç"), Close));
        AcceptButton = mirror;
        list.ItemCheck += (_, _) => BeginInvoke(Relabel);
    }

    public void SetDevices(List<Device> now, bool unauthorized)
    {
        prompt.Text = unauthorized
            ? Lang.L("A device is connected but hasn't allowed this PC yet. Unlock the phone and accept \"Allow USB debugging?\".",
                     "Bir cihaz bağlı ama bu bilgisayara henüz izin vermemiş. Telefonun kilidini aç ve \"USB hata ayıklamaya izin verilsin mi?\" penceresini onayla.")
            : now.Count > 0
            ? Lang.L("Choose the devices to mirror:", "Yansıtılacak cihazları seç:")
            : Lang.L("No device found yet. Developer options must be enabled on the phone.\n\nUSB: turn on \"USB debugging\". If it still doesn't show up, install the phone maker's USB driver.\nWireless: same Wi-Fi and \"Wireless debugging\".",
                     "Henüz cihaz bulunamadı. Telefonda Geliştirici seçenekleri açık olmalı.\n\nUSB: \"USB hata ayıklama\" açık olsun. Yine de görünmüyorsa telefon üreticisinin USB sürücüsünü kur.\nKablosuz: aynı Wi-Fi ve \"Kablosuz hata ayıklama\".");
        if (!now.SequenceEqual(devices))
        {
            var chosen = list.CheckedItems.Cast<Device>().Select(d => d.Hw).ToHashSet();
            devices = now;
            list.Items.Clear();
            foreach (var d in now) list.Items.Add(d, chosen.Contains(d.Hw));
        }
        Relabel();
    }

    void Relabel()
    {
        mirror.Enabled = devices.Count > 0;
        mirror.Text = devices.Count > 1 && list.CheckedItems.Count == 0 ? Lang.L("Mirror all", "Hepsini yansıt") : Lang.L("Mirror", "Yansıt");
    }
}

/// Android 11+ wireless debugging pairing (once per device). The address fills itself in when the
/// phone is found on the network.
sealed class PairDialog : Dialog
{
    readonly TextBox address = new() { Width = 220 };
    readonly TextBox code = new() { Width = 120, MaxLength = 6 };
    readonly Label status;
    readonly Button pair;
    readonly System.Windows.Forms.Timer search = new() { Interval = 1500 };
    readonly Adb adb;
    bool searching;

    public PairDialog(Adb adb) : base(Lang.L("Pair a new device", "Yeni cihaz eşleştir"))
    {
        this.adb = adb;
        Add(Lang.L("On the phone: Developer options → Wireless debugging → tap \"Pair device with pairing code\" and keep that screen open.",
                   "Telefonda: Geliştirici seçenekleri → Kablosuz hata ayıklama → \"Cihazı eşleştirme koduyla eşleştir\"e dokun ve o ekranı açık tut."));
        Add(Lang.L("IP address and port on that screen (filled in when the phone is found):",
                   "O ekrandaki IP adresi ve bağlantı noktası (telefon bulununca kendiliğinden dolar):"));
        address.PlaceholderText = "192.168.1.20:41234";
        Body.Controls.Add(address);
        Add(Lang.L("6-digit pairing code:", "6 haneli eşleştirme kodu:")).Margin = new(3, 12, 3, 6);
        Body.Controls.Add(code);
        status = Add("");
        pair = NewButton(Lang.L("Pair", "Eşleştir"), Pair);
        Row(pair, NewButton(Lang.L("Cancel", "Vazgeç"), Close));
        AcceptButton = pair;
        search.Tick += async (_, _) =>
        {
            if (searching || address.Text.Length > 0) return;
            searching = true;
            var found = await adb.FindServices("_adb-tls-pairing");
            searching = false;
            if (IsDisposed || found.Count == 0 || address.Text.Length > 0) return;
            address.Text = found[0];
            code.Focus();
        };
        search.Start();
        FormClosed += (_, _) => search.Dispose();
    }

    async void Pair()
    {
        var (a, c) = (address.Text.Trim(), code.Text.Trim());
        if (!Adb.IsAddress(a) || c.Length != 6 || !c.All(char.IsAsciiDigit))
        {
            status.Text = Lang.L("Enter the address as IP:port and the 6-digit code.", "Adresi IP:port olarak, kodu 6 hane olarak yaz.");
            return;
        }
        pair.Enabled = false;
        status.Text = Lang.L("Pairing…", "Eşleştiriliyor…");
        var ok = await adb.Pair(a, c);
        if (IsDisposed) return;
        if (ok) { DialogResult = DialogResult.OK; return; }
        pair.Enabled = true;
        status.Text = Lang.L("Pairing failed. Check the address and the code.", "Eşleştirme başarısız. Adresi ve kodu kontrol et.");
    }
}

/// Offers to download scrcpy when it isn't installed.
sealed class SetupDialog : Dialog
{
    readonly CancellationTokenSource cancel = new();

    public SetupDialog() : base("MirrorBay")
    {
        var text = Add(Lang.L("MirrorBay needs scrcpy, which does the actual mirroring. Download it now from its official GitHub page (12 MB)?",
                              "MirrorBay'in çalışması için, asıl yansıtmayı yapan scrcpy gerekiyor. Şimdi resmi GitHub sayfasından indirilsin mi (12 MB)?"));
        Add(Scrcpy.Url).ForeColor = SystemColors.GrayText;
        var bar = new ProgressBar { Width = 400, Visible = false };
        Body.Controls.Add(bar);
        Button download = null!;
        download = NewButton(Lang.L("Download", "İndir"), async () =>
        {
            download.Enabled = false;
            bar.Visible = true;
            try
            {
                await Scrcpy.Download(new Progress<int>(p => { if (!IsDisposed) bar.Value = Math.Clamp(p, 0, 100); }), cancel.Token);
                if (!IsDisposed) DialogResult = DialogResult.OK;
            }
            catch (OperationCanceledException) when (cancel.IsCancellationRequested) { }
            catch (Exception e) when (e is HttpRequestException or IOException or InvalidDataException or UnauthorizedAccessException or OperationCanceledException)
            {
                if (IsDisposed) return;
                text.Text = Lang.L("The download didn't finish:", "İndirme tamamlanamadı:") + " " + e.Message;
                bar.Visible = false;
                download.Enabled = true;
            }
        });
        Row(download, NewButton(Lang.L("Cancel", "Vazgeç"), Close));
        AcceptButton = download;
        FormClosing += (_, _) => cancel.Cancel();
    }
}
