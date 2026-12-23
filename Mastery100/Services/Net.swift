import Foundation
import os

/// Everything the app loads by itself goes through this session: no cookies, own disk cache.
enum Net {
    /// Hosts the app contacts without a tap: the data, and Activision's own pictures at Steam. PRIVACY.md names the same
    /// ones; a data file can never make the app talk to anyone else.
    static let hosts: Set<String> = ["raw.githubusercontent.com", "clan.steamstatic.com"]

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 8_000_000, diskCapacity: 200_000_000, directory: folder("http"))
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    static func folder(_ name: String) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name, isDirectory: true)
    }

    /// Pictures: https and a known host only.
    static func loadable(_ string: String?) -> URL? {
        guard let url = webURL(string), let host = url.host(), hosts.contains(host.lowercased()) else { return nil }
        return url
    }

    /// A picture never changes under the same address, so a saved copy is always good enough.
    static func data(from url: URL, limit: Int, policy: URLRequest.CachePolicy = .returnCacheDataElseLoad) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: policy)
        let (body, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            // A saved error page would be served forever.
            session.configuration.urlCache?.removeCachedResponse(for: request)
            throw URLError(.badServerResponse)
        }
        guard body.count <= limit else { throw URLError(.dataLengthExceedsMaximum) }
        return body
    }
}

/// Links people tap come from the downloaded data files: only https addresses may be used,
/// never other schemes (tel:, sms:, app deep links) a tampered file could slip in.
func webURL(_ string: String?) -> URL? {
    guard let string, let url = URL(string: string), url.scheme?.lowercased() == "https", url.host() != nil else { return nil }
    return url
}

enum Log {
    static let subsystem = "com.mastery100.app"
    static let data = Logger(subsystem: subsystem, category: "data")
    static let progress = Logger(subsystem: subsystem, category: "progress")
}

extension Error {
    /// The work was stopped on purpose; nothing to report.
    var isCancellation: Bool { self is CancellationError || (self as? URLError)?.code == .cancelled }

    /// What happened and what it means, in the player's words.
    var plainMessage: String {
        if self is GameData.LoadError { return "The download did not look right, so nothing was changed." }
        switch (self as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return "You are offline. Everything still works, only pictures you have not seen yet are missing."
        case .timedOut, .cannotConnectToHost, .cannotFindHost:
            return "The server did not answer. Try again in a minute."
        case .dataLengthExceedsMaximum, .cannotParseResponse, .badServerResponse, .cannotDecodeContentData:
            return "The download did not look right, so nothing was changed."
        default:
            return "Something unexpected happened. Your progress is safe."
        }
    }
}
