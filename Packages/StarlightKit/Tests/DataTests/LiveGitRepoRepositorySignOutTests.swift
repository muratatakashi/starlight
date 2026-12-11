import Domain
import Foundation
import Testing

@testable import Data

/// ログアウトの状態になったら、Repository が読み込んだスター状態を消すことを確かめる。
/// 手動のログアウトだけでなく、トークンの更新を拒否されたときの自動のログアウトも対象にする。
/// 認証は本物の `LiveAuthRepository` に Stub の保存先と通信をつないで使う
struct LiveGitRepoRepositorySignOutTests {
    private static let _now = LiveAuthRepository.testNow
    private static let _user = GitHubUser(login: "octocat", avatarURL: URL(string: "https://avatars.example.com/u/1")!)

    /// まだ期限の切れていない 1 組
    private static func _credential(_ suffix: String) -> AuthCredential {
        AuthCredential(
            accessToken: "ghu_\(suffix)",
            accessTokenExpiresAt: Self._now.addingTimeInterval(8 * 60 * 60),
            refreshToken: "ghr_\(suffix)",
            refreshTokenExpiresAt: Self._now.addingTimeInterval(180 * 24 * 60 * 60)
        )
    }

    /// id 1 にスターを付けた状態を GitHub から読んだ Repository を作る
    private func _makeSearchedRepository(
        authRepository: LiveAuthRepository
    ) async throws -> LiveGitRepoRepository {
        let data = SearchJSON.data([SearchJSON.Item(id: 1, starCount: 10)])
        let repository = LiveGitRepoRepository(
            remote: StubSearchRemoteDataSource([.success(data)]),
            cache: makeTemporaryCache(),
            starStore: StubStarStore([GitRepoID(1): true], isCountedInStarCount: true),
            authRepository: authRepository
        )
        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value
        return repository
    }

    /// 状態の変化への反応は非同期なので、条件が満たされるまで少し待つ
    private func _waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<100 where !condition() {
            await Task.yield()
        }
    }

    /// トークンの更新を拒否されて自動でログアウトしたら、スター状態を消すこと
    @Test func clearsStarStatesWhenSignedOutAutomatically() async throws {
        let authRepository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            deviceFlow: StubDeviceFlowService(refreshResults: [.failure(.unauthorized)])
        )
        let repository = try await self._makeSearchedRepository(authRepository: authRepository)
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)

        _ = try? await authRepository.authorized { _ throws(AppError) -> Int in throw .unauthorized }
        #expect(authRepository.state == .signedOut)
        await self._waitUntil { repository.gitRepo(id: GitRepoID(1))?.isStarred == false }

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
    }

    /// ログイン中のまま状態が変わっても（ユーザーを取れたときなど）、スター状態は消さないこと
    @Test func keepsStarStatesWhileSignedIn() async throws {
        let authRepository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            userSource: StubUserRemoteDataSource([.success(Self._user)])
        )
        let repository = try await self._makeSearchedRepository(authRepository: authRepository)

        await authRepository.restore()
        #expect(authRepository.state == .signedIn(Self._user))
        for _ in 0..<10 {
            await Task.yield()
        }

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
    }

    /// 一度ログアウトして入り直したあとのログアウトでも、スター状態を消すこと（見張りが 1 回で終わらない）
    @Test func clearsStarStatesOnEverySignOut() async throws {
        let authRepository = LiveAuthRepository.make(
            tokenStore: StubTokenStore(Self._credential("old")),
            userSource: StubUserRemoteDataSource([.success(Self._user)])
        )
        let repository = try await self._makeSearchedRepository(authRepository: authRepository)
        try authRepository.signOut()
        await self._waitUntil { repository.gitRepo(id: GitRepoID(1))?.isStarred == false }

        try await authRepository.signIn(with: Self._credential("new"))
        repository.reloadStarStates()
        await repository.pendingStarStates?.value
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)

        try authRepository.signOut()
        await self._waitUntil { repository.gitRepo(id: GitRepoID(1))?.isStarred == false }

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
    }
}
