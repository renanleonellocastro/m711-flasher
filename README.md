# m711flash

A small command line tool that brings a **Redragon M711** gaming mouse back to
life on **macOS** and **Linux**, without Windows or Wine.

It speaks the same USB protocol as the official Windows firmware updater, so it
can restart the mouse firmware or write it again from scratch.

> **Unofficial.** This project is not affiliated with, endorsed by or supported
> by Redragon or Holtek. Flashing firmware always carries some risk. Use it at
> your own risk.

## Is this for me?

Use it if your M711 does not work as a mouse and your computer sees it as a
"bootloader" device instead (USB ID `04d9:8022`). This often happens after a
firmware update: the mouse works until you unplug it, then stays stuck in the
bootloader.

Check it now, with the mouse plugged in:

| System | Command | You should see |
|---|---|---|
| macOS | `hidutil list \| grep 0x8022` | a line containing `0x4d9 0x8022` |
| Linux | `lsusb \| grep 04d9:8022` | a line containing `04d9:8022` |

If nothing shows up, the mouse is not in bootloader mode and this tool cannot
talk to it. (Switching a working mouse into the bootloader is not supported.)

## Supported systems

| System | Status |
|---|---|
| macOS 12 or newer (Apple Silicon and Intel) | Tested on real hardware |
| Linux x86_64 and aarch64 | Builds and passes dry runs, **not yet tested on real hardware** |

If you try it on Linux, please open an issue and tell us whether it worked.

## 1. Get the firmware file

The tool needs `FlashCode.bin` from the official Redragon M711 firmware update
download (the Windows updater package from Redragon's website). Unzip it and
keep `FlashCode.bin` somewhere handy. This project does not include or
redistribute the firmware.

## 2. Install

Download the file for your system from the
[Releases page](https://github.com/renanleonellocastro/m711-flasher/releases).

### macOS

```
unzip m711flash-macos-universal.zip
xattr -d com.apple.quarantine m711flash
chmod +x m711flash
./m711flash
```

The `xattr` line removes the "downloaded from the internet" mark, which would
otherwise make macOS refuse to run an unsigned tool.

### Linux

```
tar xzf m711flash-linux-x86_64.tar.gz      # or m711flash-linux-aarch64.tar.gz
cd m711flash-linux-x86_64
chmod +x m711flash
sudo cp 99-m711-flasher.rules /etc/udev/rules.d/
sudo udevadm control --reload
```

Then unplug and replug the mouse. The udev rule lets your user open the mouse
without `sudo`. Without it, run every command below with `sudo`.

## 3. Use

Every command that talks to the mouse needs one of two modes:

* `--dry-run` only prints what would be sent. Nothing touches the mouse.
* `--confirm` really talks to the mouse.

### Start the mouse (most common)

```
./m711flash start FlashCode.bin --confirm
```

This tells the bootloader to run the firmware already in the mouse. It does
not erase or write anything, and it takes a second. The mouse should then work
normally.

The mouse forgets this choice when it loses power, so **run `start` again
after every unplug or reboot**.

### Write the firmware again

```
./m711flash flash FlashCode.bin --confirm
```

Erases the mouse firmware, writes it from the file, checks it and starts it.
Takes about 5 seconds. Use this only if `start` does not bring the mouse back.
Do not unplug the mouse while it runs.

### Other commands

| Command | What it does |
|---|---|
| `./m711flash probe` | Reads the bootloader status. Sends nothing to the mouse. |
| `./m711flash info FlashCode.bin` | Checks the firmware file and prints what is inside. |
| `./m711flash verify FlashCode.bin --confirm` | Compares the mouse memory with the file. Writes nothing. |

## Troubleshooting

| Message or problem | What to do |
|---|---|
| `No HID device 04d9:8022 found` | The mouse is not in bootloader mode or not plugged in. Run the device check above. |
| `Could not open the HID device` on Linux | Install the udev rule and replug the mouse, or use `sudo`. |
| macOS says the tool "cannot be opened" | Run the `xattr -d com.apple.quarantine m711flash` line again. |
| `Firmware checksum mismatch` or `Not a vendor firmware file` | The file is damaged or is not the M711 `FlashCode.bin`. Download it again. |
| The mouse stops working after a replug | Expected. Run `start` again. |

## Build from source

Needs Swift 5.9 or newer (on macOS, the Xcode command line tools). No other
dependencies.

```
swift build -c release                          # macOS
swift build -c release --static-swift-stdlib    # Linux
swift test                                      # unit tests
```

The binary is `.build/release/m711flash`. Without Swift on Linux, use the
official container:

```
docker run --rm -v "$PWD":/src -w /src swift:latest \
  swift build -c release --static-swift-stdlib
```

## How it works

[PROTOCOL.md](PROTOCOL.md) documents the bootloader protocol and the firmware
file format, with the evidence behind every detail and the hardware results.

| Path | Role |
|---|---|
| `Sources/m711flash/main.swift` | command line parsing and output |
| `Sources/HoltekISP/Flasher.swift` | the update steps, in the order the Windows tool runs them |
| `Sources/HoltekISP/ISPClient.swift` | bootloader operations (erase, program, verify, boot selection) |
| `Sources/HoltekISP/ISPCommand.swift` | byte layout of every command |
| `Sources/HoltekISP/BootloaderStatus.swift` | the status report and protocol errors |
| `Sources/HoltekISP/FirmwareImage.swift` | decoding and checking the firmware file |
| `Sources/HoltekISP/RecordStream.swift` | the record format inside the decoded file |
| `Sources/HoltekISP/HIDTransport*.swift` | the USB HID interface and the per system choice |
| `Sources/HoltekISP/IOKitHIDTransport.swift` | macOS device access |
| `Sources/HoltekISP/HIDRawTransport.swift` | Linux device access (hidraw) |
| `Sources/HoltekISP/SimulatedBootloader.swift` | fake device used by `--dry-run` and the tests |
| `linux/99-m711-flasher.rules` | udev rule for Linux |

## License

MIT, see [LICENSE](LICENSE).
