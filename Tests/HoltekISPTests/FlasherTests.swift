import Testing
@testable import HoltekISP

struct FirmwareImageTests {
    @Test func decodesTheApplicationAreaAfterTheCodeStart() throws {
        let firmware = SyntheticFirmware()
        let image = try FirmwareImage(fileData: firmware.fileData())

        #expect(image.chipID == SyntheticFirmware.chipID)
        #expect(image.codeStartWords == 0x200)
        #expect(image.pageWords == 32)
        #expect(image.pageCount == 2)
        #expect(image.applicationArea == Array(firmware.rom[0x400...]))
    }

    @Test func rejectsAFileWhoseChecksumDoesNotMatch() {
        let data = SyntheticFirmware().fileData(checksumOffset: 1)
        #expect(throws: FirmwareImageError.self) { try FirmwareImage(fileData: data) }
    }
}

struct FlasherTests {
    @Test func flashErasesEveryApplicationPageAndStartsTheMouseProgram() throws {
        let image = try FirmwareImage(fileData: SyntheticFirmware().fileData())
        var log: [String] = []
        let device = SimulatedBootloader(codeStartWords: image.codeStartWords) { log.append($0) }
        let client = ISPClient(transport: device, codeStartWords: image.codeStartWords)

        try Flasher(client: client, image: image) { _ in }.flash()

        let commands = log.filter { $0.hasPrefix("SET_FEATURE") }
        #expect(commands.filter { $0.hasSuffix("erasePage") } == [
            "SET_FEATURE 01 00 00 00 00 00 00 00  erasePage",
            "SET_FEATURE 01 20 00 00 00 00 00 00  erasePage",
        ])
        #expect(commands.contains("SET_FEATURE 06 66 69 61 70 2d 68 77  bootSelection"))
        #expect(commands.last == "SET_FEATURE 08 00 00 00 00 00 00 00  runApplication")
    }
}
