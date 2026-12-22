import Foundation

@testable import BethCore

enum CrashReportFixtures {
    static let homeDirectory = "/Users/example"
    static let reporterKey = "0A1B2C3D-1111-2222-3333-444455556666"
    static let sleepWakeId = "9F8E7D6C-AAAA-BBBB-CCCC-DDDDEEEEFFFF"

    struct Report {
        var incidentId = "11111111-2222-3333-4444-555555555555"
        var timestamp = "2026-12-20 14:03:22.00 +0100"
        var faultingSymbol = "SlackStore.refresh()"
        var indicator = "Abort trap: 6"
        var frameCount = 2
        var deepSymbol: String?
    }

    static func data(_ report: Report = Report()) -> Data {
        let header = """
            {"app_name":"Beth","app_version":"1.2.3","timestamp":"\(report.timestamp)","incident_id":"\(report.incidentId)","bug_type":"309"}
            """
        let extra = (1..<max(report.frameCount, 1)).map { #"{"imageIndex":0,"imageOffset":\#($0),"symbol":"Caller.step\#($0)()"}"# }
        let deep = report.deepSymbol.map { #"{"imageIndex":0,"symbol":"\#($0)"}"# }
        let frames = ([#"{"imageIndex":1,"imageOffset":8,"symbol":"\#(report.faultingSymbol)"}"#] + extra + [deep].compactMap { $0 })
            .joined(separator: ",")
        let body = """
            {
              "crashReporterKey": "\(reporterKey)",
              "sleepWakeUUID": "\(sleepWakeId)",
              "modelCode": "Mac16,1",
              "procPath": "/Users/example/Applications/Beth.app/Contents/MacOS/Beth",
              "exception": {"type": "EXC_CRASH", "signal": "SIGABRT"},
              "termination": {"namespace": "SIGNAL", "code": 6, "indicator": "\(report.indicator)"},
              "faultingThread": 1,
              "threads": [{"frames": [{"imageIndex": 0, "symbol": "idle"}]}, {"triggered": true, "frames": [\(frames)]}],
              "usedImages": [{"name": "Beth", "uuid": "\(reporterKey)"}, {"name": "libswiftCore.dylib"}]
            }
            """
        return Data((header + "\n" + body).utf8)
    }
}
