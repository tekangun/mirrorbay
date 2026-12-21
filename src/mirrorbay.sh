#!/bin/bash
# MirrorBay — mirror and control Android devices (USB or wireless) on macOS with scrcpy.
#
#   mirrorbay.sh                 find devices, pick, mirror (if already open: command menu)
#   mirrorbay.sh --all           mirror every connected device without asking
#   mirrorbay.sh --commands [s]  device command menu (screen on/off, screenshot, …)
#   mirrorbay.sh --action <serial> <action>   fast path used by the side panel buttons
#   mirrorbay.sh --list | --scan | --mirror <s> | --restore | --stop-all | --pair | --to-wifi <s>   Dock menu
#
# Every device gets its own tiny .app bundle (~/.config/mirrorbay/apps/<serial>/<Name>.app)
# that runs scrcpy as a background app: it has no Dock icon of its own, the MirrorBay app's
# Dock menu lists the devices instead.
# Rename a device: add "SERIAL=Any Name" to ~/.config/mirrorbay/names.
#
# The UI is English or Turkish, following the macOS language (override: MIRRORBAY_LANG=en|tr).

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/Applications/scrcpy:$PATH"
STATE_DIR="$HOME/.config/mirrorbay"
KNOWN="$STATE_DIR/wireless-addresses"   # known ip:port list
NAMES="$STATE_DIR/names"                # SERIAL=Name (optional, edit by hand)
APPS="$STATE_DIR/apps"                  # per-device app bundles
PARKED="$STATE_DIR/parked"              # minimized devices: mirror stopped, back on a MirrorBay click
CACHE="$STATE_DIR/cache"                # adb serial → hardware serial + name (asking the device is slow)
WIN="$STATE_DIR/windows"                # last window frame per device
SCREENON="$STATE_DIR/screen-on"         # default is phone screen OFF while mirroring; serials here keep it on
LOG="$STATE_DIR/last.log"
mkdir -p "$STATE_DIR" "$APPS" "$WIN" "$CACHE"; touch "$KNOWN" "$NAMES" "$SCREENON" "$PARKED"
exec 2>>"$LOG"

SELF="$0"
RES_DIR="$(cd "$(dirname "$0")" && pwd)"
TITLE="MirrorBay"
# Limited bit rate / size so wireless mirroring stays smooth
SCRCPY_OPTS=(--video-bit-rate=8M --max-size=1920 --stay-awake)
TITLEBAR=32   # macOS title bar height (pt); scrcpy positions the content area

# ───────────────────────── Language ─────────────────────────

LANG_UI="${MIRRORBAY_LANG:-}"
if [ -z "$LANG_UI" ]; then
  case "$(defaults read -g AppleLanguages 2>/dev/null | tr -d ' "(),\n' | cut -c1-2)" in
    tr) LANG_UI=tr ;; *) LANG_UI=en ;;
  esac
fi

# fmt "text with {}" value → replaces {} with value
fmt() { local m="$1"; printf '%s' "${m//\{\}/$2}"; }

if [ "$LANG_UI" = tr ]; then
  B_OK="Tamam"; B_CANCEL="Vazgeç"; B_CONTINUE="Devam"
  K_USB="USB"; K_WIFI="Kablosuz"
  M_MISSING="MirrorBay'in çalışması için şu eksik: {}

Şimdi kurulsun mu? Bir Terminal penceresi açılır ve kurulum orada ilerler."
  M_NEED_BREW="Önce Homebrew (https://brew.sh) kurulacak. Mac parolan Terminal'de sorulur; yönetici hesabı gerekir."
  B_INSTALL="Kur"
  M_INSTALLING="Kurulum Terminal penceresinde sürüyor."
  S_BREW="Homebrew kuruluyor. Parola sorulursa Mac parolanı yaz (yazarken görünmez)."
  S_DONE="Kurulum tamam. MirrorBay açılıyor; bu pencereyi kapatabilirsin."
  S_FAIL="Kurulum tamamlanamadı. Yukarıdaki hatayı kontrol edip MirrorBay'i yeniden aç."
  M_UNAUTH="Bir cihaz bağlı ama bu Mac'e henüz izin vermemiş. Telefonun kilidini aç, 'USB hata ayıklamaya izin verilsin mi?' penceresini onayla ve MirrorBay'i yeniden aç."
  M_ALREADY="{} zaten açık"
  M_NO_ROTATE="Bu ekran dönmüyor: açık uygulama (ya da ana ekran) yalnızca tek yönde çalışıyor."
  M_NO_WIFI="Cihaz Wi-Fi'ye bağlı görünmüyor."
  M_WIFI_READY="{} kablosuz hazır, kabloyu çıkarabilirsin"
  M_WIFI_FAIL="Kablosuz bağlantı kurulamadı ({})."
  M_PAIR_INTRO="Telefonda: Geliştirici seçenekleri → Kablosuz hata ayıklama → 'Cihazı eşleştirme koduyla eşleştir'e dokun.

Kod ekranda görününce Devam'a bas."
  M_PAIR_FOUND="Telefon bulundu ({}).

6 haneli eşleştirme kodu:"
  M_PAIR_ADDR="Telefon otomatik bulunamadı. Eşleştirme ekranında yazan IP adresi ve bağlantı noktası (ör. 192.168.1.20:41234):"
  M_PAIR_CODE="6 haneli eşleştirme kodu:"
  M_PAIR_OK="Eşleştirildi. Artık kablo gerekmez."
  M_PAIR_FAIL="Eşleştirme başarısız. IP:port ve kodu kontrol et."
  M_SHOT_OK="Kaydedildi ve panoya kopyalandı: {}"
  M_SHOT_FAIL="Ekran görüntüsü alınamadı."
  M_REC_WORD="kayıt"
  M_REC_SAVED="Kayıt kaydedildi: {}"
  M_REC_FAIL="Kayıt dosyası alınamadı."
  M_REC_START="Ekran kaydı başladı (en fazla 3 dk). Durdurmak için kayıt düğmesine tekrar bas."
  M_APK_PROMPT="Yüklenecek APK dosyası:"
  M_APK_INSTALLING="Yükleniyor: {}"
  M_APK_OK="Yüklendi: {}"
  M_APK_FAIL="Yüklenemedi:"
  M_PUSHING="Telefona kopyalanıyor: {}"; M_PUSH_OK="Telefona kopyalandı (İndirilenler): {}"; M_PUSH_FAIL="Telefona kopyalanamadı:"
  M_SHORTCUTS_TITLE="Kısayollar"
  M_SHORTCUTS="Yansıtma penceresi öndeyken (⌘ yerine sol ⌥ da olur):

⌘P   Güç tuşu (ekranı aç/kapat)
⌘O   Telefonun ekranını kapat, yansıtma sürsün
⌘⇧O   Telefonun ekranını aç
⌘H   Ana ekran      ⌘B   Geri      ⌘S   Son uygulamalar
⌘N   Bildirimleri aç      ⌘⇧N   Kapat
⌘↑ / ⌘↓   Ses aç / kıs
⌘R   Ekranı döndür      ⌘F   Tam ekran
⌘G   Gerçek boyut (1:1)      ⌘W   Siyah kenarları at
⌘C / ⌘V   Pano (Mac ↔ telefon)
⌘Q   Yansıtmayı kapat
Sağ tık   Geri (ekran kapalıysa ekranı açar)
APK dosyasını pencereye sürükle   Yükle
Başka dosya sürükle   Telefona kopyala (/sdcard/Download)"
  M_PICK_CMD="{} — komut seç:"
  M_PICK_DEVICE="Hangi cihaza komut gönderilsin?"
  M_NO_DEVICE="Bağlı cihaz yok."
  M_REBOOT_Q="{} yeniden başlatılsın mı?"; B_REBOOT="Yeniden başlat"
  M_OFF_Q="{} kapatılsın mı? Tekrar açmak için cihazın güç tuşuna basman gerekir."; B_POWEROFF="Kapat"
  M_PREF_ON="Bundan sonra {} yansıtılırken telefon ekranı açık kalacak."
  M_PREF_OFF="Bundan sonra {} yansıtılırken telefon ekranı kapalı kalacak."
  C_SCREEN_OFF="🖤 Telefon ekranını kapat, yansıtma sürsün"
  C_SCREEN_ON="🔆 Telefon ekranını aç (yansıtma sürer)"
  C_PREF_OFF="📌 Yansıtırken telefon ekranı: hep kapalı ✓"
  C_PREF_ON="📌 Yansıtırken telefon ekranı: hep açık ✓"
  C_UNLOCK="🔓 Ekranı aç ve kilidi kaldır"
  C_LOCK="🔒 Cihazı kilitle (yansıtma da kararır)"
  C_SHOT="📷 Ekran görüntüsü al"
  C_REC_START="🎬 Ekran kaydını başlat"
  C_REC_STOP="⏹ Ekran kaydını durdur ve kaydet"
  C_HOME="🏠 Ana ekran"; C_BACK="◀︎ Geri"; C_RECENTS="▢ Son uygulamalar"
  C_NOTIF="🔔 Bildirimleri aç"; C_QS="⚙️ Hızlı ayarları aç"
  C_VOLUP="🔊 Sesi aç"; C_VOLDN="🔉 Sesi kıs"; C_MUTE="🔇 Sesi kapat / aç"
  C_ROT_L="↺ Ekranı sola çevir"; C_ROT_R="↻ Ekranı sağa çevir"; C_ROT_AUTO="🔄 Otomatik döndürmeyi aç"
  C_APK="📦 APK yükle…"; C_REBOOT="🔁 Cihazı yeniden başlat…"; C_POWEROFF="⏻ Cihazı kapat…"
  C_STOP="✕ Yansıtmayı durdur"; C_MIRROR="▶︎ Yansıt"; C_KEYS="⌨️ Klavye kısayolları"
  L_ALL="▶︎ Hepsini yansıt"
  L_CMD="⚙️ Cihaz komutları (ekran aç/kapat, görüntü al…)"
  L_PAIR="＋ Yeni cihazı kablosuz eşleştir…"
  L_TOWIFI="↺ USB'deki cihazı kablosuza geçir…"
  L_OPEN="● açık"
  L_PICK_WIFI="Hangi cihaz kablosuza geçsin?"
  L_PROMPT="Yansıtılacak cihazları seç (⌘ ile birden fazla):"
  L_NONE="Bağlı cihaz bulunamadı. Telefonda Geliştirici seçenekleri açık olmalı. USB: 'USB hata ayıklama' açık olsun. Kablosuz: aynı Wi-Fi ve 'Kablosuz hata ayıklama'."
else
  B_OK="OK"; B_CANCEL="Cancel"; B_CONTINUE="Continue"
  K_USB="USB"; K_WIFI="Wireless"
  M_MISSING="MirrorBay can't run without: {}

Install now? A Terminal window opens and the setup runs there."
  M_NEED_BREW="Homebrew (https://brew.sh) is installed first. Terminal asks for your Mac password; an administrator account is needed."
  B_INSTALL="Install"
  M_INSTALLING="Setup is still running in the Terminal window."
  S_BREW="Installing Homebrew. If asked, type your Mac password (it stays invisible)."
  S_DONE="Setup finished. Opening MirrorBay; you can close this window."
  S_FAIL="Setup didn't finish. Check the error above, then open MirrorBay again."
  M_UNAUTH="A device is connected but hasn't allowed this Mac yet. Unlock the phone, accept 'Allow USB debugging?' and open MirrorBay again."
  M_ALREADY="{} is already open"
  M_NO_ROTATE="This screen doesn't rotate: the open app (or home screen) only works in one orientation."
  M_NO_WIFI="The device doesn't seem to be on Wi-Fi."
  M_WIFI_READY="{} is ready over Wi-Fi, you can unplug the cable"
  M_WIFI_FAIL="Could not connect wirelessly ({})."
  M_PAIR_INTRO="On the phone: Developer options → Wireless debugging → tap 'Pair device with pairing code'.

Press Continue when the code is on screen."
  M_PAIR_FOUND="Phone found ({}).

6-digit pairing code:"
  M_PAIR_ADDR="Couldn't find the phone automatically. Enter the IP address and port shown on the pairing screen (e.g. 192.168.1.20:41234):"
  M_PAIR_CODE="6-digit pairing code:"
  M_PAIR_OK="Paired. No cable needed from now on."
  M_PAIR_FAIL="Pairing failed. Check the IP:port and the code."
  M_SHOT_OK="Saved and copied to clipboard: {}"
  M_SHOT_FAIL="Couldn't take a screenshot."
  M_REC_WORD="recording"
  M_REC_SAVED="Recording saved: {}"
  M_REC_FAIL="Couldn't fetch the recording."
  M_REC_START="Screen recording started (3 min max). Press the record button again to stop."
  M_APK_PROMPT="APK file to install:"
  M_APK_INSTALLING="Installing: {}"
  M_APK_OK="Installed: {}"
  M_APK_FAIL="Install failed:"
  M_PUSHING="Copying to phone: {}"; M_PUSH_OK="Copied to phone (Download): {}"; M_PUSH_FAIL="Could not copy to phone:"
  M_SHORTCUTS_TITLE="Shortcuts"
  M_SHORTCUTS="With the mirror window in front (left ⌥ works instead of ⌘ too):

⌘P   Power button (screen on/off)
⌘O   Turn the phone screen off, keep mirroring
⌘⇧O   Turn the phone screen on
⌘H   Home      ⌘B   Back      ⌘S   Recent apps
⌘N   Open notifications      ⌘⇧N   Close them
⌘↑ / ⌘↓   Volume up / down
⌘R   Rotate screen      ⌘F   Full screen
⌘G   Pixel-perfect size (1:1)      ⌘W   Remove black borders
⌘C / ⌘V   Clipboard (Mac ↔ phone)
⌘Q   Stop mirroring
Right click   Back (turns the screen on if it is off)
Drop an APK on the window   Install it
Drop any other file   Copy to phone (/sdcard/Download)"
  M_PICK_CMD="{} — choose a command:"
  M_PICK_DEVICE="Send commands to which device?"
  M_NO_DEVICE="No device connected."
  M_REBOOT_Q="Restart {}?"; B_REBOOT="Restart"
  M_OFF_Q="Power off {}? You will need the device's power button to turn it back on."; B_POWEROFF="Power off"
  M_PREF_ON="From now on the phone screen stays on while {} is mirrored."
  M_PREF_OFF="From now on the phone screen stays off while {} is mirrored."
  C_SCREEN_OFF="🖤 Turn phone screen off, keep mirroring"
  C_SCREEN_ON="🔆 Turn phone screen on (keeps mirroring)"
  C_PREF_OFF="📌 Phone screen while mirroring: always off ✓"
  C_PREF_ON="📌 Phone screen while mirroring: always on ✓"
  C_UNLOCK="🔓 Wake and dismiss lock screen"
  C_LOCK="🔒 Lock device (mirror goes dark too)"
  C_SHOT="📷 Take screenshot"
  C_REC_START="🎬 Start screen recording"
  C_REC_STOP="⏹ Stop and save screen recording"
  C_HOME="🏠 Home"; C_BACK="◀︎ Back"; C_RECENTS="▢ Recent apps"
  C_NOTIF="🔔 Open notifications"; C_QS="⚙️ Open quick settings"
  C_VOLUP="🔊 Volume up"; C_VOLDN="🔉 Volume down"; C_MUTE="🔇 Mute / unmute"
  C_ROT_L="↺ Rotate screen left"; C_ROT_R="↻ Rotate screen right"; C_ROT_AUTO="🔄 Turn auto-rotate on"
  C_APK="📦 Install APK…"; C_REBOOT="🔁 Restart device…"; C_POWEROFF="⏻ Power off device…"
  C_STOP="✕ Stop mirroring"; C_MIRROR="▶︎ Mirror"; C_KEYS="⌨️ Keyboard shortcuts"
  L_ALL="▶︎ Mirror all"
  L_CMD="⚙️ Device commands (screen on/off, screenshot…)"
  L_PAIR="＋ Pair a new device wirelessly…"
  L_TOWIFI="↺ Switch a USB device to wireless…"
  L_OPEN="● open"
  L_PICK_WIFI="Which device should go wireless?"
  L_PROMPT="Choose devices to mirror (⌘-click for several):"
  L_NONE="No device found. Developer options must be enabled on the phone. USB: turn on 'USB debugging'. Wireless: same Wi-Fi and 'Wireless debugging'."
fi

# ───────────────────────── Helpers ─────────────────────────

# Escape a string for AppleScript
q() { local s="${1//\\/\\\\}"; printf '"%s"' "${s//\"/\\\"}"; }
notify() { osascript -e "display notification $(q "$1") with title $(q "${2:-$TITLE}")" >/dev/null; }
alert()  { osascript -e "display dialog $(q "$1") with title $(q "$TITLE") buttons {$(q "$B_OK")} default button 1 with icon caution" >/dev/null; }
ask()    { osascript -e "text returned of (display dialog $(q "$1") default answer \"\" with title $(q "$TITLE"))" 2>/dev/null; }
confirm() { osascript -e "display dialog $(q "$1") with title $(q "$TITLE") buttons {$(q "$B_CANCEL"), $(q "$2")} default button 1 cancel button 1 with icon caution" >/dev/null 2>&1; }
# choose "prompt" "with multiple selections allowed"|"" item… → chosen item(s), one per line
choose() {
  local prompt="$1" multi="$2"; shift 2
  local list; list=$(for i in "$@"; do printf '%s,' "$(q "$i")"; done); list="{${list%,}}"
  osascript -e "set r to choose from list $list with title $(q "$TITLE") with prompt $(q "$prompt") $multi
if r is false then return \"\"
set AppleScript's text item delimiters to linefeed
return r as text" 2>/dev/null
}
# Run with a time limit (macOS has no timeout(1))
tlimit() { perl -e 'alarm shift; exec @ARGV' "$@"; }

# ───────────────────────── scrcpy / adb ─────────────────────────

SCRCPY="$(command -v scrcpy)"
export ADB="${ADB:-$(command -v adb)}"
# Missing tools are installed in a Terminal window: the user sees the progress and can type the
# password Homebrew asks for (adb does not come with Homebrew's scrcpy)
SETUP="$STATE_DIR/setup.command"
setup_script() {
  printf '#!/bin/bash\n'
  printf 'export PATH=%q\n' "$PATH"
  printf 'fail() { echo; echo %q; exit 1; }\n' "$S_FAIL"
  cat <<'EOS'
if ! command -v brew >/dev/null; then
EOS
  printf '  echo %q\n' "$S_BREW"
  cat <<'EOS'
  installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || fail
  /bin/bash -c "$installer" || fail
  hash -r
  command -v brew >/dev/null || fail
fi
EOS
  [ -z "$SCRCPY" ] && printf 'brew install scrcpy || fail\n'
  [ -z "$ADB" ] && printf 'brew install --cask android-platform-tools || fail\n'
  printf 'echo; echo %q\n' "$S_DONE"
  printf 'open -b io.github.tekangun.mirrorbay\n'
}
missing_tools() {
  local names="" text c
  if pgrep -f -- "$SETUP" >/dev/null; then notify "$M_INSTALLING"; return; fi
  [ -z "$SCRCPY" ] && names="scrcpy"
  [ -z "$ADB" ] && names="${names:+$names, }adb"
  text="$(fmt "$M_MISSING" "$names")"
  command -v brew >/dev/null || text="$text

$M_NEED_BREW"
  c=$(osascript -e "button returned of (display dialog $(q "$text") with title $(q "$TITLE") buttons {$(q "$B_CANCEL"), $(q "$B_INSTALL")} default button 2 with icon caution)" 2>/dev/null)
  [ "$c" = "$B_INSTALL" ] || return
  setup_script > "$SETUP" && chmod +x "$SETUP" && open "$SETUP"
}
if [ -z "$SCRCPY" ] || [ -z "$ADB" ]; then
  # The app calls these in the background every few seconds: no dialog for them
  case "$1" in --list|--scan|--stop-all|--restore) ;; *) missing_tools ;; esac
  exit 1
fi
# Resolve Homebrew's symlink to find scrcpy-server next to the real binary
SCRCPY_REAL="$(perl -MCwd=abs_path -e 'print abs_path(shift)' "$SCRCPY")"
if [ -z "$SCRCPY_SERVER_PATH" ]; then
  for c in "$(dirname "$SCRCPY_REAL")/scrcpy-server" "$(dirname "$SCRCPY_REAL")/../share/scrcpy/scrcpy-server"; do
    [ -f "$c" ] && { SCRCPY_SERVER_PATH="$(perl -MCwd=abs_path -e 'print abs_path(shift)' "$c")"; break; }
  done
fi
SCRCPY_ICON="$(dirname "$SCRCPY_REAL")/scrcpy.png"
[ -f "$SCRCPY_ICON" ] || SCRCPY_ICON="$(dirname "$SCRCPY_REAL")/../share/icons/hicolor/256x256/apps/scrcpy.png"

# adb's built-in mDNS can miss devices on macOS; use the system's Bonjour instead
export ADB_MDNS_OPENSCREEN=0
adb start-server >/dev/null 2>&1

remember() { grep -qxF "$1" "$KNOWN" || echo "$1" >> "$KNOWN"; }

# Find adb services on the network with Bonjour → "ip:port" lines
# $1: _adb-tls-connect._tcp (connect) or _adb-tls-pairing._tcp (pairing)
dnssd_find() {
  local type="$1" tmp name hostport host port ip
  tmp=$(mktemp)
  script -q /dev/null dns-sd -B "$type" local. </dev/null >"$tmp" 2>/dev/null & local p=$!; sleep 2; kill $p 2>/dev/null; wait $p 2>/dev/null
  tr -d '\r' <"$tmp" | awk '$2=="Add"{print $NF}' | sort -u | while read -r name; do
    script -q /dev/null dns-sd -L "$name" "$type" local. </dev/null >"$tmp.l" 2>/dev/null & local q=$!; sleep 1.5; kill $q 2>/dev/null; wait $q 2>/dev/null
    hostport=$(grep -o 'reached at [^ ]*' "$tmp.l" | head -1 | cut -d' ' -f3)
    host=${hostport%:*}; port=${hostport##*:}
    ip=$(dscacheutil -q host -a name "${host%.}" | awk '/ip_address/{print $2; exit}')
    [ -n "$ip" ] && [ -n "$port" ] && echo "$ip:$port"
  done
  rm -f "$tmp" "$tmp.l"
}

# Connect wireless devices: mDNS first (Android 11+ wireless debugging), then known addresses
connect_wireless() {
  { adb mdns services 2>/dev/null | awk '/_adb-tls-connect/ {print $NF}'; dnssd_find _adb-tls-connect._tcp; } \
    | sort -u | while read -r addr; do
    tlimit 5 adb connect "$addr" >/dev/null 2>&1
  done
  while read -r addr; do
    [ -n "$addr" ] && tlimit 3 adb connect "$addr" >/dev/null 2>&1
  done < "$KNOWN"
}

# Readable device name: names file > name set on the device > brand + model.
# Strips owner prefixes such as "John's …" / "X adlı kişiye ait …"; adds "Galaxy" to short Samsung names.
friendly_name() {
  local serial="$1" hw="$2" n brand model
  n=$(awk -F= -v k="$hw" '$1==k {sub(/^[^=]*=/,""); print; exit}' "$NAMES")
  [ -n "$n" ] && { echo "$n"; return; }
  n=$(tlimit 4 adb -s "$serial" shell settings get global device_name </dev/null | tr -d '\r')
  [ "$n" = "null" ] && n=""
  n=$(printf '%s' "$n" | sed -E 's/^.* adlı kişiye ait //; s/^.*’s //; s/^.*'"'"'s //')
  brand=$(tlimit 4 adb -s "$serial" shell getprop ro.product.brand </dev/null | tr -d '\r')
  model=$(tlimit 4 adb -s "$serial" shell getprop ro.product.model </dev/null | tr -d '\r')
  if [ -n "$n" ] && [ "$brand" = "samsung" ] && ! printf '%s' "$n" | grep -qi galaxy && [ ${#n} -le 10 ]; then n="Galaxy $n"; fi
  [ -z "$n" ] && n="${brand:+$brand }${model:-Android}"
  printf '%s' "$n" | tr -d '/:"\\' | cut -c1-40
}

# "hw-serial<TAB>name" for an adb serial; cached until the names file changes
device_info() {
  local serial="$1" f hw name
  f="$CACHE/$(printf '%s' "$serial" | tr -c 'A-Za-z0-9._-' '_')"
  if [ -s "$f" ] && [ "$f" -nt "$NAMES" ]; then cat "$f"; return; fi
  hw=$(tlimit 4 adb -s "$serial" shell getprop ro.serialno </dev/null | tr -d '\r'); hw="${hw:-$serial}"
  name=$(friendly_name "$serial" "$hw")
  [ -n "$name" ] && printf '%s\t%s\n' "$hw" "$name" > "$f"
  printf '%s\t%s\n' "$hw" "$name"
}

# "serial<TAB>label<TAB>name<TAB>hw-serial" lines; a phone on both USB and Wi-Fi is listed once (USB wins)
list_devices() {
  local serial hw name kind
  for pass in usb wifi; do
    adb devices | awk 'NR>1 && $2=="device" {print $1}' | while read -r serial; do
      case "$serial" in *:*|*_adb-tls-connect*) kind=wifi ;; *) kind=usb ;; esac
      [ "$kind" = "$pass" ] || continue
      IFS=$'\t' read -r hw name <<< "$(device_info "$serial")"
      echo "$pass	$serial	${hw:-$serial}	$name"
    done
  done | awk -F'\t' -v u="$K_USB" -v w="$K_WIFI" '!seen[$3]++ {
      k = ($1=="usb") ? u : w
      print $2 "\t" $4 " — " k "\t" $4 "\t" $3
    }'
}

# Same line for a single device (fast path, no network scan)
device_line() {
  local serial="$1" hw name k="$K_USB"
  case "$serial" in *:*|*_adb-tls-connect*) k="$K_WIFI" ;; esac
  IFS=$'\t' read -r hw name <<< "$(device_info "$serial")"
  printf '%s\t%s — %s\t%s\t%s\n' "$serial" "$name" "$k" "$name" "$hw"
}

is_running() { pgrep -f -- "scrcpy.* -s $1( |$)" >/dev/null; }
# Is the running mirror in "phone screen off" mode?
running_screenoff() { pgrep -fl -- "scrcpy.* -s $1( |$)" | grep -q -- --turn-screen-off; }
screen_on_pref() { grep -qxF "$1" "$SCREENON"; }
is_parked() { grep -qxF "$1" "$PARKED"; }
unpark() { grep -vxF "$1" "$PARKED" > "$PARKED.tmp"; mv "$PARKED.tmp" "$PARKED"; }
# Minimized: stop the mirror (a background app's minimized window would get its own Dock tile);
# clicking MirrorBay in the Dock mirrors it again, in the same place
park() { is_parked "$1" || echo "$1" >> "$PARKED"; pkill -f -- "scrcpy.* -s $1( |$)"; }
key() { adb -s "$1" shell input keyevent "$2" </dev/null >/dev/null 2>&1; }
# Turn the device as if it were rotated by hand: lock the display rotation one step from where it
# is now (left = counter-clockwise). Apps that only allow one orientation (and the lock screen)
# stay as they are, just like on the device. Auto-rotate comes back from the command menu.
orientation() {
  adb -s "$1" shell dumpsys input </dev/null 2>/dev/null | grep -m1 'Viewport INTERNAL' | grep -o 'orientation=[0-3]' | cut -d= -f2
}
rotate() {
  local serial="$1" dir="$2" cur want prev i
  cur=$(orientation "$serial"); cur="${cur:-0}"
  prev=$(adb -s "$serial" shell wm user-rotation </dev/null 2>/dev/null | tr -d '\r')   # "free" or "lock N"
  if [ "$dir" = left ]; then want=$(( (cur + 1) % 4 )); else want=$(( (cur + 3) % 4 )); fi
  adb -s "$serial" shell wm user-rotation lock "$want" </dev/null >/dev/null 2>&1
  for i in 1 2 3 4 5 6; do sleep 0.3; [ "$(orientation "$serial")" != "$cur" ] && return; done
  # Nothing turned: put the rotation setting back as it was and say why
  case "$prev" in free|lock\ [0-3]) adb -s "$serial" shell wm user-rotation $prev </dev/null >/dev/null 2>&1 ;; esac
  notify "$M_NO_ROTATE"
}

# Per-device .app bundle: names the scrcpy process after the device and keeps it out of the Dock
device_app() {
  local name="$1" hw="$2" dir app plist id want
  dir="$APPS/$(printf '%s' "$hw" | tr -c 'A-Za-z0-9._-' '_')"
  app="$dir/$name.app"
  for old in "$dir"/*.app; do [ -d "$old" ] && [ "$old" != "$app" ] && rm -rf "$old"; done   # renamed
  if [ ! -x "$app/Contents/MacOS/scrcpy" ] || [ "$SCRCPY_REAL" -nt "$app/Contents/MacOS/scrcpy" ]; then
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    rm -f "$app/Contents/MacOS/scrcpy"
    ln "$SCRCPY_REAL" "$app/Contents/MacOS/scrcpy" 2>/dev/null || cp -f "$SCRCPY_REAL" "$app/Contents/MacOS/scrcpy"
    touch "$app/Contents/MacOS/scrcpy"
  fi
  [ -f "$RES_DIR/AppIcon.icns" ] && cp -f "$RES_DIR/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
  id="io.github.tekangun.mirrorbay.device.$(printf '%s' "$hw" | tr -c 'A-Za-z0-9' '-' | tr 'A-Z' 'a-z')"
  plist="$app/Contents/Info.plist"
  want=$(cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>scrcpy</string>
	<key>CFBundleIdentifier</key><string>$id</string>
	<key>CFBundleName</key><string>$name</string>
	<key>CFBundleDisplayName</key><string>$name</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>LSUIElement</key><true/>
</dict>
</plist>
EOF
)
  if [ "$(cat "$plist" 2>/dev/null)" != "$want" ]; then
    printf '%s\n' "$want" > "$plist"
    codesign -s - --force "$app" >/dev/null 2>&1
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" >/dev/null 2>&1
  fi
  echo "$app"
}

# Once the mirror is up: open the side panel, and save the window frame every few seconds
watch_window() {
  local serial="$1" hw="$2" off="$3" pid b i
  for i in $(seq 1 40); do
    pid=$(pgrep -f -- "scrcpy.* -s $serial( |$)" | head -1); [ -n "$pid" ] && break; sleep 0.25
  done
  [ -z "$pid" ] && return
  [ -x "$RES_DIR/mirrorbay-panel" ] && "$RES_DIR/mirrorbay-panel" "$pid" "$serial" "$RES_DIR/mirrorbay.sh" "$off" >/dev/null 2>&1 &
  sleep 2
  while kill -0 "$pid" 2>/dev/null; do
    b=$(osascript -l JavaScript "$RES_DIR/window-frame.js" "$pid" 2>/dev/null)
    # Empty while minimized/hidden: keep the last one
    [ -n "$b" ] && [ "$b" != "$(cat "$WIN/$hw" 2>/dev/null)" ] && echo "$b" > "$WIN/$hw"
    sleep 3
  done
}

# Last window frame → scrcpy options (ignored if it is no longer on any screen)
window_opts() {
  local hw="$1" x y w h
  read -r x y w h < "$WIN/$hw" 2>/dev/null || return
  [ -n "$h" ] && [ "$w" -ge 150 ] && [ "$h" -ge 150 ] || return
  osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(a){var x=+a[0],y=+a[1];
    var s=$.NSScreen.screens, H=s.objectAtIndex(0).frame.size.height;
    for (var i=0;i<s.count;i++){var f=s.objectAtIndex(i).frame; var top=H-f.origin.y-f.size.height;
      if (x>=f.origin.x-50 && x<f.origin.x+f.size.width-50 && y>=top-50 && y<top+f.size.height-50) return "ok";} return "";}' "$x" "$y" 2>/dev/null | grep -q ok || return
  echo "--window-x=$x --window-y=$((y + TITLEBAR)) --window-width=$w --window-height=$((h - TITLEBAR))"
}

# mirror serial label name hw [screenoff|screenon]
mirror() {
  local serial="$1" label="$2" name="$3" hw="$4" extra="$5" app wopts off=1
  unpark "$serial"
  if is_running "$serial"; then notify "$(fmt "$M_ALREADY" "$name")"; return; fi
  app=$(device_app "$name" "$hw")
  wopts=$(window_opts "$hw")
  screen_on_pref "$hw" && off=0
  [ "$extra" = screenoff ] && off=1
  [ "$extra" = screenon ] && off=0
  # Screen-off mode: the phone screen stays dark even while you use it from the Mac; when the
  # window closes the device is left locked instead of lighting up (scrcpy would turn it back on)
  [ "$off" = 1 ] && wopts="$wopts --turn-screen-off --power-off-on-close"
  nohup bash -c "$(declare -f watch_window); WIN=$(printf %q "$WIN") RES_DIR=$(printf %q "$RES_DIR") watch_window $(printf %q "$serial") $(printf %q "$hw") $off" >/dev/null 2>&1 &
  # Launch through LaunchServices; SDL_MAC_BACKGROUND_APP keeps SDL from giving it a Dock icon
  open -n "$app" \
    --env "SDL_MAC_BACKGROUND_APP=1" \
    --env "SCRCPY_SERVER_PATH=$SCRCPY_SERVER_PATH" --env "ADB=$ADB" \
    --env "SCRCPY_ICON_PATH=$SCRCPY_ICON" --env "ADB_MDNS_OPENSCREEN=0" \
    --stdout "$LOG" --stderr "$LOG" \
    --args -s "$serial" --window-title="$label" "${SCRCPY_OPTS[@]}" $wopts
}

# Restart a running mirror (e.g. to switch phone screen off/on)
remirror() {
  local serial="$1" extra="$2" line s l n h
  line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v s="$serial" '$1==s' | head -1)
  [ -z "$line" ] && return
  IFS=$'\t' read -r s l n h <<< "$line"
  if is_running "$s"; then
    pkill -f -- "scrcpy.* -s $s( |$)"
    for _ in 1 2 3 4 5 6 7 8 9 10; do is_running "$s" || break; sleep 0.3; done
  fi
  mirror "$s" "$l" "$n" "$h" "$extra"
  # A screen-off session locks the device when it closes; wake it when switching to screen-on
  [ "$extra" = screenon ] && { sleep 2.5; key "$s" KEYCODE_WAKEUP; }
}

# Move a USB device to wireless (keeps working after unplugging)
usb_to_wifi() {
  local serial="$1" ip
  ip=$(adb -s "$serial" shell ip -f inet addr show wlan0 </dev/null | awk '/inet /{sub(/\/.*/,"",$2); print $2}' | tr -d '\r')
  [ -z "$ip" ] && { alert "$M_NO_WIFI"; return 1; }
  adb -s "$serial" tcpip 5555 >/dev/null; sleep 2
  if tlimit 6 adb connect "$ip:5555" | grep -q connected; then
    remember "$ip:5555"; notify "$(fmt "$M_WIFI_READY" "$ip")"
  else alert "$(fmt "$M_WIFI_FAIL" "$ip")"; fi
}

# Android 11+ wireless debugging pairing (needed once per device)
pair_new() {
  local addr code
  osascript -e "display dialog $(q "$M_PAIR_INTRO") with title $(q "$TITLE") buttons {$(q "$B_CANCEL"), $(q "$B_CONTINUE")} default button 2 cancel button 1" >/dev/null 2>&1 || return
  addr=$(dnssd_find _adb-tls-pairing._tcp | head -1)
  if [ -n "$addr" ]; then
    code=$(ask "$(fmt "$M_PAIR_FOUND" "$addr")") || return
  else
    addr=$(ask "$M_PAIR_ADDR") || return
    code=$(ask "$M_PAIR_CODE") || return
  fi
  if tlimit 10 adb pair "$addr" "$code" 2>&1 | grep -qi success; then
    notify "$M_PAIR_OK"; sleep 2; connect_wireless
  else alert "$M_PAIR_FAIL"; fi
}

# ───────────────────────── Device commands ─────────────────────────

# Where screenshots/recordings go: the macOS screenshot folder, else the Desktop
shot_dir() {
  local d; d=$(defaults read com.apple.screencapture location 2>/dev/null)
  d="${d/#\~/$HOME}"; [ -d "$d" ] || d="$HOME/Desktop"; echo "$d"
}
stamp() { date '+%Y-%m-%d %H.%M.%S'; }

screenshot() {
  local serial="$1" name="$2" f
  f="$(shot_dir)/$name $(stamp).png"
  if adb -s "$serial" exec-out screencap -p </dev/null > "$f" && [ -s "$f" ]; then
    osascript -e "set the clipboard to (read (POSIX file $(q "$f")) as «class PNGf»)" >/dev/null 2>&1
    notify "$(fmt "$M_SHOT_OK" "$(basename "$f")")" "$name"
  else rm -f "$f"; alert "$M_SHOT_FAIL"; fi
}

REC_REMOTE=/sdcard/mirrorbay-recording.mp4
recording() { [ -n "$(adb -s "$1" shell pidof screenrecord </dev/null 2>/dev/null | tr -d '\r')" ]; }
toggle_record() {
  local serial="$1" name="$2" f
  if recording "$serial"; then
    adb -s "$serial" shell pkill -INT screenrecord </dev/null >/dev/null 2>&1
    for _ in 1 2 3 4 5 6; do recording "$serial" || break; sleep 0.5; done
    sleep 1
    f="$(shot_dir)/$name $M_REC_WORD $(stamp).mp4"
    if adb -s "$serial" pull "$REC_REMOTE" "$f" </dev/null >/dev/null 2>&1; then
      adb -s "$serial" shell rm -f "$REC_REMOTE" </dev/null >/dev/null 2>&1
      notify "$(fmt "$M_REC_SAVED" "$(basename "$f")")" "$name"; open -R "$f"
    else alert "$M_REC_FAIL"; fi
  else
    nohup adb -s "$serial" shell screenrecord --bit-rate 8000000 "$REC_REMOTE" </dev/null >/dev/null 2>&1 &
    notify "$M_REC_START" "$name"
  fi
}

install_apk() {
  local serial="$1" name="$2" f out
  f=$(osascript -e "POSIX path of (choose file with prompt $(q "$M_APK_PROMPT") of type {\"apk\", \"com.android.package-archive\"})" 2>/dev/null) || return
  [ -z "$f" ] && return
  notify "$(fmt "$M_APK_INSTALLING" "$(basename "$f")")" "$name"
  out=$(adb -s "$serial" install -r -d "$f" </dev/null 2>&1)
  if printf '%s' "$out" | grep -q Success; then notify "$(fmt "$M_APK_OK" "$(basename "$f")")" "$name"
  else alert "$M_APK_FAIL
$(printf '%s' "$out" | tail -3)"; fi
}

shortcuts_help() {
  osascript -e "display dialog $(q "$M_SHORTCUTS") with title $(q "$TITLE — $M_SHORTCUTS_TITLE") buttons {$(q "$B_OK")} default button 1" >/dev/null 2>&1
}

power_off() {
  adb -s "$1" shell svc power shutdown </dev/null >/dev/null 2>&1 \
    || adb -s "$1" shell reboot -p </dev/null >/dev/null 2>&1
}

# Command menu for one device; reopens until Cancel
command_menu() {
  local serial="$1" name="$2" hw c rec items pref scr line s l n h
  hw=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v s="$serial" '$1==s {print $4}' | head -1); hw="${hw:-$serial}"
  while :; do
    rec="$C_REC_START"; recording "$serial" && rec="$C_REC_STOP"
    pref="$C_PREF_OFF"; screen_on_pref "$hw" && pref="$C_PREF_ON"
    scr="$C_SCREEN_OFF"; running_screenoff "$serial" && scr="$C_SCREEN_ON"
    items=("$scr" "$pref" "$C_UNLOCK" "$C_LOCK" "$C_SHOT" "$rec" "$C_HOME" "$C_BACK" "$C_RECENTS"
           "$C_NOTIF" "$C_QS" "$C_VOLUP" "$C_VOLDN" "$C_MUTE" "$C_ROT_L" "$C_ROT_R" "$C_ROT_AUTO" "$C_APK" "$C_REBOOT" "$C_POWEROFF")
    if is_running "$serial"; then items+=("$C_STOP"); else items+=("$C_MIRROR"); fi
    items+=("$C_KEYS")
    c=$(choose "$(fmt "$M_PICK_CMD" "$name")" "" "${items[@]}")
    [ -z "$c" ] && return
    case "$c" in
      "$C_SCREEN_OFF") remirror "$serial" screenoff; return ;;
      "$C_SCREEN_ON")  remirror "$serial" screenon; return ;;
      "$C_PREF_OFF")   echo "$hw" >> "$SCREENON"; notify "$(fmt "$M_PREF_ON" "$name")" "$name" ;;
      "$C_PREF_ON")    grep -vxF "$hw" "$SCREENON" > "$SCREENON.tmp"; mv "$SCREENON.tmp" "$SCREENON"
                       notify "$(fmt "$M_PREF_OFF" "$name")" "$name" ;;
      "$C_UNLOCK")     key "$serial" KEYCODE_WAKEUP; sleep 0.4
                       adb -s "$serial" shell wm dismiss-keyguard </dev/null >/dev/null 2>&1 ;;  # PIN-protected: shows the PIN pad
      "$C_LOCK")       key "$serial" KEYCODE_SLEEP ;;
      "$C_SHOT")       screenshot "$serial" "$name" ;;
      "$C_REC_START"|"$C_REC_STOP") toggle_record "$serial" "$name" ;;
      "$C_HOME")       key "$serial" KEYCODE_HOME ;;
      "$C_BACK")       key "$serial" KEYCODE_BACK ;;
      "$C_RECENTS")    key "$serial" KEYCODE_APP_SWITCH ;;
      "$C_NOTIF")      adb -s "$serial" shell cmd statusbar expand-notifications </dev/null >/dev/null 2>&1 ;;
      "$C_QS")         adb -s "$serial" shell cmd statusbar expand-settings </dev/null >/dev/null 2>&1 ;;
      "$C_VOLUP")      key "$serial" KEYCODE_VOLUME_UP ;;
      "$C_VOLDN")      key "$serial" KEYCODE_VOLUME_DOWN ;;
      "$C_MUTE")       key "$serial" KEYCODE_VOLUME_MUTE ;;
      "$C_ROT_L")      rotate "$serial" left ;;
      "$C_ROT_R")      rotate "$serial" right ;;
      "$C_ROT_AUTO")   adb -s "$serial" shell wm user-rotation free </dev/null >/dev/null 2>&1 ;;
      "$C_APK")        install_apk "$serial" "$name" ;;
      "$C_REBOOT")     confirm "$(fmt "$M_REBOOT_Q" "$name")" "$B_REBOOT" && { adb -s "$serial" reboot </dev/null >/dev/null 2>&1 & return; } ;;
      "$C_POWEROFF")   confirm "$(fmt "$M_OFF_Q" "$name")" "$B_POWEROFF" && { power_off "$serial"; return; } ;;
      "$C_STOP")       pkill -f -- "scrcpy.* -s $serial( |$)"; return ;;
      "$C_MIRROR")     line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v s="$serial" '$1==s')
                       IFS=$'\t' read -r s l n h <<< "$line"; mirror "$s" "$l" "$n" "$h"; return ;;
      "$C_KEYS")       shortcuts_help ;;
    esac
  done
}

# Pick a device for commands (no question if there is only one; mirrored ones first)
pick_for_commands() {
  local want="$1" lines line s l n h c labels=()
  [ -z "$DEVICES" ] && { alert "$M_NO_DEVICE"; return; }
  if [ -n "$want" ]; then
    line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v s="$want" '$1==s || $4==s' | head -1)
  elif [ "$(printf '%s\n' "$DEVICES" | wc -l | tr -d ' ')" = 1 ]; then
    line="$DEVICES"
  else
    lines=$(printf '%s\n' "$DEVICES" | while IFS=$'\t' read -r s l n h; do
      if is_running "$s"; then echo "0	$s	$l	$n	$h"; else echo "1	$s	$l	$n	$h"; fi; done | sort | cut -f2-)
    while IFS=$'\t' read -r s l n h; do labels+=("$l"); done <<< "$lines"
    c=$(choose "$M_PICK_DEVICE" "" "${labels[@]}")
    [ -z "$c" ] && return
    line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v l="$c" '$2==l' | head -1)
  fi
  [ -z "$line" ] && return
  IFS=$'\t' read -r s l n h <<< "$line"
  command_menu "$s" "$n"
}

# ───────────────────────── Main ─────────────────────────

# Files dropped on a mirror window (the side panel catches the drop and calls this):
# APKs are installed, everything else is copied to the phone's Download folder.
# Progress goes to a file the panel reads ("name|bytes done|bytes total|number|count"; total 0 =
# unknown, as for an install); the panel cancels by sending this script SIGTERM.
transfer_files() {
  local serial="$1" name="$2" prog="$3" f out n=0 count base size total pid dest; shift 3
  count=$#
  trap '[ -n "$pid" ] && kill "$pid" 2>/dev/null; [ -n "$dest" ] && adb -s "$serial" shell rm -f "\"$dest\"" </dev/null >/dev/null 2>&1; exit 143' TERM
  for f in "$@"; do
    [ -e "$f" ] || continue
    n=$((n + 1)); base=$(basename "$f"); out=$(mktemp)
    case "$(printf '%s' "$f" | tr '[:upper:]' '[:lower:]')" in
      *.apk)
        printf '%s|0|0|%s|%s\n' "$base" "$n" "$count" > "$prog"
        adb -s "$serial" install -r -d "$f" </dev/null >"$out" 2>&1 & pid=$!
        wait "$pid"; local rc=$?; pid=""
        if [ $rc = 0 ] && grep -q Success "$out"; then notify "$(fmt "$M_APK_OK" "$base")" "$name"
        else alert "$M_APK_FAIL $base
$(tail -3 "$out")"; fi ;;
      *)
        total=$(stat -f %z "$f" 2>/dev/null || echo 0); dest="/sdcard/Download/$base"
        printf '%s|0|%s|%s|%s\n' "$base" "$total" "$n" "$count" > "$prog"
        adb -s "$serial" push "$f" /sdcard/Download/ </dev/null >"$out" 2>&1 & pid=$!
        while kill -0 "$pid" 2>/dev/null; do
          size=$(adb -s "$serial" shell stat -c %s "\"$dest\"" </dev/null 2>/dev/null | tr -d '\r')
          case "$size" in ''|*[!0-9]*) size=0 ;; esac
          printf '%s|%s|%s|%s|%s\n' "$base" "$size" "$total" "$n" "$count" > "$prog"
          sleep 0.3
        done
        wait "$pid"; local rc2=$?; pid=""; dest=""
        if [ $rc2 = 0 ]; then notify "$(fmt "$M_PUSH_OK" "$base")" "$name"
        else alert "$M_PUSH_FAIL $base
$(tail -3 "$out")"; fi ;;
    esac
    rm -f "$out"
  done
}

# Side panel buttons: mirrorbay.sh --action <serial> <action>  (no network scan, fast)
if [ "$1" = "--action" ]; then
  serial="$2"
  case "$3" in
    lock)    key "$serial" KEYCODE_SLEEP; exit 0 ;;
    home)    key "$serial" KEYCODE_HOME; exit 0 ;;
    back)    key "$serial" KEYCODE_BACK; exit 0 ;;
    recents) key "$serial" KEYCODE_APP_SWITCH; exit 0 ;;
    volup)   key "$serial" KEYCODE_VOLUME_UP; exit 0 ;;
    voldown) key "$serial" KEYCODE_VOLUME_DOWN; exit 0 ;;
    park)    park "$serial"; exit 0 ;;
    rotate-left)  rotate "$serial" left; exit 0 ;;
    rotate-right) rotate "$serial" right; exit 0 ;;
    notifications) adb -s "$serial" shell cmd statusbar expand-notifications </dev/null >/dev/null 2>&1; exit 0 ;;
  esac
  DEVICES=$(device_line "$serial")
  IFS=$'\t' read -r s l n h <<< "$DEVICES"
  case "$3" in
    screenshot) screenshot "$serial" "$n" ;;
    record)     toggle_record "$serial" "$n" ;;
    screen-off) remirror "$serial" screenoff ;;
    screen-on)  remirror "$serial" screenon ;;
    menu)       command_menu "$serial" "$n" ;;
  esac
  exit 0
fi

if [ "$1" = "--drop" ]; then
  serial="$2"; prog="$3"; shift 3
  IFS=$'\t' read -r _ _ n _ <<< "$(device_line "$serial")"
  transfer_files "$serial" "$n" "$prog" "$@"; exit 0
fi

# Dock menu (MirrorBay app): quick modes without dialogs
case "$1" in
  --list)       # serial<TAB>label<TAB>name<TAB>hw<TAB>scrcpy pid (empty if not mirrored)<TAB>1 if minimized
    list_devices | while IFS=$'\t' read -r s l n h; do
      p=""; is_parked "$s" && p=1
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$s" "$l" "$n" "$h" "$(pgrep -f -- "scrcpy.* -s $s( |$)" | head -1)" "$p"
    done; exit 0 ;;
  --restore)    # mirror the minimized devices again
    DEVICES=$(list_devices)
    while IFS=$'\t' read -r s l n h; do
      [ -n "$s" ] && is_parked "$s" && mirror "$s" "$l" "$n" "$h"
    done <<< "$DEVICES"
    : > "$PARKED"; exit 0 ;;
  --scan)       rm -f "$CACHE"/*; connect_wireless; exit 0 ;;
  --mirror)     DEVICES=$(list_devices)
                line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v s="$2" '$1==s' | head -1)
                [ -n "$line" ] && { IFS=$'\t' read -r s l n h <<< "$line"; mirror "$s" "$l" "$n" "$h"; }
                exit 0 ;;
  --stop-all)   : > "$PARKED"; pkill -f -- "$APPS/.*/scrcpy -s "; exit 0 ;;
  --pair)       pair_new; exit 0 ;;
  --to-wifi)    usb_to_wifi "$2"; exit 0 ;;
esac

connect_wireless
DEVICES=$(list_devices)

if [ "$1" = "--commands" ]; then pick_for_commands "$2"; exit 0; fi

if [ "$1" = "--all" ] && [ -n "$DEVICES" ]; then
  while IFS=$'\t' read -r s l n h; do mirror "$s" "$l" "$n" "$h"; done <<< "$DEVICES"; exit 0
fi

# One device: mirror it right away; if it is already mirrored, show its command menu
if [ -n "$DEVICES" ] && [ "$(printf '%s\n' "$DEVICES" | wc -l | tr -d ' ')" = 1 ]; then
  IFS=$'\t' read -r s l n h <<< "$DEVICES"
  adb devices | awk '$2=="unauthorized"{f=1} END{exit !f}' && notify "$M_UNAUTH"
  if is_running "$s"; then command_menu "$s" "$n"; else mirror "$s" "$l" "$n" "$h"; fi
  exit 0
fi

items=()
[ -n "$DEVICES" ] && items+=("$L_ALL")
while IFS=$'\t' read -r s l n h; do
  [ -n "$s" ] || continue
  if is_running "$s"; then items+=("$l  $L_OPEN"); else items+=("$l"); fi
done <<< "$DEVICES"
[ -n "$DEVICES" ] && items+=("$L_CMD")
items+=("$L_PAIR")
printf '%s\n' "$DEVICES" | grep -q "— $K_USB" && items+=("$L_TOWIFI")

prompt="$L_PROMPT"
[ -z "$DEVICES" ] && prompt="$L_NONE"
if adb devices | awk '$2=="unauthorized"{f=1} END{exit !f}'; then
  if [ -z "$DEVICES" ]; then prompt="$M_UNAUTH"; else prompt="$M_UNAUTH

$prompt"; fi
fi

choice=$(choose "$prompt" "with multiple selections allowed" "${items[@]}")
[ -z "$choice" ] && exit 0

while read -r c; do
  c="${c%  $L_OPEN}"
  case "$c" in
    "$L_ALL")    while IFS=$'\t' read -r s l n h; do mirror "$s" "$l" "$n" "$h"; done <<< "$DEVICES" ;;
    "$L_CMD")    pick_for_commands ;;
    "$L_PAIR")   pair_new; exec "$SELF" ;;
    "$L_TOWIFI")
      usb=(); while IFS=$'\t' read -r s l n h; do [[ "$l" == *"— $K_USB" ]] && usb+=("$l"); done <<< "$DEVICES"
      pick=$(choose "$L_PICK_WIFI" "" "${usb[@]}")
      s=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v l="$pick" '$2==l {print $1}')
      [ -n "$s" ] && usb_to_wifi "$s" ;;
    *)           line=$(printf '%s\n' "$DEVICES" | awk -F'\t' -v l="$c" '$2==l' | head -1)
                 [ -n "$line" ] && { IFS=$'\t' read -r s l n h <<< "$line"; mirror "$s" "$l" "$n" "$h"; } ;;
  esac
done <<< "$choice"
