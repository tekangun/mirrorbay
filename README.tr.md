<img src="docs/icon.png" width="128" alt="MirrorBay icon">

# MirrorBay

**Android cihazlarını Mac'te yansıt ve yönet: her biri kendi adıyla ayrı pencerede, yanında bir düğme paneliyle.**

[English](README.md)

MirrorBay, [scrcpy](https://github.com/Genymobile/scrcpy) için küçük bir macOS arayüzüdür. Telefonlarını ve tabletlerini USB'den ya da Wi-Fi'den bulur, her birini ayrı pencerede açar ve günlük işler için gereken şeyleri ekler: pencerenin yanında bir düğme paneli, ekran görüntüsü, ekran kaydı ve sen Mac'ten kullanırken kapalı kalan bir telefon ekranı.

## Özellikler

- **Tek tıkla tüm cihazlar.** USB'deki ve ağdaki cihazları bulur (Android 11+ kablosuz hata ayıklama, Bonjour ile), kablosuz adresleri hatırlar. Hem USB hem Wi-Fi'de olan telefon bir kez listelenir.
- **Dock'ta kendi adıyla.** Her cihaz Dock'ta ve menü çubuğunda kendi adıyla görünür ("Galaxy A31", "Pixel 9"); hepsi aynı "scrcpy" simgesi olmaz.
- **Yan düğme paneli.** Her yansıtma penceresinin yanına yapışan ince bir çubuk, pencereyle birlikte hareket eder:
  telefon ekranı aç/kapat · kilitle · ekran görüntüsü · ekran kaydı · ana ekran · geri · son uygulamalar · bildirimler · ses · diğer komutlar.
  Farenle düğmenin üstüne gelince ne yaptığı yazar.
- **Telefon ekranı kapalı kalır.** Varsayılan olarak yansıtma sırasında cihazın kendi ekranı kapanır ve sen Mac'ten dokunup yazsan da kapalı kalır. Pencereyi kapatınca cihaz ekranı yanmaz, kilitli kalır. Panelden tekrar açabilir ya da bir cihaz için hep açık tutabilirsin.
- **Pencereleri hatırlar.** Her cihazın penceresi en son bıraktığın yerde ve boyutta açılır.
- **Ekran görüntüsü ve kayıt.** Ekran görüntüsü klasörüne (yoksa Masaüstüne) kaydedilir; ekran görüntüsü panoya da kopyalanır.
- **Komut menüsü.** Ekranı aç ve kilidi kaldır, hızlı ayarlar, sessiz, APK yükle, yeniden başlat, kapat (onaylı), klavye kısayolları.
- **Kablosuz yardımcıları.** Yeni cihazı eşleştirme koduyla eşleştir ya da USB'deki cihazı Wi-Fi'ye geçir.
- **Türkçe ve İngilizce.** macOS diline göre.

## Gereksinimler

- macOS 13 veya üstü
- [scrcpy](https://github.com/Genymobile/scrcpy) ve adb: `brew install scrcpy`
- Derlemek için Xcode Command Line Tools: `xcode-select --install`
- Cihazda: Geliştirici seçenekleri → USB hata ayıklama (Wi-Fi için Kablosuz hata ayıklama)

## Kurulum

```bash
git clone https://github.com/tekangun/mirrorbay.git
cd mirrorbay
./install.sh
```

`~/Applications` içine iki uygulama derlenip kurulur (başka bir klasör için ilk argüman olarak ver):

- **MirrorBay**: cihazları yansıtır. Tek cihaz varsa hemen açar; zaten açıksa komut menüsünü gösterir. Birden fazla varsa hangilerini istediğini sorar.
- **MirrorBay Commands**: komut menüsünü doğrudan açar. Dock'ta tutmak için kullanışlı.

Uygulamalar ad-hoc imzalıdır. macOS ilk açılışı engellerse uygulamaya sağ tıkla → **Aç**.

## Kullanım

| | |
|---|---|
| Yansıt | **MirrorBay**'i aç. Cihazları seç ya da "Hepsini yansıt". |
| Panel | Her pencerenin yanındaki düğmeler. İlki telefon ekranını açar/kapatır (yansıtma bir saniyeliğine yeniden başlar). |
| Klavye | Yansıtma penceresi öndeyken: ⌘O ekranı kapat, ⌘⇧O aç, ⌘H ana ekran, ⌘B geri, ⌘S son uygulamalar, ⌘↑/⌘↓ ses, ⌘R döndür. Tam liste komut menüsünde. |
| Kablosuz | "Yeni cihazı kablosuz eşleştir…" her cihaz için bir kez; sonra kendiliğinden bağlanır. |

### Komut satırı

```bash
R=~/Applications/MirrorBay.app/Contents/Resources/mirrorbay.sh
$R                         # seç ve yansıt
$R --all                   # tüm cihazları yansıt
$R --commands [seri]       # komut menüsü
$R --action <seri> screenshot   # lock, home, back, recents, volup, voldown,
                                # notifications, record, screen-on, screen-off, menu
```

### Ayarlar

Hepsi `~/.config/mirrorbay/` altında:

| Dosya | |
|---|---|
| `names` | Cihazı yeniden adlandırmak için `SERİ=Ad` satırları |
| `screen-on` | Yansıtırken telefon ekranı açık kalacak cihazlar (komut menüsünden değiştirilir) |
| `wireless-addresses` | Bilinen `ip:port` adresleri |
| `windows/` | Cihaz başına son pencere konumu ve boyutu |
| `apps/` | Her cihaza Dock adını veren küçük uygulama paketleri |
| `last.log` | Son çalıştırmaların kaydı |

`MIRRORBAY_LANG=en` ya da `tr` dili zorlar.

## Nasıl çalışır

- İşi `src/mirrorbay.sh` yapar: cihazları adb ve Bonjour ile bulur, scrcpy'yi başlatır, komutları adb ile gönderir, pencereleri AppleScript ile gösterir.
- Dock adı için scrcpy, cihaz başına küçük bir `.app` paketinin içinden çalışır (scrcpy dosyasına sabit bağlantı ve cihazın adını taşıyan bir `Info.plist`) ve LaunchServices ile açılır.
- `src/Panel.swift` yan paneldir: öne gelmeyen bir pencere, yansıtma penceresini `CGWindowListCopyWindowInfo` ile izler ve scrcpy kapanınca kendisi de kapanır.
- `src/window-frame.js` pencere konumunu okur ki bir sonraki açılışta geri yüklensin.
- Telefon ekranı kapalı mod, scrcpy'nin `--turn-screen-off --power-off-on-close` seçenekleridir.

## Teşekkür

Asıl yansıtmayı yapan, Genymobile'ın [scrcpy](https://github.com/Genymobile/scrcpy) projesidir (Apache 2.0). MirrorBay scrcpy'yi içinde dağıtmaz, senin kurduğunu kullanır.

## Lisans

[MIT](LICENSE)
