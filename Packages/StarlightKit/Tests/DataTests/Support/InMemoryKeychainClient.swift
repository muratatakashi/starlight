import Foundation
import Security

@testable import Data

/// メモリ上の Keychain。service と account の組で項目を分ける。`failingStatus` を入れると、どの呼び出しもその値を返す
final class InMemoryKeychainClient: KeychainClient {
    /// 項目ごとの属性（`kSecValueData` と `kSecAttrAccessible` を含む）
    private(set) var items: [String: [String: Any]] = [:]
    var failingStatus: OSStatus?

    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        if let failingStatus = self.failingStatus {
            return (failingStatus, nil)
        }
        guard let item = self.items[self._key(query)] else {
            return (errSecItemNotFound, nil)
        }
        return (errSecSuccess, item[kSecValueData as String] as? Data)
    }

    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus {
        if let failingStatus = self.failingStatus {
            return failingStatus
        }
        let key = self._key(query)
        guard var item = self.items[key] else {
            return errSecItemNotFound
        }
        item.merge(attributes) { _, new in new }
        self.items[key] = item
        return errSecSuccess
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        if let failingStatus = self.failingStatus {
            return failingStatus
        }
        let key = self._key(attributes)
        guard self.items[key] == nil else {
            return errSecDuplicateItem
        }
        self.items[key] = attributes
        return errSecSuccess
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        if let failingStatus = self.failingStatus {
            return failingStatus
        }
        return self.items.removeValue(forKey: self._key(query)) == nil ? errSecItemNotFound : errSecSuccess
    }

    /// 項目のデータを直接書き換える（壊れたデータを読んだときの確認に使う）
    func setData(_ data: Data, service: String, account: String) {
        self.items["\(service)/\(account)"]?[kSecValueData as String] = data
    }

    private func _key(_ query: [String: Any]) -> String {
        let service = query[kSecAttrService as String] as? String ?? ""
        let account = query[kSecAttrAccount as String] as? String ?? ""
        return "\(service)/\(account)"
    }
}
