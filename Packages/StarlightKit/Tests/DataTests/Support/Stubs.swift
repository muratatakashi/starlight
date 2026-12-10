import Domain
import Foundation

@testable import Data

/// 検索の結果を順番に返す Stub。呼ばれるたびに先頭から 1 つずつ使い、受け取った検索の条件を残す
final class StubSearchRemoteDataSource: SearchRemoteDataSource {
    private var _results: [Result<Data, AppError>]
    private(set) var receivedQueries: [SearchQuery] = []

    init(_ results: [Result<Data, AppError>]) {
        self._results = results
    }

    func search(_ query: SearchQuery) async throws(AppError) -> Data {
        self.receivedQueries.append(query)
        guard !self._results.isEmpty else {
            throw .network
        }
        return try self._results.removeFirst().get()
    }
}

/// メモリ上に保存する StarStore。保存と読み込みの失敗も再現できる
final class StubStarStore: StarStore {
    var saved: [GitRepoID: Bool]
    var failsOnSave = false
    var failsOnLoad = false

    init(_ saved: [GitRepoID: Bool] = [:]) {
        self.saved = saved
    }

    func loadAll() throws(AppError) -> [GitRepoID: Bool] {
        if self.failsOnLoad {
            throw .persistence
        }
        return self.saved
    }

    func save(isStarred: Bool, for id: GitRepoID) throws(AppError) {
        if self.failsOnSave {
            throw .persistence
        }
        self.saved[id] = isStarred
    }
}

/// テスト用の検索の応答を作る
enum SearchJSON {
    struct Item {
        var id: Int
        var starCount = 10
    }

    static func data(_ items: [Item]) -> Data {
        let body = items.map { item in
            """
            {"id": \(item.id), "full_name": "example/repo\(item.id)",
             "owner": {"login": "example", "avatar_url": "https://example.com/\(item.id).png"},
             "description": null, "language": "Swift", "topics": [],
             "stargazers_count": \(item.starCount), "forks_count": 0}
            """
        }
        return Data(("{\"total_count\": \(items.count), \"items\": [" + body.joined(separator: ",") + "]}").utf8)
    }

    static func data(ids: [Int]) -> Data {
        Self.data(ids.map { Item(id: $0) })
    }
}

/// テストごとに別の一時ディレクトリを使うキャッシュ
func makeTemporaryCache() -> SearchResponseCache {
    SearchResponseCache(
        directory: FileManager.default.temporaryDirectory
            .appending(path: "LiveGitRepoRepositoryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    )
}

/// メモリ上に保存する TokenStore。保存・読み込み・削除の失敗も再現できる
final class StubTokenStore: TokenStore {
    var credential: AuthCredential?
    var failsOnLoad = false
    var failsOnSave = false
    var failsOnDelete = false

    init(_ credential: AuthCredential? = nil) {
        self.credential = credential
    }

    func load() throws(AppError) -> AuthCredential? {
        if self.failsOnLoad {
            throw .persistence
        }
        return self.credential
    }

    func save(_ credential: AuthCredential) throws(AppError) {
        if self.failsOnSave {
            throw .persistence
        }
        self.credential = credential
    }

    func delete() throws(AppError) {
        if self.failsOnDelete {
            throw .persistence
        }
        self.credential = nil
    }
}

/// ユーザーの取得結果を順番に返す Stub。受け取ったアクセストークンを残す
final class StubUserRemoteDataSource: UserRemoteDataSource {
    private var _results: [Result<GitHubUser, AppError>]
    private(set) var receivedAccessTokens: [String] = []

    init(_ results: [Result<GitHubUser, AppError>]) {
        self._results = results
    }

    func fetchUser(accessToken: String) async throws(AppError) -> GitHubUser {
        self.receivedAccessTokens.append(accessToken)
        guard !self._results.isEmpty else {
            throw .network
        }
        return try self._results.removeFirst().get()
    }
}

/// Device Flow の通信の Stub。更新の結果を順番に返し、呼ばれた回数と送られたリフレッシュトークンを残す。
/// 更新は返す前に何度か実行を譲るので、そのあいだに別の呼び出しが割り込める（同時の更新をまとめるかの確認に使う）
final class StubDeviceFlowService: DeviceFlowService {
    private var _refreshResults: [Result<AuthCredential, AppError>]
    private(set) var receivedRefreshTokens: [String] = []

    init(refreshResults: [Result<AuthCredential, AppError>] = []) {
        self._refreshResults = refreshResults
    }

    func requestDeviceCode(scope: String) async throws(AppError) -> DeviceAuthorization {
        throw .network
    }

    func pollToken(deviceCode: String) async throws(AppError) -> DeviceTokenPollResult {
        throw .network
    }

    func refresh(refreshToken: String) async throws(AppError) -> AuthCredential {
        self.receivedRefreshTokens.append(refreshToken)
        for _ in 0..<10 {
            await Task.yield()
        }
        guard !self._refreshResults.isEmpty else {
            throw .network
        }
        return try self._refreshResults.removeFirst().get()
    }
}

extension LiveAuthRepository {
    /// テスト用の組み立て。指定しなければ、更新は呼ばれると失敗し、時計は `LiveAuthRepository.testNow` で止まる
    static func make(
        tokenStore: StubTokenStore,
        userSource: StubUserRemoteDataSource = StubUserRemoteDataSource([]),
        deviceFlow: StubDeviceFlowService = StubDeviceFlowService(),
        now: Date = LiveAuthRepository.testNow
    ) -> LiveAuthRepository {
        LiveAuthRepository(tokenStore: tokenStore, userSource: userSource, deviceFlow: deviceFlow, now: { now })
    }

    /// テストで使う「今」の時刻
    static let testNow = Date(timeIntervalSince1970: 1_000_000)
}
