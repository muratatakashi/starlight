import Foundation
import Security

/// Keychain の API（`SecItem`）の呼び出し口。パッケージのテストは Keychain の権限がない
/// プロセスで動くため、テストではメモリ上の偽物に差し替える
protocol KeychainClient {
    /// `SecItemCopyMatching`。見つかったデータを返す
    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?)
    /// `SecItemUpdate`
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus
    /// `SecItemAdd`
    func add(_ attributes: [String: Any]) -> OSStatus
    /// `SecItemDelete`
    func delete(_ query: [String: Any]) -> OSStatus
}

/// 本物の Keychain を呼ぶ
struct SystemKeychainClient: KeychainClient {
    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        SecItemDelete(query as CFDictionary)
    }
}
