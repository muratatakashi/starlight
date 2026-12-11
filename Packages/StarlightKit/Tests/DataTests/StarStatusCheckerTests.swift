import Domain
import Foundation
import Testing

@testable import Data

/// 一覧に出したリポジトリのスター状態をまとめて確かめる処理（同時に投げる数、失敗の扱い）を確かめる
struct StarStatusCheckerTests {
    private static let _credential = AuthCredential(
        accessToken: "ghu_1",
        accessTokenExpiresAt: nil,
        refreshToken: nil,
        refreshTokenExpiresAt: nil
    )

    private static func _targets(_ count: Int) -> [GitRepoID: String] {
        Dictionary(uniqueKeysWithValues: (1...count).map { (GitRepoID($0), "owner/repo-\($0)") })
    }

    private func _signedInRepository() -> LiveAuthRepository {
        LiveAuthRepository.make(tokenStore: StubTokenStore(Self._credential))
    }

    /// ログイン中は、リポジトリごとにアクセストークン付きで確かめ、結果を id ごとに返すこと
    @Test func checksEachRepository() async {
        let remote = StubStarStatusRemoteDataSource { fullName in
            .success(fullName == "owner/repo-2")
        }
        let checker = StarStatusChecker(remote: remote, authRepository: self._signedInRepository())

        let result = await checker.check(Self._targets(3))

        #expect(result == [GitRepoID(1): false, GitRepoID(2): true, GitRepoID(3): false])
        #expect(remote.receivedFullNames.sorted() == ["owner/repo-1", "owner/repo-2", "owner/repo-3"])
        #expect(Set(remote.receivedAccessTokens) == ["ghu_1"])
    }

    /// ログインしていなければ、1 件も確かめずに空を返すこと（すべてスターなしとして出す）
    @Test func skipsWhenSignedOut() async {
        let remote = StubStarStatusRemoteDataSource { _ in .success(true) }
        let checker = StarStatusChecker(
            remote: remote,
            authRepository: LiveAuthRepository.make(tokenStore: StubTokenStore())
        )

        let result = await checker.check(Self._targets(3))

        #expect(result.isEmpty)
        #expect(remote.receivedFullNames.isEmpty)
    }

    /// 同時に投げる数が上限を超えないこと。上限までは並べて投げること
    @Test func limitsConcurrentRequests() async {
        let remote = StubStarStatusRemoteDataSource { _ in .success(false) }
        let checker = StarStatusChecker(
            remote: remote,
            authRepository: self._signedInRepository(),
            maxConcurrentRequests: 3
        )

        let result = await checker.check(Self._targets(20))

        #expect(result.count == 20)
        #expect(remote.maxInFlight == 3)
    }

    /// 1 件の失敗（通信やサーバーのエラー）は、その 1 件を結果から外すだけで、ほかは確かめ続けること
    @Test func omitsFailedRepository() async {
        let remote = StubStarStatusRemoteDataSource { fullName in
            fullName == "owner/repo-2" ? .failure(.invalidResponse(statusCode: 500)) : .success(true)
        }
        let checker = StarStatusChecker(remote: remote, authRepository: self._signedInRepository())

        let result = await checker.check(Self._targets(3))

        #expect(result == [GitRepoID(1): true, GitRepoID(3): true])
    }

    /// トークンが無効（更新してもだめ）やレート制限なら、残りを投げずにやめること
    @Test(arguments: [AppError.unauthorized, AppError.rateLimited(resetAt: nil)])
    func stopsOnUnauthorizedOrRateLimited(error: AppError) async {
        let remote = StubStarStatusRemoteDataSource { _ in .failure(error) }
        let checker = StarStatusChecker(
            remote: remote,
            authRepository: self._signedInRepository(),
            maxConcurrentRequests: 2
        )

        let result = await checker.check(Self._targets(10))

        #expect(result.isEmpty)
        // 上限の 2 件は同時に投げているので、その分だけは届く
        #expect(remote.receivedFullNames.count <= 2)
    }
}

/// スター状態の確認の Stub。呼ばれた名前とトークンを残し、同時に動いている数の最大を数える。
/// 返す前に何度か実行を譲るので、ほかの確認が割り込める（同時に投げる数の確認に使う）
final class StubStarStatusRemoteDataSource: StarStatusRemoteDataSource {
    private let _result: (String) -> Result<Bool, AppError>
    private var _inFlight = 0
    private(set) var maxInFlight = 0
    private(set) var receivedFullNames: [String] = []
    private(set) var receivedAccessTokens: [String] = []

    init(result: @escaping (String) -> Result<Bool, AppError>) {
        self._result = result
    }

    func isStarred(fullName: String, accessToken: String) async throws(AppError) -> Bool {
        self.receivedFullNames.append(fullName)
        self.receivedAccessTokens.append(accessToken)
        self._inFlight += 1
        self.maxInFlight = max(self.maxInFlight, self._inFlight)
        for _ in 0..<5 {
            await Task.yield()
        }
        self._inFlight -= 1
        return try self._result(fullName).get()
    }
}
