<div align="center">

<img src="assets/banner.svg" alt="m711flash: revive your Redragon M711 on macOS and Linux" width="100%">

<br>

[![Latest release](https://img.shields.io/github/v/release/renanleonellocastro/m711-flasher?style=for-the-badge&logo=github&color=ff3b3b&label=release)](https://github.com/renanleonellocastro/m711-flasher/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/renanleonellocastro/m711-flasher/ci.yml?branch=main&style=for-the-badge&logo=githubactions&logoColor=white&label=CI)](https://github.com/renanleonellocastro/m711-flasher/actions/workflows/ci.yml)
[![Downloads](https://img.shields.io/github/downloads/renanleonellocastro/m711-flasher/total?style=for-the-badge&logo=github&color=ff7a18)](https://github.com/renanleonellocastro/m711-flasher/releases)
<br>
[![License: MIT](https://img.shields.io/badge/license-MIT-ffd166?style=for-the-badge)](LICENSE)
[![Platforms](https://img.shields.io/badge/platform-macOS%20%7C%20Linux-8a63d2?style=for-the-badge&logo=apple&logoColor=white)](#-install)
[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?style=for-the-badge&logo=swift&logoColor=white)](https://www.swift.org)
[![Unofficial](https://img.shields.io/badge/Redragon-unofficial-555555?style=for-the-badge)](#%EF%B8%8F-disclaimer)

**A small command line tool that brings a Redragon M711 gaming mouse back to life on macOS and Linux, without Windows or Wine.**

[Quick start](#-quick-start) •
[Is this for me?](#-is-this-for-me) •
[Install](#-install) •
[Usage](#%EF%B8%8F-usage) •
[Automatic start](#-automatic-start) •
[Troubleshooting](#-troubleshooting) •
[Build](#%EF%B8%8F-build-from-source) •
[How it works](#-how-it-works)

</div>

---

It speaks the same USB protocol as the official Windows firmware updater, so it
can restart the mouse firmware or write it again from scratch.

## ⚠️ Disclaimer

> [!WARNING]
> **Unofficial.** This project is not affiliated with, endorsed by or supported
> by Redragon or Holtek. Flashing firmware always carries some risk. Use it at
> your own risk.

## 🚀 Quick start

1. **Download the tool** for your system from the [latest release](https://github.com/renanleonellocastro/m711-flasher/releases/latest) ([install steps](#-install)).
2. **Start the mouse:**

   ```sh
   ./m711flash start --confirm
   ```

That is usually all it takes. Run `start` again after every unplug or reboot,
or let the tool do it for you with [automatic start](#-automatic-start).

## 🔍 Is this for me?

Use it if your M711 does not work as a mouse and your computer sees it as a
"bootloader" device instead (USB ID `04d9:8022`). This often happens after a
firmware update: the mouse works until you unplug it, then stays stuck in the
bootloader.

Check it now, with the mouse plugged in:

| System | Command | You should see |
|---|---|---|
| 🍎 macOS | `hidutil list \| grep 0x8022` | a line containing `0x4d9 0x8022` |
| 🐧 Linux | `lsusb \| grep 04d9:8022` | a line containing `04d9:8022` |

> [!NOTE]
> If nothing shows up, the mouse is not in bootloader mode and this tool cannot
> talk to it. Switching a working mouse into the bootloader is not supported.

## 💻 Supported systems

| System | Status |
|---|---|
| 🍎 macOS 12 or newer (Apple Silicon and Intel) | ✅ Tested on real hardware |
| 🐧 Linux x86_64 and aarch64 | 🧪 Builds and passes dry runs, **not yet tested on real hardware** |

> [!IMPORTANT]
> If you try it on Linux, please [open an issue](https://github.com/renanleonellocastro/m711-flasher/issues/new)
> and tell us whether it worked.

## 📦 Get the firmware file

`start` and `watch` need no file. `flash`, `verify` and `info` need
`FlashCode.bin` from the official Redragon M711 firmware update download (the
Windows updater package from Redragon's website). Unzip it and keep
`FlashCode.bin` somewhere handy. This project does not include or
redistribute the firmware.

## 📥 Install

Download the file for your system from the
[latest release](https://github.com/renanleonellocastro/m711-flasher/releases/latest).

| System | File |
|---|---|
| 🍎 macOS (Apple Silicon and Intel) | [`m711flash-macos-universal.zip`](https://github.com/renanleonellocastro/m711-flasher/releases/latest/download/m711flash-macos-universal.zip) |
| 🐧 Linux x86_64 | [`m711flash-linux-x86_64.tar.gz`](https://github.com/renanleonellocastro/m711-flasher/releases/latest/download/m711flash-linux-x86_64.tar.gz) |
| 🐧 Linux aarch64 | [`m711flash-linux-aarch64.tar.gz`](https://github.com/renanleonellocastro/m711-flasher/releases/latest/download/m711flash-linux-aarch64.tar.gz) |

<details>
<summary><b>🍎 macOS</b></summary>

<br>

```sh
unzip m711flash-macos-universal.zip
xattr -d com.apple.quarantine m711flash
chmod +x m711flash
./m711flash
```

The `xattr` line removes the "downloaded from the internet" mark, which would
otherwise make macOS refuse to run an unsigned tool.

</details>

<details>
<summary><b>🐧 Linux</b></summary>

<br>

```sh
tar xzf m711flash-linux-x86_64.tar.gz      # or m711flash-linux-aarch64.tar.gz
cd m711flash-linux-x86_64
chmod +x m711flash
sudo cp 99-m711-flasher.rules /etc/udev/rules.d/
sudo udevadm control --reload
```

Then unplug and replug the mouse. The udev rule lets your user open the mouse
without `sudo`. Without it, run every command below with `sudo`.

</details>

## 🕹️ Usage

Every command that talks to the mouse needs one of two modes:

* 🧪 `--dry-run` only prints what would be sent. Nothing touches the mouse.
* ✅ `--confirm` really talks to the mouse.

### Which command do I need?

```mermaid
flowchart TD
    A([🖱️ Mouse stuck as 04d9:8022]) --> B["m711flash start --confirm"]
    B --> C{Mouse works?}
    C -- Yes --> D([🎉 Done. Run start again after every unplug])
    C -- No --> E["m711flash flash FlashCode.bin --confirm"]
    E --> F([🎉 Firmware rewritten and started])

    classDef stuck fill:#3b0a14,stroke:#ff3b3b,color:#ffffff
    classDef cmd fill:#1a0f2e,stroke:#8a63d2,color:#ffffff
    classDef ask fill:#ff7a18,stroke:#ffd166,color:#000000
    classDef ok fill:#0f3d2e,stroke:#2ea043,color:#ffffff
    class A stuck
    class B,E cmd
    class C ask
    class D,F ok
```

### ▶️ Start the mouse (most common)

```sh
./m711flash start --confirm
```

This tells the bootloader to run the firmware already in the mouse. It does
not erase or write anything, and it takes a second. The mouse should then work
normally. No firmware file is needed; `start FlashCode.bin --confirm` still
works too.

> [!TIP]
> The mouse forgets this choice when it loses power, so **run `start` again
> after every unplug or reboot**, or set up [automatic start](#-automatic-start).

### 🔁 Write the firmware again

```sh
./m711flash flash FlashCode.bin --confirm
```

Erases the mouse firmware, writes it from the file, checks it and starts it.
Takes about 5 seconds. Use this only if `start` does not bring the mouse back.

> [!CAUTION]
> Do not unplug the mouse while `flash` runs.

What `flash` does, step by step:

```mermaid
flowchart LR
    A[🔌 Connect<br/>bootloader 04d9:8022] --> B[🧹 Erase<br/>248 pages]
    B --> C[✍️ Program<br/>31744 bytes]
    C --> D[🔎 Verify<br/>248 pages]
    D --> E[▶️ Start<br/>user program]

    classDef connect fill:#1f6feb,stroke:#58a6ff,color:#ffffff
    classDef erase fill:#da3633,stroke:#ff7b72,color:#ffffff
    classDef program fill:#bf4b00,stroke:#ffa657,color:#ffffff
    classDef verify fill:#8957e5,stroke:#d2a8ff,color:#ffffff
    classDef start fill:#238636,stroke:#3fb950,color:#ffffff
    class A connect
    class B erase
    class C program
    class D verify
    class E start
```

### 📋 All commands

| Command | What it does |
|---|---|
| `./m711flash probe` | Reads the bootloader status. Sends nothing to the mouse. |
| `./m711flash info FlashCode.bin` | Checks the firmware file and prints what is inside. |
| `./m711flash start --confirm` | Starts the firmware already in the mouse. No erase or write. |
| `./m711flash flash FlashCode.bin --confirm` | Erases, writes, verifies and starts the firmware. |
| `./m711flash verify FlashCode.bin --confirm` | Compares the mouse memory with the file. Writes nothing. |
| `./m711flash watch` | Keeps running and starts the mouse whenever it shows up in the bootloader. |
| `./m711flash autostart install` | Runs `watch` in the background now and at every login. |
| `./m711flash autostart uninstall` | Stops and removes that background service. |

Replace `--confirm` with `--dry-run` on `start`, `flash` or `verify` to see every report without touching the mouse.
`watch --dry-run` detects the bootloader but only prints what it would send.

## 🔄 Automatic start

Tired of running `start` after every unplug or reboot? Install a small
background service that watches for the bootloader and starts the mouse by
itself, within a few seconds. It never erases or writes the firmware.

> [!IMPORTANT]
> The service runs the `m711flash` file from where it is when you install it.
> Move it somewhere permanent first (for example `/usr/local/bin` or
> `~/bin`), not your Downloads folder.

| | 🍎 macOS | 🐧 Linux |
|---|---|---|
| **Install** | `m711flash autostart install` | `m711flash autostart install` |
| **Watch the log** | `tail -f ~/Library/Logs/m711flash.log` | `journalctl --user -u m711flash.service -f` |
| **Uninstall** | `m711flash autostart uninstall` | `m711flash autostart uninstall` |
| **Service file** | `~/Library/LaunchAgents/io.github.renanleonellocastro.m711flash.plist` | `~/.config/systemd/user/m711flash.service` |

On macOS this is a launchd agent; on Linux, a systemd user service. Both start
at login and restart the watcher if it ever stops.

> [!NOTE]
> On Linux the service runs as your user, so it needs the
> [udev rule](#-install) to open the mouse without `sudo`.

Want to try it first? `m711flash watch` runs the same watcher in the terminal
(press `Ctrl+C` to stop).

## 🩺 Troubleshooting

| Message or problem | What to do |
|---|---|
| `No HID device 04d9:8022 found` | The mouse is not in bootloader mode or not plugged in. Run the [device check](#-is-this-for-me). |
| `Could not open the HID device` on Linux | Install the udev rule and replug the mouse, or use `sudo`. |
| macOS says the tool "cannot be opened" | Run the `xattr -d com.apple.quarantine m711flash` line again. |
| `Firmware checksum mismatch` or `Not a vendor firmware file` | The file is damaged or is not the M711 `FlashCode.bin`. Download it again. |
| The mouse stops working after a replug | Expected. Run `start` again, or install [automatic start](#-automatic-start). |

> [!TIP]
> Not sure your file is right? `./m711flash info FlashCode.bin` checks it
> without touching the mouse.

## 🛠️ Build from source

Needs Swift 5.9 or newer (on macOS, the Xcode command line tools). No other
dependencies.

```sh
swift build -c release                          # macOS
swift build -c release --static-swift-stdlib    # Linux
swift test                                      # unit tests
```

The binary is `.build/release/m711flash`.

<details>
<summary><b>🐳 No Swift on Linux? Use the official container</b></summary>

<br>

```sh
docker run --rm -v "$PWD":/src -w /src swift:latest \
  swift build -c release --static-swift-stdlib
```

</details>

### 🧑‍💻 Open in VS Code

Open the folder in VS Code and accept the recommended extensions when asked
(the official **Swift** extension does the heavy lifting). Everything else is
already configured in `.vscode/`:

| You get | How |
|---|---|
| Go to definition, find references, autocomplete, inline errors | Swift extension, works as soon as the package resolves |
| Build and test | `Cmd/Ctrl+Shift+B` builds, the Testing panel runs the unit tests |
| One click dry runs | **Terminal > Run Task**: dry run flash, start or watch, inspect firmware, probe |
| Debugging with breakpoints | **Run and Debug** panel: dry runs, `info` and `probe` under the debugger |

Tasks and debug configurations ask for the firmware path; put `FlashCode.bin`
in the project folder to accept the default (it is git ignored).

## 🧠 How it works

[PROTOCOL.md](PROTOCOL.md) documents the bootloader protocol and the firmware
file format, with the evidence behind every detail and the hardware results.

<details>
<summary><b>📂 Source layout</b></summary>

<br>

| Path | Role |
|---|---|
| `Sources/m711flash/main.swift` | command line parsing and output |
| `Sources/HoltekISP/Flasher.swift` | the update steps, in the order the Windows tool runs them |
| `Sources/HoltekISP/ApplicationStarter.swift` | the start sequence (connect, boot selection, run) |
| `Sources/HoltekISP/FlashLayout.swift` | page size and code start, with the M711 defaults |
| `Sources/HoltekISP/ISPClient.swift` | bootloader operations (erase, program, verify, boot selection) |
| `Sources/HoltekISP/ISPCommand.swift` | byte layout of every command |
| `Sources/HoltekISP/BootloaderStatus.swift` | the status report and protocol errors |
| `Sources/HoltekISP/FirmwareImage.swift` | decoding and checking the firmware file |
| `Sources/HoltekISP/RecordStream.swift` | the record format inside the decoded file |
| `Sources/HoltekISP/HIDTransport*.swift` | the USB HID interface and the per system choice |
| `Sources/HoltekISP/IOKitHIDTransport.swift` | macOS device access |
| `Sources/HoltekISP/HIDRawTransport.swift` | Linux device access (hidraw) |
| `Sources/HoltekISP/SimulatedBootloader.swift` | fake device used by `--dry-run` and the tests |
| `Sources/AutoStart/BootloaderWatcher.swift` | the `watch` loop |
| `Sources/AutoStart/LaunchAgentService.swift` | macOS automatic start (launchd agent) |
| `Sources/AutoStart/SystemdUserService.swift` | Linux automatic start (systemd user service) |
| `linux/99-m711-flasher.rules` | udev rule for Linux |

</details>

## 🤝 Contributing

Issues and pull requests are welcome.

* 🐧 **Linux users:** the Linux build has not been tested on real hardware yet.
  Please [open an issue](https://github.com/renanleonellocastro/m711-flasher/issues/new)
  with your distribution, architecture and the output of the command you ran,
  whether it worked or not.
* 🐛 Found a bug? Include the full output, ideally from a `--dry-run` first.
* ✅ Run `swift test` before sending a pull request.

## 📄 License

MIT, see [LICENSE](LICENSE).

<div align="center">

<sub>Made for everyone whose M711 got stuck in the bootloader. Not affiliated with Redragon or Holtek.</sub>

</div>
