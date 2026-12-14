<img src="docs/icon.png" width="128" alt="MirrorBay icon">

# MirrorBay

**Mirror and control your Android devices on a Mac — each one in its own named window, with a button bar on the side.**

[Türkçe](README.tr.md)

MirrorBay is a small macOS front end for [scrcpy](https://github.com/Genymobile/scrcpy). It finds your phones and tablets over USB or Wi-Fi, opens each one in its own window and adds the things you reach for every day: a side panel of buttons, screenshots, screen recording and a phone screen that stays dark while you work from the Mac.

## Features

- **One click, every device.** Finds devices on USB and on the network (Android 11+ wireless debugging, via Bonjour) and remembers wireless addresses. A phone that is on both USB and Wi-Fi is listed once.
- **Named in the Dock.** Every device shows up in the Dock and the menu bar with its own name ("Galaxy A31", "Pixel 9"), not as a row of identical "scrcpy" icons.
- **Side button panel.** A slim bar sticks to the side of each mirror window and follows it around:
  phone screen on/off · lock · screenshot · screen recording · home · back · recent apps · notifications · volume · more commands.
  Hover a button to see what it does.
- **Phone screen stays off.** By default the device's own screen is turned off while mirroring, and it stays off even while you tap and type from the Mac. Closing the window leaves the device locked instead of lighting it up. You can turn it back on from the panel, or keep it on for a given device.
- **Remembers windows.** Each device's window opens where you left it, at the same size.
- **Screenshots and recordings.** Saved to your screenshot folder (or the Desktop); screenshots are also copied to the clipboard.
- **Command menu.** Wake and dismiss the lock screen, quick settings, mute, install an APK, restart, power off (with confirmation), keyboard shortcuts.
- **Wireless helpers.** Pair a new device with a pairing code, or switch a USB device to Wi-Fi.
- **English and Turkish.** Follows your macOS language.

## Requirements

- macOS 13 or later
- [scrcpy](https://github.com/Genymobile/scrcpy) and adb: `brew install scrcpy`
- Xcode Command Line Tools to build: `xcode-select --install`
- On the device: Developer options → USB debugging (and Wireless debugging for Wi-Fi)

## Install

```bash
git clone https://github.com/tekangun/mirrorbay.git
cd mirrorbay
./install.sh
```

This builds and installs two apps into `~/Applications` (pass another folder as the first argument to change it):

- **MirrorBay** — mirrors your devices. With one device it opens it straight away; if it is already open, it shows the command menu. With several, it asks which ones.
- **MirrorBay Commands** — opens the command menu directly. Handy to keep in the Dock.

The apps are signed ad hoc. If macOS blocks the first launch, right-click the app → **Open**.

## Usage

| | |
|---|---|
| Mirror | Open **MirrorBay**. Pick devices, or "Mirror all". |
| Panel | Buttons next to each window. The first one switches the phone screen on/off (the mirror restarts for a second). |
| Keyboard | With the mirror window in front: ⌘O screen off, ⌘⇧O screen on, ⌘H home, ⌘B back, ⌘S recents, ⌘↑/⌘↓ volume, ⌘R rotate. Full list in the command menu. |
| Wireless | "Pair a new device wirelessly…" once per device, then it connects on its own. |

### Command line

```bash
R=~/Applications/MirrorBay.app/Contents/Resources/mirrorbay.sh
$R                         # pick and mirror
$R --all                   # mirror every device
$R --commands [serial]     # command menu
$R --action <serial> screenshot   # lock, home, back, recents, volup, voldown,
                                  # notifications, record, screen-on, screen-off, menu
```

### Settings

Everything lives in `~/.config/mirrorbay/`:

| File | |
|---|---|
| `names` | `SERIAL=Name` lines to rename a device |
| `screen-on` | serials whose phone screen stays on while mirroring (toggle from the command menu) |
| `wireless-addresses` | known `ip:port` addresses |
| `windows/` | last window frame per device |
| `apps/` | the small per-device app bundles that give each device its Dock name |
| `last.log` | log of the last runs |

`MIRRORBAY_LANG=en` or `tr` forces the language.

## How it works

- `src/mirrorbay.sh` does the work: finds devices with adb and Bonjour, starts scrcpy, runs commands through adb, and shows dialogs with AppleScript.
- For the Dock name, scrcpy runs from a tiny per-device `.app` bundle (a hard link to the scrcpy binary plus an `Info.plist` with the device's name), launched through LaunchServices.
- `src/Panel.swift` is the side panel: a non-activating window that follows the mirror window via `CGWindowListCopyWindowInfo` and quits when scrcpy exits.
- `src/window-frame.js` reads the window frame so it can be restored next time.
- Phone-screen-off mode is scrcpy's `--turn-screen-off --power-off-on-close`.

## Credits

Built on [scrcpy](https://github.com/Genymobile/scrcpy) by Genymobile (Apache 2.0), which does the actual mirroring. MirrorBay doesn't ship scrcpy; it uses the one you install.

## License

[MIT](LICENSE)
