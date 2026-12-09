import Testing
@testable import PeepShowCore

@Test func logPrefixesMapToSensors() {
    #expect(Sensor(logPrefix: "cam") == .camera)
    #expect(Sensor(logPrefix: "mic") == .mic)
    #expect(Sensor(logPrefix: "scr") == .screen)
    #expect(Sensor(logPrefix: "xyz") == nil)
}

@Test func vncHasNoLogPrefix() {
    #expect(Sensor.vnc.logPrefix == nil)
    #expect(Sensor.camera.logPrefix == "cam")
}
