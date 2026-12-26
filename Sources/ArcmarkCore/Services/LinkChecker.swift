import Foundation

enum LinkStatus: Equatable, Sendable {
    case working
    /// The site says the page does not exist.
    case missing(Int)
    /// The name of the site cannot be found, which is also the case for company sites outside their network.
    case unknownHost
    /// Anything else, such as a login page, a timeout or a blocked request.
    case unclear
}

/// Asks sites whether pages still exist. Sends no cookies and reads no page content.
struct LinkChecker: Sendable {
    static let parallelRequests = 8

    /// Gives the HTTP status for a request, or throws the connection error.
    let send: @Sendable (URLRequest) async throws -> Int

    static func live() -> LinkChecker {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.httpCookieStorage = nil
        configuration.httpMaximumConnectionsPerHost = 2
        let session = URLSession(configuration: configuration)
        return LinkChecker { request in
            let (bytes, response) = try await session.bytes(for: request)
            bytes.task.cancel()
            return (response as? HTTPURLResponse)?.statusCode ?? 0
        }
    }

    func status(of address: String) async -> LinkStatus {
        guard var parts = URLComponents(string: address), let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return .unclear }
        // The app may not load plain http, and most sites answer to both.
        parts.scheme = "https"
        parts.fragment = nil
        guard let url = parts.url else { return .unclear }
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            var code = try await send(request)
            if code >= 400 {
                // Some sites answer HEAD wrongly, so only a normal request counts.
                request.httpMethod = "GET"
                code = try await send(request)
            }
            switch code {
            case 200..<400: return .working
            // A site that only has http may answer https with some other server.
            case 404, 410: return scheme == "https" ? .missing(code) : .unclear
            default: return .unclear
            }
        } catch let error as URLError where error.code == .cannotFindHost || error.code == .dnsLookupFailed {
            return .unknownHost
        } catch {
            return .unclear
        }
    }

    /// Checks every address once, several at a time. Stops early when the task is cancelled.
    func check(_ addresses: [String], onResult: @escaping @MainActor (String, LinkStatus) -> Void) async {
        var waiting = Array(Set(addresses)).shuffled().makeIterator()
        await withTaskGroup(of: (String, LinkStatus).self) { group in
            func startNext() {
                guard !Task.isCancelled, let address = waiting.next() else { return }
                group.addTask { (address, await status(of: address)) }
            }
            for _ in 0..<Self.parallelRequests { startNext() }
            while let (address, status) = await group.next() {
                if Task.isCancelled { break }
                await onResult(address, status)
                startNext()
            }
            group.cancelAll()
        }
    }
}
