import Foundation

struct SpotifyTrack: Equatable {
    let id: String
    let name: String
    let artist: String
    let album: String
    let artworkURL: URL?
    let clock: PlaybackClock
}

enum SpotifyError: LocalizedError {
    case limited(Date)
    case http(Int)
    case login
    case keychain

    var errorDescription: String? {
        switch self {
        case .limited(let until):
            return "Spotify rate limit reached. Wait until \(until.formatted(Date.FormatStyle(date: .abbreviated, time: .standard).locale(Locale(identifier: "en_US"))))."
        case .http(let code): return "Spotify isn't responding correctly (HTTP \(code))."
        case .login: return "Log in with Spotify again."
        case .keychain: return "Couldn't save your session to Keychain."
        }
    }
}

@MainActor
enum SpotifyClient {
    // Persist the deadline across stops and launches, including long QUOTA_EXCEEDED waits.
    static var retryAfter: Date? {
        guard let date = UserDefaults.standard.object(forKey: "spotify_retry_after") as? Date,
              date > Date() else { return nil }
        return date
    }

    static func send(_ request: URLRequest) async throws -> (Data, Int, Date) {
        if let until = retryAfter { throw SpotifyError.limited(until) }
        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let midpoint = start.addingTimeInterval(Date().timeIntervalSince(start) / 2)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 429 {
            let seconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
            let until = Date().addingTimeInterval(max(1, seconds))
            UserDefaults.standard.set(until, forKey: "spotify_retry_after")
            throw SpotifyError.limited(until)
        }
        return (data, http.statusCode, midpoint)
    }

    static func fetchCurrentlyPlaying(retrying: Bool = false) async throws -> SpotifyTrack? {
        let token = try await SpotifyAuth.shared.validAccessToken(forceRefresh: retrying)
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, status, midpoint) = try await send(request)
        if status == 204 { return nil }
        if status == 401, !retrying {
            try Task.checkCancellation()
            return try await fetchCurrentlyPlaying(retrying: true)
        }
        guard status == 200 else { throw SpotifyError.http(status) }

        struct Item: Decodable {
            struct Album: Decodable {
                struct Image: Decodable {
                    let url: String
                    let width: Int?
                    let height: Int?
                }
                let name: String
                let images: [Image]?
            }
            struct Artist: Decodable { let name: String }
            let id: String?
            let type: String?
            let name: String
            let duration_ms: Int
            let album: Album?
            let artists: [Artist]?
        }
        struct PlaybackState: Decodable {
            let item: Item?
            let progress_ms: Int?
            let is_playing: Bool
        }

        let state = try JSONDecoder().decode(PlaybackState.self, from: data)
        guard let item = state.item, item.type != "episode", let id = item.id,
              let album = item.album, let artist = item.artists?.first else { return nil }

        return SpotifyTrack(
            id: id, name: item.name, artist: artist.name, album: album.name,
            artworkURL: album.images?.first.flatMap { URL(string: $0.url) },
            clock: PlaybackClock(progress: Double(state.progress_ms ?? 0) / 1000,
                                 sampledAt: midpoint, isPlaying: state.is_playing,
                                 duration: Double(item.duration_ms) / 1000)
        )
    }
}
