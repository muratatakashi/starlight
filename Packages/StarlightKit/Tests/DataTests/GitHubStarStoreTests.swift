import Domain
import Foundation
import Testing

@testable import Data

/// GitHub をスターの保存先にする組み合わせ（スター状態の確認と付け外しを、ログインのトークンで行う）を確かめる
struct GitHubStarStoreTests {
    private static let _credential = AuthCredential(
        accessToken: "ghu_1",
        accessTokenExpiresAt: nil,
        refreshToken: nil,
        refreshTokenExpiresAt: nil
    )

    private func _makeStore(
        signedIn: Bool = true,
        remote: StubStarStatusRemoteDataSource = StubStarStatusRemoteDataSource { _ in .success(true) },
        service: StubStarService = StubStarService()
    ) -> GitHubStarStore {
        let authRepository = LiveAuthRepository.make(tokenStore: StubTokenStore(signedIn ? Self._credential : nil))
        return GitHubStarStore(
            checker: StarStatusChecker(remote: remote, authRepository: authRepository),
            service: service,
            authRepository: authRepository
        )
    }

    /// GitHub から読んだスター状態は、GitHub のスター数に含まれていること
    @Test func statesAreCountedInStarCount() {
        #expect(self._makeStore().isCountedInStarCount)
    }

    /// スター状態はリポジトリごとに確かめた結果を返すこと
    @Test func loadsStatesByChecking() async {
        let store = self._makeStore(remote: StubStarStatusRemoteDataSource { .success($0 == "example/repo1") })

        let states = await store.loadStates(for: [GitRepoID(1): "example/repo1", GitRepoID(2): "example/repo2"])

        #expect(states == [GitRepoID(1): true, GitRepoID(2): false])
    }

    /// 付け外しは、ログインのトークンで GitHub に送ること
    @Test func savesWithAccessToken() async throws {
        let service = StubStarService()
        let store = self._makeStore(service: service)

        try await store.save(isStarred: true, id: GitRepoID(1), fullName: "example/repo1")

        let expected = StubStarService.Call(isStarred: true, fullName: "example/repo1", accessToken: "ghu_1")
        #expect(service.received == [expected])
    }

    /// ログインしていなければ、送らずに `.unauthorized` を投げること
    @Test func saveRequiresSignIn() async {
        let service = StubStarService()
        let store = self._makeStore(signedIn: false, service: service)

        await #expect(throws: AppError.unauthorized) {
            try await store.save(isStarred: true, id: GitRepoID(1), fullName: "example/repo1")
        }
        #expect(service.received.isEmpty)
    }
}

/// スターの付け外しの Stub。受け取った内容を残す
final class StubStarService: StarService {
    struct Call: Equatable {
        var isStarred: Bool
        var fullName: String
        var accessToken: String
    }

    private(set) var received: [Call] = []

    func setStarred(_ isStarred: Bool, fullName: String, accessToken: String) async throws(AppError) {
        self.received.append(Call(isStarred: isStarred, fullName: fullName, accessToken: accessToken))
    }
}
