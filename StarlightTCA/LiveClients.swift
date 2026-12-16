import Domain
import FeaturesTCA
import Observation

/// TCA 版の Reducer に渡す依存クライアントの本物の値（ADR 0013）
///
/// `Data` の Repository とユースケースを MainActor の箱（`LiveDependencies`）に入れ、クライアントのクロージャから箱越しに呼ぶ。
/// 値の変化は `Observations` で受けて `AsyncStream` に流す
struct LiveClients {
    let gitRepo: GitRepoClient
    let auth: AuthClient
    let signIn: SignInClient
    let signOut: SignOutClient
    let toggleStar: ToggleStarClient

    init(dependencies: LiveDependencies) {
        self.gitRepo = GitRepoClient(
            search: { query async throws(AppError) in try await dependencies.search(query) },
            refresh: { () async throws(AppError) in try await dependencies.refresh() },
            gitRepo: { id in await dependencies.gitRepo(id: id) },
            reloadStarStates: { await dependencies.reloadStarStates() },
            gitRepos: { await dependencies.gitReposStream() }
        )
        self.auth = AuthClient(
            state: { await dependencies.authStateStream() },
            restore: { await dependencies.restore() }
        )
        self.signIn = SignInClient(
            requestCode: { () async throws(AppError) in try await dependencies.requestCode() },
            waitForAuthorization: { authorization async throws(AppError) in
                try await dependencies.waitForAuthorization(authorization)
            }
        )
        self.signOut = SignOutClient(
            signOut: { () async throws(AppError) in try await dependencies.signOut() }
        )
        self.toggleStar = ToggleStarClient(
            setStarred: { isStarred, id async throws(AppError) in
                try await dependencies.setStarred(isStarred, id: id)
            }
        )
    }
}

/// `Data` の Repository とユースケースを入れておく MainActor の箱
///
/// Repository とユースケースのプロトコルは MainActor のクラス向けで、`Sendable` ではない。
/// MainActor のクラスに入れると箱は `Sendable` になり、クライアントの `@Sendable` なクロージャから使える
final class LiveDependencies {
    private let _gitRepoRepository: any GitRepoRepository
    private let _authRepository: any AuthRepository
    private let _signIn: any SignInUseCase
    private let _signOut: any SignOutUseCase
    private let _toggleStar: any ToggleStarUseCase

    init(
        gitRepoRepository: any GitRepoRepository,
        authRepository: any AuthRepository,
        signIn: any SignInUseCase,
        signOut: any SignOutUseCase,
        toggleStar: any ToggleStarUseCase
    ) {
        self._gitRepoRepository = gitRepoRepository
        self._authRepository = authRepository
        self._signIn = signIn
        self._signOut = signOut
        self._toggleStar = toggleStar
    }

    func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome {
        try await self._gitRepoRepository.search(query)
    }

    func refresh() async throws(AppError) -> SearchOutcome {
        try await self._gitRepoRepository.refresh()
    }

    func gitRepo(id: GitRepoID) -> GitRepo? {
        self._gitRepoRepository.gitRepo(id: id)
    }

    func reloadStarStates() {
        self._gitRepoRepository.reloadStarStates()
    }

    /// 今出しているリポジトリ。購読を始めた時点の値を流し、そのあとは変わるたびに流す
    func gitReposStream() -> AsyncStream<[GitRepo]> {
        Self._stream(Observations { [weak self] in self?._gitRepoRepository.gitRepos ?? [] })
    }

    func restore() async {
        await self._authRepository.restore()
    }

    /// ログインの状態。購読を始めた時点の値を流し、そのあとは変わるたびに流す
    func authStateStream() -> AsyncStream<AuthState> {
        Self._stream(Observations { [weak self] in self?._authRepository.state ?? .signedOut })
    }

    func requestCode() async throws(AppError) -> DeviceAuthorization {
        try await self._signIn.requestCode()
    }

    func waitForAuthorization(_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome {
        try await self._signIn.waitForAuthorization(authorization)
    }

    func signOut() throws(AppError) {
        try self._signOut.signOut()
    }

    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
        try await self._toggleStar.setStarred(isStarred, id: id)
    }

    /// `Observations` を `AsyncStream` に流す。購読を止めたら（Effect の取り消しなど）、受け取りの Task も止める
    private static func _stream<Element: Sendable>(
        _ observations: Observations<Element, Never>
    ) -> AsyncStream<Element> {
        AsyncStream { continuation in
            let task = Task {
                for await value in observations {
                    continuation.yield(value)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
