import Domain
import Foundation
import Observation
import os

/// `AuthRepository` の実装。認証情報は `TokenStore`（Keychain）に、状態はここに持つ（ADR 0005・0011）
@Observable
final class LiveAuthRepository: AuthRepository {
    private(set) var state: AuthState

    @ObservationIgnored private let _tokenStore: any TokenStore
    @ObservationIgnored private let _userSource: any UserRemoteDataSource
    @ObservationIgnored private let _logger = Logger(subsystem: "StarlightKit", category: "LiveAuthRepository")

    /// 今の認証情報。ログアウトしていれば nil
    @ObservationIgnored private var _credential: AuthCredential?

    /// 保存済みの認証情報があれば、ユーザーを確かめる前からログインの状態で始める（起動直後にログインを促さないため）
    init(tokenStore: any TokenStore, userSource: any UserRemoteDataSource) {
        self._tokenStore = tokenStore
        self._userSource = userSource
        do {
            self._credential = try tokenStore.load()
        } catch {
            // 読めなければログインし直してもらう
            self._logger.error("保存済みの認証情報を読めませんでした")
        }
        self.state = self._credential == nil ? .signedOut : .signedIn(nil)
    }

    func restore() async {
        guard let credential = self._credential else {
            return
        }
        do {
            let user = try await self._userSource.fetchUser(accessToken: credential.accessToken)
            self.state = .signedIn(user)
        } catch .unauthorized {
            self._discardCredential()
        } catch {
            // オフラインなどで確かめられなかった。トークンは残し、次に API を呼んだときに分かる
            self._logger.error("ユーザーを確かめられませんでした: \(String(describing: error), privacy: .public)")
        }
    }

    func signIn(with credential: AuthCredential) async throws(AppError) {
        try self._tokenStore.save(credential)
        self._credential = credential
        self.state = .signedIn(nil)
        do {
            let user = try await self._userSource.fetchUser(accessToken: credential.accessToken)
            self.state = .signedIn(user)
        } catch .unauthorized {
            self._discardCredential()
            throw .unauthorized
        } catch {
            // トークンは取れているので、ログインは成功として扱う。ユーザーは次の起動で取る
            self._logger.error("ログイン後にユーザーを取れませんでした: \(String(describing: error), privacy: .public)")
        }
    }

    func signOut() throws(AppError) {
        self._credential = nil
        self.state = .signedOut
        try self._tokenStore.delete()
    }

    /// 無効になった認証情報を消し、ログアウトの状態にする。消すのに失敗してもこの起動の間はログアウトの状態にする
    private func _discardCredential() {
        self._credential = nil
        self.state = .signedOut
        do {
            try self._tokenStore.delete()
        } catch {
            self._logger.error("無効な認証情報を消せませんでした")
        }
    }
}
