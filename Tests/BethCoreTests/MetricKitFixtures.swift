import Foundation

enum MetricKitFixtures {
    static func frame(_ name: String, offset: Int, samples: Int, children: [String] = []) -> String {
        let sub = children.isEmpty ? "" : ",\"subFrames\":[" + children.joined(separator: ",") + "]"
        return """
            {"binaryName":"\(name)","binaryUUID":"4A2C0A5E-1111-2222-3333-444455556666","offsetIntoBinaryTextSegment":\(offset),"address":4000,"sampleCount":\(samples)\(sub)}
            """
    }

    static func tree(roots: [String], attributed: Bool = true) -> String {
        """
        {"callStackPerThread":true,"callStacks":[{"threadAttributed":\(attributed),"callStackRootFrames":[\(roots.joined(separator: ","))]}]}
        """
    }

    static var chain: String {
        tree(roots: [
            frame("dyld", offset: 5, samples: 1),
            frame(
                "Beth", offset: 100, samples: 10, children: [frame("Foundation", offset: 200, samples: 3), frame("SQLite", offset: 300, samples: 7)]),
        ])
    }

    static func payload(_ sections: String, begin: String = "2026-12-20 10:00:00 +0000", end: String = "2026-12-21 10:00:00 +0000") -> Data {
        Data("{\"timeStampBegin\":\"\(begin)\",\"timeStampEnd\":\"\(end)\",\(sections)}".utf8)
    }

    static func metadata(_ fields: [String: String]) -> String {
        "{" + fields.sorted { $0.key < $1.key }.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") + "}"
    }

    static var hang: Data {
        let meta = metadata([
            "appVersion": "\"0.1.0\"", "osVersion": "\"macOS 26.0 (25A1)\"", "hangDuration": "\"3.5 sec\"", "deviceType": "\"Mac16,1\"",
            "bundleIdentifier": "\"io.example.secret\"",
        ])
        return payload("\"hangDiagnostics\":[{\"callStackTree\":\(chain),\"diagnosticMetaData\":\(meta),\"version\":\"1.0.0\"}]")
    }

    static var crash: Data {
        let meta = metadata([
            "appVersion": "\"0.1.0\"", "exceptionType": "1", "signal": "11", "terminationReason": "\"Namespace SIGNAL, Code 11\"",
            "exceptionCode": "1",
        ])
        return payload("\"crashDiagnostics\":[{\"callStackTree\":\(chain),\"diagnosticMetaData\":\(meta)}]")
    }

    static var everyKind: Data {
        let cpu = metadata(["totalCPUTime": "\"12 sec\"", "totalSampledTime": "\"15 sec\""])
        let disk = metadata(["writesCaused": "\"1.5 GB\""])
        let launch = metadata(["launchDuration": "\"4500 ms\""])
        return payload(
            """
            "cpuExceptionDiagnostics":[{"callStackTree":\(chain),"diagnosticMetaData":\(cpu)}],
            "diskWriteExceptionDiagnostics":[{"callStackTree":\(chain),"diagnosticMetaData":\(disk)}],
            "appLaunchDiagnostics":[{"callStackTree":\(chain),"diagnosticMetaData":\(launch)}],
            "hangDiagnostics":[{"callStackTree":\(chain),"diagnosticMetaData":{"hangDuration":"2 sec"}}],
            "crashDiagnostics":[{"callStackTree":\(chain),"diagnosticMetaData":{"signal":"6"}}]
            """)
    }
}
