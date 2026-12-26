import Foundation

struct SpeedResult: Codable {
    var date: Date
    var speed: Throughput
    var latency: Double // milidetik
}

/// Mengukur ke speed.cloudflare.com. Dibatasi ukuran dan waktu karena juga berjalan
/// di widget, yang waktu dan memorinya terbatas. Maksimum ~33 MB per tes.
final class SpeedTest: NSObject, URLSessionDataDelegate {
    private static let base = "https://speed.cloudflare.com"
    private static let downloadBytes = 25_000_000
    private static let uploadBytes = 8_000_000
    private static let limit: TimeInterval = 4

    private struct Progress {
        var firstBytes: Int64 = 0
        var firstAt: Date?
        var bytes: Int64 = 0
        var lastAt = Date()
        var continuation: CheckedContinuation<Double, Error>?
    }

    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
    private var progress = Progress() // hanya disentuh di `queue`

    static func run() async throws -> SpeedResult {
        let test = SpeedTest()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: test, delegateQueue: test.queue)
        defer { session.invalidateAndCancel() }

        let latency = try await ping(session)
        let down = try await test.measure {
            session.dataTask(with: URL(string: "\(base)/__down?bytes=\(downloadBytes)")!)
        }
        let up = try await test.measure {
            var request = URLRequest(url: URL(string: "\(base)/__up")!)
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            return session.uploadTask(with: request, from: Data(count: uploadBytes))
        }
        return SpeedResult(date: Date(), speed: Throughput(down: down, up: up), latency: latency)
    }

    private static func ping(_ session: URLSession) async throws -> Double {
        let url = URL(string: "\(base)/__down?bytes=0")!
        _ = try await session.data(from: url) // membuka koneksi, tidak dihitung
        var best = Double.infinity
        for _ in 0..<3 {
            let start = Date()
            _ = try await session.data(from: url)
            best = min(best, Date().timeIntervalSince(start) * 1000)
        }
        return best
    }

    private func measure(_ makeTask: () -> URLSessionTask) async throws -> Double {
        let task = makeTask()
        return try await withCheckedThrowingContinuation { continuation in
            queue.addOperation {
                self.progress = Progress(continuation: continuation)
                task.resume()
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.limit) { task.cancel() }
        }
    }

    private func advance(to total: Int64) {
        progress.lastAt = Date()
        progress.bytes = total
        if progress.firstAt == nil {
            progress.firstAt = progress.lastAt
            progress.firstBytes = total
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        completionHandler((200..<300).contains(status) ? .allow : .cancel)
        if !(200..<300).contains(status) { finish(.failure(URLError(.badServerResponse))) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !(dataTask is URLSessionUploadTask) else { return }
        advance(to: progress.bytes + Int64(data.count))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        advance(to: totalBytesSent)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Batas waktu tercapai bukan kegagalan: pakai data yang sudah terkumpul.
        if let error, (error as? URLError)?.code != .cancelled { return finish(.failure(error)) }
        // Upload baru benar-benar selesai ketika server menjawab.
        if error == nil, task is URLSessionUploadTask { progress.lastAt = Date() }
        guard let start = progress.firstAt else { return finish(.failure(URLError(.timedOut))) }
        let seconds = progress.lastAt.timeIntervalSince(start)
        let bytes = progress.bytes - progress.firstBytes
        guard seconds > 0, bytes > 0 else { return finish(.failure(URLError(.timedOut))) }
        finish(.success(Double(bytes) * 8 / seconds))
    }

    private func finish(_ result: Result<Double, Error>) {
        progress.continuation?.resume(with: result)
        progress.continuation = nil
    }
}
