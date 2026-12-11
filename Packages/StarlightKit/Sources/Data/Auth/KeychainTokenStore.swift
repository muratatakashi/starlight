import Domain
import Foundation
import os

/// 認証情報を Keychain に保存する。1 組を JSON にして、汎用パスワードの 1 項目に入れる（ADR 0005・0011）
final class KeychainTokenStore: TokenStore {
    private static let _logger = Logger(subsystem: "StarlightKit", category: "KeychainTokenStore")
    private static let _account = "github"

    private let _service: String
    private let _client: any KeychainClient

    /// - Parameters:
    ///   - service: Keychain の項目を分ける名前
    ///   - client: Keychain の呼び出し口。テストでは偽物を渡す
    init(service: String, client: any KeychainClient = SystemKeychainClient()) {
        self._service = service
        self._client = client
    }

    func load() throws(AppError) -> AuthCredential? {
        var query = self._baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        let (status, data) = self._client.copyMatching(query)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data else {
            Self._logger.error("認証情報を読めませんでした: \(status, privacy: .public)")
            throw .persistence
        }
        do {
            return try JSONDecoder().decode(AuthCredential.self, from: data)
        } catch {
            Self._logger.error("保存済みの認証情報の形が不正です: \(String(describing: error), privacy: .public)")
            throw .persistence
        }
    }

    func save(_ credential: AuthCredential) throws(AppError) {
        let data: Data
        do {
            data = try JSONEncoder().encode(credential)
        } catch {
            throw .persistence
        }

        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = self._client.update(self._baseQuery(), attributes: attributes)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            Self._logger.error("認証情報を上書きできませんでした: \(updateStatus, privacy: .public)")
            throw .persistence
        }

        var query = self._baseQuery()
        query[kSecValueData as String] = data
        // 端末のロックを一度解除したあとなら、バックグラウンドでも読める。ほかの端末には移さない
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = self._client.add(query)
        guard addStatus == errSecSuccess else {
            Self._logger.error("認証情報を保存できませんでした: \(addStatus, privacy: .public)")
            throw .persistence
        }
    }

    func delete() throws(AppError) {
        let status = self._client.delete(self._baseQuery())
        guard status == errSecSuccess || status == errSecItemNotFound else {
            Self._logger.error("認証情報を消せませんでした: \(status, privacy: .public)")
            throw .persistence
        }
    }

    /// この保存先の項目を指す検索条件
    private func _baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: self._service,
            kSecAttrAccount as String: Self._account,
        ]
    }
}
