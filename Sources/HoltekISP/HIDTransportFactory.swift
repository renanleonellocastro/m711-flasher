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
}
