import Domain
import Foundation
import Observation
import os

/// `AuthRepository` の実装。認証情報は `TokenStore`（Keychain）に、状態はここに持つ（ADR 0005・0011）
@Observable
final class LiveAuthRepository: AuthRepository {
    /// アクセストークンの期限のこの秒数前になったら、先に更新する
    static let refreshMargin: TimeInterval = 5 * 60

    private(set) var state: AuthState

    @ObservationIgnored private let _tokenStore: any TokenStore
    @ObservationIgnored private let _userSource: any UserRemoteDataSource
    @ObservationIgnored private let _deviceFlow: any DeviceFlowService
    @ObservationIgnored private let _now: () -> Date
    @ObservationIgnored private let _logger = Logger(subsystem: "StarlightKit", category: "LiveAuthRepository")

    /// 今の認証情報。ログアウトしていれば nil
    @ObservationIgnored private var _credential: AuthCredential?
    /// 走っている更新。リフレッシュトークンは 1 回使うと無効になるので、同時に 1 つだけ走らせる
    @ObservationIgnored private var _refreshTask: Task<Result<AuthCredential, AppError>, Never>?

    /// 保存済みの認証情報があれば、ユーザーを確かめる前からログインの状態で始める（起動直後にログインを促さないため）
    init(
        tokenStore: any TokenStore,
        userSource: any UserRemoteDataSource,
        deviceFlow: any DeviceFlowService,
        now: @escaping () -> Date = { Date() }
    ) {
        self._tokenStore = tokenStore
        self._userSource = userSource
        self._deviceFlow = deviceFlow
        self._now = now
        do {
            self._credential = try tokenStore.load()
        } catch {
            // 読めなければログインし直してもらう
            self._logger.error("保存済みの認証情報を読めませんでした")
        }
        self.state = self._credential == nil ? .signedOut : .signedIn(nil)
    }

    func restore() async {
        guard self._credential != nil else {
            return
        }
        do {
            let user = try await self.authorized { accessToken throws(AppError) in
                try await self._userSource.fetchUser(accessToken: accessToken)
            }
            self.state = .signedIn(user)
        } catch .unauthorized {
            // `authorized` がログアウトの状態にしている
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

    func authorized<T>(
        _ operation: (_ accessToken: String) async throws(AppError) -> T
    ) async throws(AppError) -> T {
        let accessToken = try await self._validAccessToken()
        do {
            return try await operation(accessToken)
        } catch .unauthorized {
            let refreshedToken = try await self._accessTokenAfterRejection(of: accessToken)
            do {
                return try await operation(refreshedToken)
            } catch .unauthorized {
                self._discardCredential()
                throw .unauthorized
            }
        }
    }

    /// 使えるアクセストークンを返す。期限まで `refreshMargin` 秒以内なら先に更新する
    private func _validAccessToken() async throws(AppError) -> String {
        guard let credential = self._credential else {
            throw .unauthorized
        }
        guard let expiresAt = credential.accessTokenExpiresAt,
            expiresAt.addingTimeInterval(-Self.refreshMargin) <= self._now()
        else {
            return credential.accessToken
        }
        return try await self._refresh().accessToken
    }

    /// `rejectedToken` が 401 で拒否されたあとに使うトークンを返す。
    /// ほかの呼び出しがもう更新していれば、その新しいトークンを返す
    private func _accessTokenAfterRejection(of rejectedToken: String) async throws(AppError) -> String {
        guard let credential = self._credential else {
            throw .unauthorized
        }
        if credential.accessToken != rejectedToken {
            return credential.accessToken
        }
        return try await self._refresh().accessToken
    }

    /// 更新する。走っている更新があれば、その結果を待つ
    private func _refresh() async throws(AppError) -> AuthCredential {
        if let task = self._refreshTask {
            return try await task.value.get()
        }
        let task = Task { [weak self] () -> Result<AuthCredential, AppError> in
            guard let self else {
                return .failure(.unauthorized)
            }
            return await self._performRefresh()
        }
        self._refreshTask = task
        let result = await task.value
        self._refreshTask = nil
        return try result.get()
    }

    private func _performRefresh() async -> Result<AuthCredential, AppError> {
        guard let refreshToken = self._credential?.refreshToken else {
            // 期限のないトークンが拒否された。ログインし直してもらう（ADR 0005）
            self._discardCredential()
            return .failure(.unauthorized)
        }
        if let refreshExpiresAt = self._credential?.refreshTokenExpiresAt, refreshExpiresAt <= self._now() {
            self._discardCredential()
            return .failure(.unauthorized)
        }

        let refreshed: AuthCredential
        do {
            refreshed = try await self._deviceFlow.refresh(refreshToken: refreshToken)
        } catch .unauthorized {
            self._discardCredential()
            return .failure(.unauthorized)
        } catch {
            // オフラインなど。リフレッシュトークンはまだ使えるので残す
            return .failure(error)
        }

        // 更新を待つ間にログアウトしていたら、結果を捨てる
        guard self._credential != nil else {
            return .failure(.unauthorized)
        }
        self._credential = refreshed
        do {
            try self._tokenStore.save(refreshed)
        } catch {
            // 古いリフレッシュトークンはもう使えないので、保存できなくてもこの起動の間は新しい 1 組で続ける。
            // 次の起動では古い 1 組を読み、更新を拒否されてログインし直すことになる
            self._logger.error("更新した認証情報を保存できませんでした")
        }
        return .success(refreshed)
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
