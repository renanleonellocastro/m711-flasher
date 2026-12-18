/// Opens the real HID device with the transport native to the running platform.
public enum HIDTransportFactory {
    public static func open(_ deviceID: USBDeviceID) throws -> HIDTransport {
        #if os(macOS)
        return try IOKitHIDTransport(deviceID: deviceID)
        #elseif os(Linux)
        return try HIDRawTransport(deviceID: deviceID)
        #else
        #error("Unsupported platform: only macOS and Linux have a HID transport")
        #endif
    }

    /// Whether the device is attached. Only enumerates: nothing is opened or sent.
    public static func isPresent(_ deviceID: USBDeviceID) -> Bool {
        #if os(macOS)
        return IOKitHIDTransport.isPresent(deviceID)
        #elseif os(Linux)
        return HIDRawTransport.isPresent(deviceID)
        #else
        #error("Unsupported platform: only macOS and Linux have a HID transport")
        #endif
    }
}
