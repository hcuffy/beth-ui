import Foundation

final class ProcessOutputReader: Sendable {
    private static let chunkSize = 65_536

    private let source: any DispatchSourceRead

    init(pipe: Pipe, onData: @escaping @Sendable (Data) -> Void, onEnd: @escaping @Sendable () -> Void) {
        let handle = pipe.fileHandleForReading
        let descriptor = handle.fileDescriptor
        _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
        let queue = DispatchQueue(label: "io.github.hcuffy.beth.process-output", target: .global(qos: .userInitiated))
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        source.setEventHandler {
            var buffer = [UInt8](repeating: 0, count: Self.chunkSize)
            let count = read(descriptor, &buffer, Self.chunkSize)
            if count > 0 {
                onData(Data(buffer[0..<count]))
                return
            }
            if count < 0, errno == EAGAIN || errno == EINTR { return }
            source.cancel()
            onEnd()
        }
        source.setCancelHandler {
            try? handle.close()
        }
        self.source = source
        source.resume()
    }

    func stop() {
        source.cancel()
    }
}
