import Domain
import Foundation
import Security
import Testing

@testable import Data

/// Keychain への認証情報の保存を、メモリ上の Keychain で確かめる
/// （パッケージのテストには Keychain の権限がないため。本物の Keychain は実装計画の Step 35 で確かめる）
struct KeychainTokenStoreTests {
    private let _keychain = InMemoryKeychainClient()
    private let _store: KeychainTokenStore

    init() {
        self._store = KeychainTokenStore(service: "test", client: self._keychain)
    }

    private let _credential = AuthCredential(
        accessToken: "access-1",
        accessTokenExpiresAt: Date(timeIntervalSince1970: 1_000),
        refreshToken: "refresh-1",
        refreshTokenExpiresAt: Date(timeIntervalSince1970: 2_000)
    )

    /// まだ何も保存していないときは、nil を返すこと
    @Test func loadsNilInitially() throws {
        #expect(try self._store.load() == nil)
    }

    /// 保存した 1 組（トークンと期限）を、そのまま読めること
    @Test func savesAndLoads() throws {

        try self._store.save(self._credential)

        #expect(try self._store.load() == self._credential)
    }

    /// もう一度保存すると、追加ではなく上書きすること（更新で新しい 1 組に替えるため）
    @Test func overwritesExistingCredential() throws {
        let refreshed = AuthCredential(
            accessToken: "access-2",
            accessTokenExpiresAt: Date(timeIntervalSince1970: 3_000),
            refreshToken: "refresh-2",
            refreshTokenExpiresAt: Date(timeIntervalSince1970: 4_000)
        )

        try self._store.save(self._credential)
        try self._store.save(refreshed)

        #expect(try self._store.load() == refreshed)
    }

    /// 期限のないトークン（期限とリフレッシュトークンが nil）も保存できること
    @Test func savesCredentialWithoutExpiration() throws {
        let credential = AuthCredential(
            accessToken: "access-1",
            accessTokenExpiresAt: nil,
            refreshToken: nil,
            refreshTokenExpiresAt: nil
        )

        try self._store.save(credential)

        #expect(try self._store.load() == credential)
    }

    /// 削除すると読めなくなること
    @Test func deletes() throws {
        try self._store.save(self._credential)

        try self._store.delete()

        #expect(try self._store.load() == nil)
    }

    /// 何も保存していないときに削除しても、エラーにならないこと（ログアウトを何度押しても困らないように）
    @Test func deletingNothingSucceeds() throws {
        try self._store.delete()
    }

    /// service 名が違えば、別の保存先として扱うこと
    @Test func separatesByService() throws {
        let other = KeychainTokenStore(service: "other", client: self._keychain)

        try self._store.save(self._credential)

        #expect(try other.load() == nil)
    }

    /// 新しく保存する項目は、この端末だけで、ロックを一度解除したあとに読める設定にすること
    @Test func addsWithThisDeviceOnlyAccessibility() throws {
        try self._store.save(self._credential)

        let accessible = self._keychain.items["test/github"]?[kSecAttrAccessible as String] as? String
        #expect(accessible == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    /// Keychain がエラーを返したら、どの操作も `.persistence` になること
    @Test(arguments: [errSecMissingEntitlement, errSecInteractionNotAllowed])
    func keychainErrorBecomesPersistence(status: OSStatus) {
        self._keychain.failingStatus = status

        #expect(throws: AppError.persistence) { try self._store.load() }
        #expect(throws: AppError.persistence) { try self._store.save(self._credential) }
        #expect(throws: AppError.persistence) { try self._store.delete() }
    }

    /// 保存済みのデータが壊れていたら、`.persistence` になること
    @Test func corruptDataBecomesPersistence() throws {
        try self._store.save(self._credential)
        self._keychain.setData(Data("broken".utf8), service: "test", account: "github")

        #expect(throws: AppError.persistence) { try self._store.load() }
    }
}
