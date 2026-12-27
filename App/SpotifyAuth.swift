import Combine
import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

@MainActor
final class SpotifyAuth: NSObject, ObservableObject {
    static let shared = SpotifyAuth()

    enum State {
        case signedOut(String)
        case connecting
        case authorized
    }

    @Published private(set) var state: State = .signedOut("")
    private let redirectURI = "sing-login://callback"
    private let refreshKey = "spotify_refresh_token"
    private var authSession: ASWebAuthenticationSession?
    private var accessToken: String?
    private var expiry = Date.distantPast

    private override init() {
        super.init()
        if SpotifyConfiguration.isValid(SpotifyConfiguration.clientID),
           KeychainHelper.load(key: refreshKey) != nil {
            state = .authorized
        }
    }

    func login() {
        let clientID = SpotifyConfiguration.clientID
        guard SpotifyConfiguration.isValid(clientID) else { return }
        if let until = SpotifyClient.retryAfter {
            state = .signedOut(SpotifyError.limited(until).localizedDescription)
            return
        }
        state = .connecting
        let verifier = Self.randomString(length: 64)
        let nonce = Self.randomString(length: 32)
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "user-read-currently-playing"),
            URLQueryItem(name: "state", value: nonce),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: Self.codeChallenge(for: verifier))
        ]

        let session = ASWebAuthenticationSession(
            url: components.url!,
            callbackURLScheme: "sing-login"
        ) { [weak self] url, error in
            Task { @MainActor in
                guard let self else { return }
                self.authSession = nil
                guard error == nil, let url,
                      url.scheme == "sing-login", url.host == "callback",
                      let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                      items.filter({ $0.name == "state" }).map(\.value) == [nonce],
                      let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
                    self.state = .signedOut("Login canceled or invalid response.")
                    return
                }
                do {
                    _ = try await self.requestToken([
                        "grant_type": "authorization_code", "code": code,
                        "redirect_uri": self.redirectURI, "client_id": clientID,
                        "code_verifier": verifier
                    ])
                    self.state = .authorized
                } catch {
                    self.state = .signedOut((error as? SpotifyError)?.localizedDescription
                                            ?? "Couldn't connect to Spotify. Try again.")
                }
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = true
        authSession = session
        if !session.start() {
            authSession = nil
            state = .signedOut("Couldn't open Spotify.")
        }
    }

    func validAccessToken(forceRefresh: Bool) async throws -> String {
        if !forceRefresh, expiry > Date(), let accessToken { return accessToken }
        guard let refresh = KeychainHelper.load(key: refreshKey) else {
            state = .signedOut(SpotifyError.login.localizedDescription)
            throw SpotifyError.login
        }
        return try await requestToken([
            "grant_type": "refresh_token", "refresh_token": refresh,
            "client_id": SpotifyConfiguration.clientID
        ])
    }

    private func requestToken(_ body: [String: String]) async throws -> String {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formURLEncoded(body)
        let (data, status, _) = try await SpotifyClient.send(request)
        struct Failure: Decodable { let error: String }
        struct TokenResponse: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
        }
        let decoder = JSONDecoder()
        guard status == 200 else {
            if (try? decoder.decode(Failure.self, from: data))?.error == "invalid_grant" {
                KeychainHelper.delete(key: refreshKey)
                accessToken = nil
                state = .signedOut(SpotifyError.login.localizedDescription)
                throw SpotifyError.login
            }
            throw SpotifyError.http(status)
        }
        let response = try decoder.decode(TokenResponse.self, from: data)
        if let refresh = response.refresh_token, !refresh.isEmpty {
            try KeychainHelper.save(refresh, key: refreshKey)
        } else if body["grant_type"] == "authorization_code" {
            throw SpotifyError.login
        }
        accessToken = response.access_token
        expiry = Date().addingTimeInterval(TimeInterval(response.expires_in - 60))
        return response.access_token
    }

    private static func randomString(length: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<length).map { _ in chars.randomElement()! })
    }

    private static func codeChallenge(for verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64URLEncodedString()
    }

    // Percent-encodes each value before joining, so characters like the
    // "://" in redirectURI can't be misread as part of the field structure.
    private static func formURLEncoded(_ params: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let pairs = params.map { key, value -> String in
            let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(key)=\(encoded)"
        }
        return pairs.joined(separator: "&").data(using: .utf8)!
    }
}

extension SpotifyAuth: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
