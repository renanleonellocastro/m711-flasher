# Holtek ISP bootloader protocol (Redragon M711)

Reverse engineered from the vendor Windows updater: `ZXW_FW_Update_Tool.exe`
(GUI and file decoder), `ISPDLL.dll` (bootloader protocol) and `HIDDLL.dll`
(HID transport). Addresses are virtual addresses as shown by
`llvm-objdump -d` (exe image base 0x400000, ISPDLL 0x10000000, HIDDLL 0x62000000).

Confidence levels: **high** means read directly from the disassembly and
consistent with the device; **medium** means read from the disassembly but not
yet confirmed on hardware; **low** means an interpretation.

## 1. Device

| Item | Value | Evidence | Confidence |
|---|---|---|---|
| Bootloader USB ID | 04d9:8022 | ISPDLL defaults at 0x1016c9d8 (PID) and 0x1016c9dc (VID), used by ConnectToBootloader 0x1000be06 | high |
| Application USB ID | 04d9:fc30 | firmware file trailer | high |
| HID report descriptor | usage page 0xFF00, usage 0x20; input 64, output 64, feature 8 bytes; no report IDs | macOS ioreg `ReportDescriptor` = `0600ff0920a10175089540150026ff00090181020902910295080903b102c0` | high |
| Chip | Holtek HT68FB560 (ID 0x0217, 16K words program memory) | header record tag 0x11 = 0x0217, matches `HT68FB560` line in EFORMAT.INI; tag 0x12 = 0x4000 | medium |

## 2. Transport (HIDDLL.dll)

* `HT_SetUSBCmd` (0x620022c0): buffer of FeatureReportByteLength (9 on
  Windows: ID + 8), byte 0 = report ID 0, command copied after it,
  `HidD_SetFeature`. On macOS: `IOHIDDeviceSetReport(feature, id 0, 8 bytes)`. **high**
* `HT_GetUSBAck` (0x62002360): `HidD_GetFeature`, returns the 8 bytes after
  the ID. On macOS: `IOHIDDeviceGetReport(feature, id 0)`. **high**
* `HT_WriteUSB` (0x62001440): `WriteFile` in chunks of
  OutputReportByteLength minus 1 = 64 bytes, report ID 0, length rounded up to
  whole reports (0x620014a8). On macOS: `IOHIDDeviceSetReport(output, id 0, 64 bytes)`. **high**
* On Linux m711flash uses hidraw: `HIDIOCSFEATURE(9)` and `HIDIOCGFEATURE(9)`
  with a leading report ID byte 0, and `write()` of 65 bytes for output
  reports. The kernel strips the report ID 0 before the USB transfer, so the
  bytes on the wire match macOS. **medium** (not yet run on hardware)

## 3. Status report (feature GET, 8 bytes)

`[b0] [flags] 'i' 'a' 'p' '-' [ackLo] [ackHi]`

| Byte | Meaning | Evidence | Confidence |
|---|---|---|---|
| 0 | 0x50 on this device; matches bcdDevice 0x0500, so likely the bootloader version | probe | low |
| 1 | flags. Bit 7: busy after a boot selection write (polled at 0x1000c2a9) and mismatch after a verify transfer (0x1000c67e, 0x1000c8b7). Low nibble: boot selection (section 5) | 0x1000c2c9, 0x1000cf60 | high (bit use), low (bit meaning) |
| 2 to 5 | ASCII `iap-`, checked on connect | 0x1000c912 compares with 0x2d706169 | high |
| 6 to 7 | little endian word address acknowledged after the last program or verify transfer | 0x1000ce10 builds `b7 << 8 | b6` and compares with the expected end address | high |

Reading status sends nothing to the device; GetBootloaderVer (0x1000bd60)
is only this read.

## 4. Commands (feature SET, 8 bytes, byte 0 = code, unused bytes 0)

| Code | Bytes | Purpose | Evidence | Confidence |
|---|---|---|---|---|
| 0x01 | `01 addrLo addrHi 00 00 mode` | erase the page at word address; mode 0 normal, mode 1 used only by the unused "erase all" path | 0x1000c710 | high |
| 0x02 | `02 addrLo addrHi lenLo lenHi 00` then `len` bytes as output reports | compare data with flash; ack = addr + len/2; flags bit 7 set on mismatch | 0x1000c7e0, 0x1000c560 | high (bytes), medium (compare meaning) |
| 0x03 | `03 addrLo addrHi lenLo lenHi area` then data | program; area 0 main flash, 1 option area (only used by LockAll and similar exports) | 0x1000c387, 0x1000d084 | high |
| 0x04 | `04 01` / `04 00` | open / close a write session around erase and program | 0x1000c73f, 0x1000c7a8, 0x1000c308, 0x1000c51f | high |
| 0x05 | `05 n` | page size: n = 1 for 64 words, 0 for 32 words | 0x1000c9a0, called from 0x1000a38a and 0x1000c96a | high |
| 0x06 | `06 flags 'i' 'a' 'p' '-' 'h' 'w'` | write the boot selection flags byte | 0x1000cec0, 0x1000cf60 | high (bytes), low (persistence) |
| 0x07 | `07` | handshake sent once on connect, right after the signature check | 0x1000c941 | high (bytes), low (meaning) |
| 0x08 | `08` | leave the bootloader and run the user program | SwitchToUserProgram 0x1000bee0 | high |

Addresses are in 16 bit words, lengths in bytes. No command has its own
checksum; integrity comes from the acknowledge address and the verify pass.

## 5. Boot selection flags (status byte 1, low nibble)

ExecuteProgramFrom(n) (0x1000bf30) maps to these nibbles via 0x1000cf60, which
keeps the high nibble and replaces the low one:

| n | nibble | Evidence |
|---|---|---|
| 0 | 0 | 0x1000bf43 |
| 1 | 1, or 5 when code start != 0x400 | 0x1000bf53 |
| 2 | 2, or 6 when code start != 0x400 | 0x1000bf7a |
| 3 | 8 | 0x1000bfa4 |

Before programming, 0x1000c254 to 0x1000c2ea clears bits 0 and 1 (writes
`flags & 0xFC`, polls until bit 7 clears and bits 0 and 1 read back as 0).
After a successful verify the exe calls ExecuteProgramFrom(2). With code
start 0 this writes nibble 6. Bit 1 therefore behaves like an "application
valid / run application" flag and bit 2 like a layout flag. **medium**

## 6. Firmware file (FlashCode.bin)

Decoder in the exe, 0x4022f0 and 0x401db0. **high** (checksum reproduced).

* Search backwards for `\r\n\r\n\r\n\r\n` (0x4023f0). The body before it is
  encoded: decoded byte `i` = `0xFF - file[2i + 1]` (0x401db0); even bytes are filler.
* Text trailer after it, CRLF separated: `04D9`, `FC30`, `0112`,
  `ET2710_P3325 v1.12 CS: 5516H`, nine hex bytes `f1 01 66 88 99 33 25 00 02`,
  `ffa0`, `0001`, `97e0`, `9d74`.
* Checksum: sum of little endian 32 bit words of the decoded image equals
  `0x97e09d74` (compare at 0x4030f4). Reproduced exactly.
* The nine bytes form the "Into Bootloader" feature report the exe sends to the
  running mouse (04d9:fc30): `02 f1 01 66 88 99 33 25 00` plus zeros, 16 bytes
  via HidDevice.dll SetFeature (0x401b76 to 0x401be1). Not implemented in
  m711flash. **medium**
* The decoded image (32952 bytes) is a record stream `type, length (LE16), payload`
  parsed by LoadProgdataEx (0x10009c70):
  * `0xC0` header: magic 0x00ee, version 1, then entries of (tag, width, mask,
    value). Tag 0x11 chip ID 0x0217, tag 0x12 program size 0x4000 words.
  * `0x88` information records, dispatched on payload byte 1 by the jump table
    at 0x1000a474: tag 2 stores a value at 0x10172e50; tag 0x12 (handler
    0x1000a0c7) sets the **code start** from payload byte 2 (0x65 or 0x66 give
    0x200 words, 0x71 or 0x72 give 0x400; stored at 0x10172e0c); tag 0x14
    (0x1000a024) sets an explicit code start (not supported by m711flash).
    This file has tag 0x12 with option 0x66, so **code start is 0x200 words**.
    Confidence high: confirmed on hardware (see section 7).
  * `0x65` data: 4 byte address then data; ISPDLL copies `length - 5` bytes
    (0x1000a1c7). Address 0 = program memory (32768 bytes). Address 0x80000 =
    option area (64 bytes), loaded but never written by the update flow.
* After loading, ISPDLL moves the bytes from the code start onward to the front
  of its buffer (0x1000a2aa). The host only ever erases, programs and verifies
  this **application area**; every address it sends is relative to the code
  start, and every acknowledge the bootloader returns is absolute (relative
  address + 0x200).
* The program memory image contains the bootloader itself: a USB device
  descriptor with 04d9:8022 at byte 0x112 and the `iap-hw` key plus the
  bootloader report descriptor at byte 0x15e.

## 7. Update sequence (what the Windows tool does)

Exe update thread 0x401c30, started by the 1 s timer handler 0x403190 once
ConnectToBootloader stops returning -1. Exports are resolved at 0x401c4e to
0x401d10. Page size is 64 words because program memory exceeds 8K words
(0x401e19 in the exe, 0x1000a35b in ISPDLL). The exe asks for 256 pages but
ISPDLL clamps every range to the application area: (0x4000 - 0x200) / 64 =
248 pages (EraseByPage 0x1000b664, VerifyByPage 0x1000b909).

1. ConnectToBootloader: status GET, check `iap-`, send `07`.
2. LoadProgdata (device connected): send `05 01`.
3. GetChksum (local only) and GetBootloaderVer (status GET).
4. EraseByPage(0, 256, 0), clamped to 248 pages: for each page p: `04 01`,
   `01 lo hi 00 00 00` with relative word address p*64, `04 00`. No wait or acknowledge between pages.
5. Program(0) (0x1000b1d0) → 0x1000c1f0(addr 0, 0x8000 - 2 * 0x200 = 31744 bytes
   of the application area):
   1. clear boot bits 0 and 1 with `06` (section 5);
   2. `04 01`;
   3. twice: `03 00 00 00 7c 00` then 31744 bytes (248 chunks of 128 bytes,
      496 output reports). The transfer really is repeated (loop at 0x1000c4c6);
   4. wait for ack 0x200 + 0x3e00 = 0x4000 (code start added at 0x1000c4f0;
      failure aborts);
   5. `04 00`;
   6. 0x1000c560: 248 times `02 00 00 40 00 00` plus the first 64 bytes, ack
      0x0220 (code start added at 0x1000c655), fail on bit 7. The address never advances (values reloaded at
      0x1000c6bd), so it checks the same first 64 bytes 248 times.
6. VerifyByPage(0, 256, 0), clamped to 248 pages: for each page
   `02 lo hi 80 00 00` plus 128 bytes, ack = 0x200 + address + 0x40
   (0x1000c871), up to 3 tries. The exe only treats -1 as failure, so a
   mismatch (return 1) would not stop it; m711flash stops on a mismatch.
7. ExecuteProgramFrom(2): `06 (flags & 0xF0) | 6 'iap-hw'`.
8. SwitchToUserProgram: `08`.
9. DisConnectBootloader: close handles.

There is no separate checksum write, option byte write, or lock step in this
flow.

## 8. Read only probe result

`m711flash probe` (one feature GET, nothing sent) on the mouse as found:

```
50 64 69 61 70 2d 1f 00
```

Signature `iap-` present, flags 0x64 (boot selection nibble 4, busy bit
clear), ack address 0x001f.

## 9. Why the firmware seems lost on unplug

The flow above ends by writing boot selection nibble 6 and then jumping to the
application with `08`. The probe after a power cycle shows nibble **4**: bit 2
kept, bit 1 cleared. Bit 1 is exactly the bit the tool clears before
programming and sets at the end. So the likely story is:

* The application is probably still in flash. The bootloader decides at power
  on from bit 1, finds it clear, and stays in ISP mode.
* Either the `06` write is not persistent (RAM only), or the bootloader or the
  application clears bit 1 on every boot and the application is expected to set
  it again (the M711 firmware may not). `08` only works for the current session.

This was the working theory before any write to the device. Section 10
confirms it: the firmware survives power loss and only the boot selection is
lost. The tests used, in order:

1. `m711flash verify FlashCode.bin --confirm`: sends only the connect
   handshake (`07`, `05 01`) and compare transfers (`02`), no erase or program.
   If it passes, the firmware survived the unplug.
2. `m711flash start FlashCode.bin --confirm`: writes the boot flags and jumps to
   the application without reflashing. If the mouse appears as 04d9:fc30, a full
   flash is not needed after each unplug, only this.
3. After a flash or start, unplug, replug and run `m711flash probe` again to see
   which bits survived.

## 10. Hardware results (2026-12-17, macOS)

* `start` on a mouse stuck in the bootloader: the mouse came back as 04d9:fc30.
  The firmware survives power loss; only the boot selection does not.
* First `flash` attempt without the code start offset: erased 256 pages and
  programmed 32768 bytes at relative address 0; the bootloader acknowledged
  0x4200 instead of the expected 0x4000 and the tool aborted. The bootloader
  survived (it protects its own area).
* Second `flash` with the code start handled (248 pages, 31744 bytes, offset
  acknowledges): erase, program, post program check, verify of all 248 pages
  and start all succeeded in about 5 seconds; the mouse came back as 04d9:fc30.

The start sequence (`07`, `05 01`, `06`, `08`) reads no firmware data: it only
needs the page size (64 words, for `05 01`) and the code start (0x200 words,
which selects boot nibble 6). So `m711flash start --confirm` uses those M711
values when no file is given, and `m711flash watch` sends the same sequence
whenever 04d9:8022 appears.

## 11. Open risks

* Command 0x07 meaning is unknown; it is replayed exactly.
* Erase has no acknowledge; the tool relies on the synchronous USB control
  transfer, as the Windows tool does.
* An interrupted flash leaves the application area erased or partly written.
  The bootloader protected its own area in the first failed attempt above, so
  the mouse should still enter the bootloader and accept a new `flash`.
* The Linux transport (hidraw) has not been run against hardware yet.
* Only the M711 firmware has been tested. Firmware files with an explicit code
  start record (information tag 0x14) are rejected.
