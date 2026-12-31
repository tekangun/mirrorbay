<img src="docs/icon.png" width="128" alt="MirrorBay icon">

# MirrorBay

**Mirror and control your Android devices on a Mac — each one in its own named window, with a button bar on the side.**

**Android cihazlarını Mac'te yansıt ve yönet: her biri kendi adıyla ayrı pencerede, yanında bir düğme paneliyle.**

<p align="center"><img src="docs/screenshot.jpg" width="380" alt="A MirrorBay window with the side button panel / Yan düğme paneliyle bir MirrorBay penceresi"><br><sub>Illustration · Temsili görsel</sub></p>

[English](#english) · [Türkçe](#türkçe)

## English

MirrorBay is a small macOS front end for [scrcpy](https://github.com/Genymobile/scrcpy). It finds your phones and tablets over USB or Wi-Fi, opens each one in its own window and adds the things you reach for every day: a side panel of buttons, screenshots, screen recording and a phone screen that stays dark while you work from the Mac.

### Features

- **One click, every device.** Finds devices on USB and on the network (Android 11+ wireless debugging, via Bonjour) and remembers wireless addresses. A phone that is on both USB and Wi-Fi is listed once.
- **One icon in the Dock.** Device windows don't crowd the Dock with icons of their own. Right-click MirrorBay in the Dock to see your devices: pick one to mirror it (or to bring its window to the front), mirror all, open a device's commands, switch a USB device to Wi-Fi or pair a new one. Minimizing a device window stops its mirror instead of leaving a tile in the Dock; click MirrorBay to bring it back, in the same place. Quitting MirrorBay closes its device windows.
- **Side button panel.** A slim bar sticks to the side of each mirror window and follows it around:
  phone screen on/off · lock · screenshot · screen recording · home · back · recent apps · notifications · volume · rotate left/right (as if you turned the device) · more commands.
  Hover a button to see what it does.
- **Phone screen stays off.** By default the device's own screen is turned off while mirroring, and it stays off even while you tap and type from the Mac. Closing the window leaves the device locked instead of lighting it up. You can turn it back on from the panel, or keep it on for a given device.
- **Remembers windows.** Each device's window opens where you left it, at the same size.
- **Drag & drop and clipboard.** Drop an APK on a mirror window to install it; drop any other file to copy it to the phone's Download folder (a box shows where to drop while you drag, a progress box with a cancel button follows the transfer, and a notification tells you when it is done). ⌘V pastes the text you copied on the Mac into the phone (⌘C copies from the phone to the Mac).
- **Screenshots and recordings.** Saved to your screenshot folder (or the Desktop); screenshots are also copied to the clipboard.
- **Command menu.** Wake and dismiss the lock screen, quick settings, mute, rotate / auto-rotate, install an APK, restart, power off (with confirmation), keyboard shortcuts.
- **Wireless helpers.** Pair a new device with a pairing code, or switch a USB device to Wi-Fi.
- **English and Turkish.** Follows your macOS language.

### Requirements

- macOS 13 or later
- [Homebrew](https://brew.sh), then [scrcpy](https://github.com/Genymobile/scrcpy) and adb (scrcpy does not bring adb with it):
  `brew install scrcpy && brew install --cask android-platform-tools`
- Xcode Command Line Tools, only to build it yourself: `xcode-select --install`
- If scrcpy or adb is missing, MirrorBay offers to install them (and Homebrew) in a Terminal window.
- On the device: Developer options → USB debugging (and Wireless debugging for Wi-Fi). On the first USB connection, accept "Allow USB debugging?" on the phone.

### Install

Download `MirrorBay-<version>.zip` from the [latest release](https://github.com/tekangun/mirrorbay/releases/latest), unzip it and move MirrorBay to Applications (see below if macOS blocks the first launch). Or build it yourself:

```bash
git clone https://github.com/tekangun/mirrorbay.git
cd mirrorbay
./install.sh
```

This builds **MirrorBay** and installs it into `~/Applications` (pass another folder as the first argument, e.g. `./install.sh /Applications`). You can also move the app anywhere you like afterwards.

Open MirrorBay to mirror your devices. With one device it opens it straight away; if it is already open, it shows the command menu. With several, it asks which ones; the same list has "Device commands" for the command menu.

To give the app to someone without building it on their Mac, run `./install.sh --zip` and send them `build/MirrorBay-<version>.zip` (Apple Silicon and Intel, macOS 13+). MirrorBay offers to install scrcpy and adb on first launch.

The apps are signed ad hoc. If macOS blocks the first launch, open **System Settings → Privacy & Security → Open Anyway** (before macOS 15: right-click the app → **Open**). If the side panel doesn't appear, run `xattr -cr /Applications/MirrorBay.app` (use the path where you put the app).

### Windows (preview)

The Windows version is a separate app (in `windows/`) for Windows 10 and 11, 64-bit. It lives in the notification area next to the clock instead of a Dock: click the icon to show your mirrors or pick devices, right-click it for the device menu, commands, wireless switching and pairing.

- Unzip `MirrorBay-Windows-<version>.zip` and run `MirrorBay.exe`; nothing to install. If scrcpy is missing, it offers to download the official release (adb included).
- The app isn't signed, so SmartScreen may warn on the first launch: **More info → Run anyway**.
- If a phone doesn't show up over USB, install the phone maker's USB driver.
- Same side panel and commands as on the Mac. Differences: minimized windows stay in the taskbar, shortcuts use Alt instead of ⌘, files dropped on a window are handled by scrcpy itself (no progress box), and settings live in `%APPDATA%\MirrorBay`.
- Build it yourself with the [.NET 10 SDK](https://dotnet.microsoft.com/download) or later, on Windows (Git Bash), macOS or Linux: `windows/build.sh`

### Usage

| | |
|---|---|
| Mirror | Open **MirrorBay**. Pick devices, or "Mirror all". |
| Dock menu | Right-click MirrorBay in the Dock: devices (✓ = mirrored), Mirror All, Device Commands, Switch to Wireless, Pair, Refresh. |
| Panel | Buttons next to each window. The first one switches the phone screen on/off (the mirror restarts for a second). |
| Keyboard | With the mirror window in front: ⌘O screen off, ⌘⇧O screen on, ⌘H home, ⌘B back, ⌘S recents, ⌘↑/⌘↓ volume, ⌘R rotate the window only (the panel’s rotate buttons turn the device screen). Full list in the command menu. |
| Wireless | "Pair a new device wirelessly…" once per device, then it connects on its own. |

#### Command line

```bash
R=~/Applications/MirrorBay.app/Contents/Resources/mirrorbay.sh
$R                         # pick and mirror
$R --all                   # mirror every device
$R --commands [serial]     # command menu
$R --action <serial> screenshot   # lock, home, back, recents, volup, voldown,
                                  # notifications, record, rotate-left, rotate-right,
                                  # screen-on, screen-off, menu
```

#### Settings

Everything lives in `~/.config/mirrorbay/`:

| File | |
|---|---|
| `names` | `SERIAL=Name` lines to rename a device |
| `screen-on` | serials whose phone screen stays on while mirroring (toggle from the command menu) |
| `wireless-addresses` | known `ip:port` addresses |
| `windows/` | last window frame per device |
| `apps/` | the small per-device app bundles scrcpy runs from |
| `cache/` | device names, so the Dock menu opens instantly |
| `parked` | minimized devices, mirrored again when you click MirrorBay |
| `last.log` | log of the last runs |

`MIRRORBAY_LANG=en` or `tr` forces the language.

### How it works

- `src/mirrorbay.sh` does the work: finds devices with adb and Bonjour, starts scrcpy, runs commands through adb, and shows dialogs with AppleScript.
- `src/App.swift` is the app in the Dock: it keeps the device list fresh and builds the Dock menu, and calls `mirrorbay.sh` for the work.
- scrcpy runs from a tiny per-device `.app` bundle (a hard link to the scrcpy binary plus an `Info.plist` with the device's name) as a background app (`LSUIElement`, `SDL_MAC_BACKGROUND_APP`), so it gets no Dock icon of its own.
- `src/Panel.swift` is the side panel: a non-activating window that follows the mirror window via `CGWindowListCopyWindowInfo` and quits when scrcpy exits.
- `src/window-frame.js` reads the window frame so it can be restored next time.
- Phone-screen-off mode is scrcpy's `--turn-screen-off --power-off-on-close`.

### Credits

Built on [scrcpy](https://github.com/Genymobile/scrcpy) by Genymobile (Apache 2.0), which does the actual mirroring. MirrorBay doesn't ship scrcpy; it uses the one you install.

### License

[MIT](LICENSE)

---

## Türkçe

MirrorBay, [scrcpy](https://github.com/Genymobile/scrcpy) için küçük bir macOS arayüzüdür. Telefonlarını ve tabletlerini USB'den ya da Wi-Fi'den bulur, her birini ayrı pencerede açar ve günlük işler için gereken şeyleri ekler: pencerenin yanında bir düğme paneli, ekran görüntüsü, ekran kaydı ve sen Mac'ten kullanırken kapalı kalan bir telefon ekranı.

### Özellikler

- **Tek tıkla tüm cihazlar.** USB'deki ve ağdaki cihazları bulur (Android 11+ kablosuz hata ayıklama, Bonjour ile), kablosuz adresleri hatırlar. Hem USB hem Wi-Fi'de olan telefon bir kez listelenir.
- **Dock'ta tek simge.** Cihaz pencereleri Dock'u kendi simgeleriyle doldurmaz. Dock'ta MirrorBay'e sağ tıklayınca cihazların listelenir: birini seçince yansıtılır (açıksa penceresi öne gelir); hepsini yansıtabilir, cihaz komutlarını açabilir, USB'deki cihazı Wi-Fi'ye geçirebilir ya da yeni cihaz eşleştirebilirsin. Cihaz penceresini küçültünce Dock'ta önizleme bırakmak yerine yansıtma durur; MirrorBay'e tıklayınca aynı yerde geri gelir. MirrorBay'den çıkınca cihaz pencereleri de kapanır.
- **Yan düğme paneli.** Her yansıtma penceresinin yanına yapışan ince bir çubuk, pencereyle birlikte hareket eder:
  telefon ekranı aç/kapat · kilitle · ekran görüntüsü · ekran kaydı · ana ekran · geri · son uygulamalar · bildirimler · ses · sola/sağa çevir (cihazı çevirmiş gibi) · diğer komutlar.
  Farenle düğmenin üstüne gelince ne yaptığı yazar.
- **Telefon ekranı kapalı kalır.** Varsayılan olarak yansıtma sırasında cihazın kendi ekranı kapanır ve sen Mac'ten dokunup yazsan da kapalı kalır. Pencereyi kapatınca cihaz ekranı yanmaz, kilitli kalır. Panelden tekrar açabilir ya da bir cihaz için hep açık tutabilirsin.
- **Pencereleri hatırlar.** Her cihazın penceresi en son bıraktığın yerde ve boyutta açılır.
- **Sürükle-bırak ve pano.** Yansıtma penceresine bir APK bırakırsan kurulur; başka bir dosya bırakırsan telefonun İndirilenler klasörüne kopyalanır (sürüklerken bırakma kutusu görünür, aktarım sırasında iptal düğmeli bir ilerleme kutusu çıkar, bitince bildirim gelir). ⌘V, Mac'te kopyaladığın metni telefona yapıştırır (⌘C telefondan Mac'e kopyalar).
- **Ekran görüntüsü ve kayıt.** Ekran görüntüsü klasörüne (yoksa Masaüstüne) kaydedilir; ekran görüntüsü panoya da kopyalanır.
- **Komut menüsü.** Ekranı aç ve kilidi kaldır, hızlı ayarlar, sessiz, döndür / otomatik döndürme, APK yükle, yeniden başlat, kapat (onaylı), klavye kısayolları.
- **Kablosuz yardımcıları.** Yeni cihazı eşleştirme koduyla eşleştir ya da USB'deki cihazı Wi-Fi'ye geçir.
- **Türkçe ve İngilizce.** macOS diline göre.

### Gereksinimler

- macOS 13 veya üstü
- [Homebrew](https://brew.sh), ardından [scrcpy](https://github.com/Genymobile/scrcpy) ve adb (scrcpy adb'yi beraberinde getirmez):
  `brew install scrcpy && brew install --cask android-platform-tools`
- Yalnızca kendin derleyeceksen Xcode Command Line Tools: `xcode-select --install`
- scrcpy ya da adb eksikse MirrorBay onları (gerekirse Homebrew'u da) bir Terminal penceresinde kurmayı önerir.
- Cihazda: Geliştirici seçenekleri → USB hata ayıklama (Wi-Fi için Kablosuz hata ayıklama). İlk USB bağlantısında telefondaki "USB hata ayıklamaya izin verilsin mi?" penceresini onayla.

### Kurulum

[Son sürümden](https://github.com/tekangun/mirrorbay/releases/latest) `MirrorBay-<sürüm>.zip` dosyasını indir, aç ve MirrorBay'i Uygulamalar'a taşı (macOS ilk açılışı engellerse aşağıya bak). Ya da kendin derle:

```bash
git clone https://github.com/tekangun/mirrorbay.git
cd mirrorbay
./install.sh
```

**MirrorBay** derlenip `~/Applications` içine kurulur (başka bir klasör için ilk argüman olarak ver, örneğin `./install.sh /Applications`). Uygulamayı sonra istediğin yere taşıyabilirsin.

MirrorBay'i açınca cihazlar yansıtılır. Tek cihaz varsa hemen açar; zaten açıksa komut menüsünü gösterir. Birden fazla varsa hangilerini istediğini sorar; aynı listede komut menüsü için "Cihaz komutları" da var.

Uygulamayı birine onun Mac'inde derlemeden vermek için `./install.sh --zip` çalıştırıp `build/MirrorBay-<sürüm>.zip` dosyasını gönder (Apple Silicon ve Intel, macOS 13+). MirrorBay ilk açılışta scrcpy ve adb'yi kurmayı önerir.

Uygulamalar ad-hoc imzalıdır. macOS ilk açılışı engellerse **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç** (macOS 15 öncesinde: uygulamaya sağ tıkla → **Aç**). Yan panel çıkmazsa `xattr -cr /Applications/MirrorBay.app` çalıştır (uygulamayı koyduğun yolu yaz).

### Windows (önizleme)

Windows sürümü ayrı bir uygulamadır (`windows/` klasöründe); 64 bit Windows 10 ve 11'de çalışır. Dock yerine saatin yanındaki bildirim alanında durur: simgeye tıklayınca yansıtma pencereleri öne gelir ya da cihaz seçersin; sağ tıklayınca cihaz menüsü, komutlar, kablosuza geçirme ve eşleştirme açılır.

- `MirrorBay-Windows-<sürüm>.zip` dosyasını aç ve `MirrorBay.exe`'yi çalıştır; kurulum yok. scrcpy eksikse resmi sürümünü (adb dahil) indirmeyi önerir.
- Uygulama imzalı değil, bu yüzden SmartScreen ilk açılışta uyarabilir: **Ek bilgi → Yine de çalıştır**.
- Telefon USB'den görünmüyorsa telefon üreticisinin USB sürücüsünü kur.
- Yan panel ve komutlar Mac'tekiyle aynı. Farklar: küçültülen pencereler görev çubuğunda kalır, kısayollarda ⌘ yerine Alt kullanılır, pencereye bırakılan dosyaları doğrudan scrcpy aktarır (ilerleme kutusu yok) ve ayarlar `%APPDATA%\MirrorBay` altındadır.
- Kendin derlemek için [.NET 10 SDK](https://dotnet.microsoft.com/download) ya da üstü yeterli; Windows (Git Bash), macOS veya Linux'ta: `windows/build.sh`

### Kullanım

| | |
|---|---|
| Yansıt | **MirrorBay**'i aç. Cihazları seç ya da "Hepsini yansıt". |
| Dock menüsü | Dock'ta MirrorBay'e sağ tıkla: cihazlar (✓ = yansıtılıyor), Hepsini Yansıt, Cihaz Komutları, Kablosuza Geçir, Eşleştir, Yenile. |
| Panel | Her pencerenin yanındaki düğmeler. İlki telefon ekranını açar/kapatır (yansıtma bir saniyeliğine yeniden başlar). |
| Klavye | Yansıtma penceresi öndeyken: ⌘O ekranı kapat, ⌘⇧O aç, ⌘H ana ekran, ⌘B geri, ⌘S son uygulamalar, ⌘↑/⌘↓ ses, ⌘R yalnızca pencereyi döndürür (paneldeki çevir düğmeleri cihaz ekranını çevirir). Tam liste komut menüsünde. |
| Kablosuz | "Yeni cihazı kablosuz eşleştir…" her cihaz için bir kez; sonra kendiliğinden bağlanır. |

#### Komut satırı

```bash
R=~/Applications/MirrorBay.app/Contents/Resources/mirrorbay.sh
$R                         # seç ve yansıt
$R --all                   # tüm cihazları yansıt
$R --commands [seri]       # komut menüsü
$R --action <seri> screenshot   # lock, home, back, recents, volup, voldown,
                                # notifications, record, rotate-left, rotate-right,
                                  # screen-on, screen-off, menu
```

#### Ayarlar

Hepsi `~/.config/mirrorbay/` altında:

| Dosya | |
|---|---|
| `names` | Cihazı yeniden adlandırmak için `SERİ=Ad` satırları |
| `screen-on` | Yansıtırken telefon ekranı açık kalacak cihazlar (komut menüsünden değiştirilir) |
| `wireless-addresses` | Bilinen `ip:port` adresleri |
| `windows/` | Cihaz başına son pencere konumu ve boyutu |
| `apps/` | scrcpy'nin içinden çalıştığı, cihaz başına küçük uygulama paketleri |
| `cache/` | Dock menüsü hemen açılsın diye cihaz adları |
| `parked` | Küçültülen cihazlar; MirrorBay'e tıklayınca yeniden yansıtılır |
| `last.log` | Son çalıştırmaların kaydı |

`MIRRORBAY_LANG=en` ya da `tr` dili zorlar.

### Nasıl çalışır

- İşi `src/mirrorbay.sh` yapar: cihazları adb ve Bonjour ile bulur, scrcpy'yi başlatır, komutları adb ile gönderir, pencereleri AppleScript ile gösterir.
- `src/App.swift` Dock'taki uygulamadır: cihaz listesini güncel tutar, Dock menüsünü kurar, işi `mirrorbay.sh`'ye yaptırır.
- scrcpy, cihaz başına küçük bir `.app` paketinin içinden (scrcpy dosyasına sabit bağlantı ve cihazın adını taşıyan bir `Info.plist`) arka plan uygulaması olarak çalışır (`LSUIElement`, `SDL_MAC_BACKGROUND_APP`), bu yüzden Dock'ta kendi simgesi olmaz.
- `src/Panel.swift` yan paneldir: öne gelmeyen bir pencere, yansıtma penceresini `CGWindowListCopyWindowInfo` ile izler ve scrcpy kapanınca kendisi de kapanır.
- `src/window-frame.js` pencere konumunu okur ki bir sonraki açılışta geri yüklensin.
- Telefon ekranı kapalı mod, scrcpy'nin `--turn-screen-off --power-off-on-close` seçenekleridir.

### Teşekkür

Asıl yansıtmayı yapan, Genymobile'ın [scrcpy](https://github.com/Genymobile/scrcpy) projesidir (Apache 2.0). MirrorBay scrcpy'yi içinde dağıtmaz, senin kurduğunu kullanır.

### Lisans

[MIT](LICENSE)
