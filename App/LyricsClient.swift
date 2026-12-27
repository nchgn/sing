import Foundation

enum LyricsClient {
    private struct Result: Decodable {
        let syncedLyrics: String?
        let duration: Double?
    }

    static func fetchLyrics(for track: SpotifyTrack) async throws -> [LyricLine] {
        let duration = track.clock.duration
        let query = [
            URLQueryItem(name: "track_name", value: track.name),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        let (data, status) = try await request("get", query + [
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int(duration.rounded())))
        ])
        let decoder = JSONDecoder()
        if status == 200 {
            let result = try decoder.decode(Result.self, from: data)
            let lines = Lyrics.parseLRC(result.syncedLyrics ?? "")
            if !lines.isEmpty { return lines }
        } else if status != 404 {
            throw URLError(.badServerResponse)
        }

        let (matches, code) = try await request("search", query)
        guard code == 200 else { throw URLError(.badServerResponse) }
        let results = try decoder.decode([Result].self, from: matches)
        var closest: [LyricLine] = []
        var distance = Double.infinity
        for result in results {
            guard let seconds = result.duration, let text = result.syncedLyrics else { continue }
            let delta = abs(seconds - duration)
            guard delta <= 3, delta < distance else { continue }
            let lines = Lyrics.parseLRC(text)
            if !lines.isEmpty {
                closest = lines
                distance = delta
            }
        }
        return closest
    }

    private static func request(_ path: String, _ query: [URLQueryItem]) async throws -> (Data, Int) {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")!
        components.queryItems = query
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("Sing/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http.statusCode)
    }
}
