import Testing
@testable import PeepShowCore

private let cc = "2026-12-09 13:58:30.324 Df ControlCenter[1066:2114433] [com.apple.controlcenter:sensor-indicators] "

@Test func parsesActiveAttributions() {
    let line = cc + #"Active activity attributions changed to ["cam:com.apple.PhotoBooth", "scr:System"]"#
    #expect(AttributionParser.parse(line) == [
        Attribution(sensor: .camera, app: "com.apple.PhotoBooth"),
        Attribution(sensor: .screen, app: "System"),
    ])
}

@Test func emptyListMeansAllOff() {
    #expect(AttributionParser.parse(cc + "Active activity attributions changed to []") == [])
}

@Test func recentAttributionsAreIgnored() {
    #expect(AttributionParser.parse(cc + #"Recent activity attributions changed to ["scr:local.shepherd"]"#) == nil)
}

@Test func unknownPrefixesAreSkipped() {
    let line = cc + #"Active activity attributions changed to ["zzz:foo", "mic:us.zoom.xos"]"#
    #expect(AttributionParser.parse(line) == [Attribution(sensor: .mic, app: "us.zoom.xos")])
}

@Test func lastPicksTheNewestActiveLine() {
    let text = [
        cc + #"Active activity attributions changed to ["cam:com.apple.PhotoBooth"]"#,
        cc + "Active activity attributions changed to []",
        cc + #"Active activity attributions changed to ["mic:com.apple.QuickTimePlayerX"]"#,
        cc + #"Recent activity attributions changed to ["scr:System"]"#,
    ].joined(separator: "\n")
    #expect(AttributionParser.last(in: text) == [Attribution(sensor: .mic, app: "com.apple.QuickTimePlayerX")])
    #expect(AttributionParser.last(in: "Filtering the log data\nTimestamp") == nil)
}

private let filter = "14:08:53.667 Df replayd[1181:2117089] [com.apple.SkyLight:default] -[SLContentFilter initWithDisplay:shareAll:includedWindows:includedApplications:includedPIDS:excludedWindows:excludedApplications:excludedPIDS:]: self = 0x7c7cd01500, displayID = 0x00000003, shareAll = "

@Test func parsesWholeDisplayShare() {
    #expect(ShareFilterParser.parse(filter + "YES") == ShareFilter(displayID: 3, shareAll: true))
}

@Test func parsesWindowShare() {
    #expect(ShareFilterParser.parse(filter + "NO") == ShareFilter(displayID: 3, shareAll: false))
}

@Test func unrelatedLineIsNotAShareFilter() {
    #expect(ShareFilterParser.parse("14:08:53.667 Df replayd[1181:2117089] [INFO] -[RPClient startCapture:]") == nil)
}

private let audio = "14:08:53.614 Df replayd[1181:2113ec8]  [INFO] -[SCCaptureSession updateAudioSessionConfigFromConfiguration:]:580 streamID=<private> didUpdate=1 audioEnabled="

@Test func parsesShareAudio() {
    #expect(ShareAudioParser.parse(audio + "0") == false)
    #expect(ShareAudioParser.parse(audio + "1") == true)
    #expect(ShareAudioParser.parse("14:08:53.614 Df replayd[1181:2113ec8] [INFO] something else") == nil)
}
