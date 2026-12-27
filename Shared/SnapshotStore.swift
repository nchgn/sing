import Foundation
import Security

enum SnapshotStore {
    private static var query: [String: Any]? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "SharedKeychainGroup") as? String,
              !group.isEmpty, !group.contains("$(") else { return nil }
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Sing.LyricsSnapshot",
            kSecAttrAccount as String: "currentLyricsSnapshot",
            kSecAttrAccessGroup as String: group
        ]
    }

    static func save(_ snapshot: LyricsSnapshot) -> Bool {
        guard let query, let data = try? JSONEncoder().encode(snapshot) else { return false }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, value in value } as CFDictionary, nil)
        }
        return status == errSecSuccess
    }

    static func load() -> LyricsSnapshot? {
        guard var query else { return nil }
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(LyricsSnapshot.self, from: data)
    }

    static func clear() {
        guard let query else { return }
        SecItemDelete(query as CFDictionary)
    }
}
