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
