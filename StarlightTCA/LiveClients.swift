import Domain
import FeaturesTCA
import Observation

// TCA 版の Reducer が使う依存クライアントの本物の値（ADR 0013、ADR 0017）
//
// クライアントは `FeaturesTCA` で `TestDependencyKey` に準拠している（テスト用とプレビュー用の値を持つ）。
// ここで `DependencyKey` に準拠させて `liveValue` を足すと、アプリを動かしたときの `@Dependency` がこの値になる。
// クロージャは、MainActor の箱（`LiveDependencies.shared`）を `await` で呼ぶ

nonisolated extension GitRepoClient: @retroactive DependencyKey {
    public static let liveValue = Self(
        search: { query async throws(AppError) in try await LiveDependencies.shared.search(query) },
        refresh: { () async throws(AppError) in try await LiveDependencies.shared.refresh() },
        gitRepo: { id in await LiveDependencies.shared.gitRepo(id: id) },
        reloadStarStates: { await LiveDependencies.shared.reloadStarStates() },
        gitRepos: { await LiveDependencies.shared.gitReposStream() }
    )
}

nonisolated extension AuthClient: @retroactive DependencyKey {
    public static let liveValue = Self(
        state: { await LiveDependencies.shared.authStateStream() },
        restore: { await LiveDependencies.shared.restore() }
    )
}

nonisolated extension SignInClient: @retroactive DependencyKey {
    public static let liveValue = Self(
        requestCode: { () async throws(AppError) in try await LiveDependencies.shared.requestCode() },
        waitForAuthorization: { authorization async throws(AppError) in
            try await LiveDependencies.shared.waitForAuthorization(authorization)
        }
    )
}

nonisolated extension SignOutClient: @retroactive DependencyKey {
    public static let liveValue = Self(
        signOut: { () async throws(AppError) in try await LiveDependencies.shared.signOut() }
    )
}

nonisolated extension ToggleStarClient: @retroactive DependencyKey {
    public static let liveValue = Self(
        setStarred: { isStarred, id async throws(AppError) in
            try await LiveDependencies.shared.setStarred(isStarred, id: id)
        }
    )
}

/// `Data` の Repository とユースケースを入れておく MainActor の箱
///
/// Repository とユースケースのプロトコルは MainActor のクラス向けで、`Sendable` ではない。
/// MainActor のクラスに入れると箱は `Sendable` になり、クライアントの `@Sendable` なクロージャから使える
final class LiveDependencies {
    /// 本物の依存。最初にクライアントが呼ばれたときに、CompositionRoot で組み立てる。
    /// 5 つのクライアントが同じ箱を使うので、一覧と詳細とログインが同じ Repository を見る（ADR 0002）
    static let shared = CompositionRoot.make()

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
