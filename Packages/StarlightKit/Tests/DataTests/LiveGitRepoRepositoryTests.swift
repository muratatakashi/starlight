import Domain
import Foundation
import Observation
import Synchronization
import Testing

@testable import Data

/// リポジトリとそのスター状態を 1 か所で持つ Repository
/// （検索、キャッシュへの切り替え、スターの付け外しと保存、変更の通知）を確かめる
struct LiveGitRepoRepositoryTests {
    private static let _swiftUI = SearchQuery(text: "swiftui", sort: .bestMatch)

    private func _makeRepository(
        remote: StubSearchRemoteDataSource,
        cache: SearchResponseCache = makeTemporaryCache(),
        starStore: StubStarStore = StubStarStore()
    ) -> LiveGitRepoRepository {
        LiveGitRepoRepository(remote: remote, cache: cache, starStore: starStore)
    }

    private func _makeRepository(
        remote: [Result<Data, AppError>],
        cache: SearchResponseCache = makeTemporaryCache(),
        starStore: StubStarStore = StubStarStore()
    ) -> LiveGitRepoRepository {
        self._makeRepository(remote: StubSearchRemoteDataSource(remote), cache: cache, starStore: starStore)
    }

    /// 検索し、検索のあとに始まるスター状態の読み込みが終わるまで待つ
    private func _searchAndLoadStars(
        _ repository: LiveGitRepoRepository,
        _ query: SearchQuery = .default
    ) async throws(AppError) {
        _ = try await repository.search(query)
        await repository.pendingStarStates?.value
    }

    private func _ids(_ repository: LiveGitRepoRepository) -> [Int] {
        repository.gitRepos.map(\.id.rawValue)
    }

    // MARK: - 検索

    /// 既定の検索に成功したら、応答の順のまま出し、キャッシュに保存すること
    @Test func defaultSearchPublishesInResponseOrderAndSavesCache() async throws {
        let data = SearchJSON.data(ids: [3, 1, 2])
        let cache = makeTemporaryCache()
        let repository = self._makeRepository(remote: [.success(data)], cache: cache)

        let outcome = try await repository.search(.default)

        #expect(outcome == .fresh)
        #expect(self._ids(repository) == [3, 1, 2])
        #expect(cache.load() == data)
    }

    /// 既定でない検索の結果は、キャッシュに保存しないこと（キャッシュは既定の検索だけ。ADR 0008）
    @Test func otherSearchDoesNotSaveCache() async throws {
        let cache = makeTemporaryCache()
        let repository = self._makeRepository(remote: [.success(SearchJSON.data(ids: [1]))], cache: cache)

        _ = try await repository.search(Self._swiftUI)

        #expect(self._ids(repository) == [1])
        #expect(cache.load() == nil)
    }

    /// 検索の結果が 0 件なら、一覧を空にすること
    @Test func emptyResultClearsList() async throws {
        let repository = self._makeRepository(
            remote: [.success(SearchJSON.data(ids: [1])), .success(SearchJSON.data(ids: []))]
        )
        _ = try await repository.search(.default)

        #expect(try await repository.search(Self._swiftUI) == .fresh)
        #expect(repository.gitRepos.isEmpty)
    }

    /// 起動時の既定の検索に失敗したら、キャッシュを出し、キャッシュで表示していると伝えること
    @Test func fallsBackToCacheWhenFirstDefaultSearchFails() async throws {
        let cache = makeTemporaryCache()
        try cache.save(SearchJSON.data(ids: [1, 2]))
        let repository = self._makeRepository(remote: [.failure(.offline)], cache: cache)

        let outcome = try await repository.search(.default)

        #expect(outcome == .cached(reason: .offline))
        #expect(self._ids(repository) == [1, 2])
    }

    /// 応答が壊れていたら、キャッシュを出し、その理由を伝えること
    @Test func fallsBackToCacheWhenResponseIsBroken() async throws {
        let cache = makeTemporaryCache()
        try cache.save(SearchJSON.data(ids: [1]))
        let repository = self._makeRepository(remote: [.success(Data("broken".utf8))], cache: cache)

        #expect(try await repository.search(.default) == .cached(reason: .decoding))
        #expect(self._ids(repository) == [1])
    }

    /// 既定でない検索に失敗したときは、キャッシュがあっても切り替えず、エラーを投げること
    /// （打ち込んだ検索語の結果として、既定の検索の結果を出さない）
    @Test func doesNotFallBackToCacheForOtherSearch() async throws {
        let cache = makeTemporaryCache()
        try cache.save(SearchJSON.data(ids: [1]))
        let repository = self._makeRepository(remote: [.failure(.offline)], cache: cache)

        await #expect(throws: AppError.offline) {
            try await repository.search(Self._swiftUI)
        }
        #expect(repository.gitRepos.isEmpty)
    }

    /// 失敗してキャッシュもないときは、元のエラーを投げること（エラー画面になる）
    @Test func throwsOriginalErrorWhenThereIsNoCache() async {
        let repository = self._makeRepository(remote: [.failure(.rateLimited(resetAt: nil))])

        await #expect(throws: AppError.rateLimited(resetAt: nil)) {
            try await repository.search(.default)
        }
        #expect(repository.gitRepos.isEmpty)
    }

    /// 一覧を出したあとの検索に失敗したときは、キャッシュに切り替えず、今の一覧を残すこと
    @Test func keepsCurrentListWhenLaterSearchFails() async throws {
        let cache = makeTemporaryCache()
        let repository = self._makeRepository(
            remote: [.success(SearchJSON.data(ids: [1, 2])), .failure(.network)],
            cache: cache
        )
        _ = try await repository.search(.default)
        try cache.save(SearchJSON.data(ids: [9]))

        await #expect(throws: AppError.network) {
            try await repository.search(.default)
        }
        #expect(self._ids(repository) == [1, 2])
    }

    /// キャッシュに保存できなくても、検索は成功として扱うこと
    @Test func succeedsEvenIfCacheCannotBeSaved() async throws {
        // 保存先のディレクトリと同じ名前のファイルを置き、キャッシュの書き込みを失敗させる
        let blocker = FileManager.default.temporaryDirectory.appending(path: "blocker-\(UUID().uuidString)")
        try Data().write(to: blocker)
        let repository = self._makeRepository(
            remote: [.success(SearchJSON.data(ids: [1]))],
            cache: SearchResponseCache(directory: blocker)
        )

        #expect(try await repository.search(.default) == .fresh)
        #expect(self._ids(repository) == [1])
    }

    /// id でリポジトリを探せること（見つからなければ nil）
    @Test func findsGitRepoByID() async throws {
        let repository = self._makeRepository(remote: [.success(SearchJSON.data(ids: [1, 2]))])
        _ = try await repository.search(.default)

        #expect(repository.gitRepo(id: GitRepoID(2))?.id == GitRepoID(2))
        #expect(repository.gitRepo(id: GitRepoID(99)) == nil)
    }

    // MARK: - 再取得

    /// 再取得は、最後に成功した検索の条件で検索し直すこと
    @Test func refreshRepeatsLastSuccessfulQuery() async throws {
        let remote = StubSearchRemoteDataSource([
            .success(SearchJSON.data(ids: [1])),
            .failure(.network),
            .success(SearchJSON.data(ids: [2])),
        ])
        let repository = self._makeRepository(remote: remote)
        _ = try await repository.search(Self._swiftUI)
        _ = try? await repository.search(SearchQuery(text: "失敗する", sort: .stars))

        _ = try await repository.refresh()

        #expect(remote.receivedQueries.last == Self._swiftUI)
        #expect(self._ids(repository) == [2])
    }

    /// まだ検索していなければ、再取得は既定の検索をすること
    @Test func refreshUsesDefaultQueryBeforeAnySearch() async throws {
        let remote = StubSearchRemoteDataSource([.success(SearchJSON.data(ids: [1]))])
        let repository = self._makeRepository(remote: remote)

        _ = try await repository.refresh()

        #expect(remote.receivedQueries == [.default])
    }

    /// キャッシュで表示しているときの再取得は、既定の検索をすること
    @Test func refreshAfterCacheFallbackUsesDefaultQuery() async throws {
        let cache = makeTemporaryCache()
        try cache.save(SearchJSON.data(ids: [1]))
        let remote = StubSearchRemoteDataSource([.failure(.offline), .success(SearchJSON.data(ids: [2]))])
        let repository = self._makeRepository(remote: remote, cache: cache)
        _ = try await repository.search(.default)

        #expect(try await repository.refresh() == .fresh)
        #expect(remote.receivedQueries == [.default, .default])
        #expect(self._ids(repository) == [2])
    }

    // MARK: - スター

    /// スターを付けると、スター状態と数が変わり、保存されること。外すと元に戻ること
    @Test func setsStarAndCount() async throws {
        let starStore = StubStarStore()
        let data = SearchJSON.data([.init(id: 1, starCount: 10)])
        let repository = self._makeRepository(remote: [.success(data)], starStore: starStore)
        try await self._searchAndLoadStars(repository)

        try await repository.setStarred(true, id: GitRepoID(1))
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 11)
        #expect(starStore.saved == [GitRepoID(1): true])

        try await repository.setStarred(false, id: GitRepoID(1))
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
        #expect(starStore.saved == [GitRepoID(1): false])
    }

    /// 保存できなかったときは、スター状態と数を元に戻してエラーを投げること
    @Test func rollsBackWhenSaveFails() async throws {
        let starStore = StubStarStore()
        starStore.saveError = .persistence
        let repository = self._makeRepository(
            remote: [.success(SearchJSON.data([.init(id: 1, starCount: 10)]))],
            starStore: starStore
        )
        try await self._searchAndLoadStars(repository)

        await #expect(throws: AppError.persistence) {
            try await repository.setStarred(true, id: GitRepoID(1))
        }
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
    }

    /// 検索し直しても、付けたスターが残ること
    @Test func keepsStarsAfterSearchingAgain() async throws {
        let data = SearchJSON.data([.init(id: 1, starCount: 10)])
        let repository = self._makeRepository(remote: [.success(data), .success(data)])
        try await self._searchAndLoadStars(repository)
        try await repository.setStarred(true, id: GitRepoID(1))

        _ = try await repository.refresh()
        await repository.pendingStarStates?.value

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 11)
    }

    /// 起動時に、保存してあるスター状態を反映すること
    @Test func appliesSavedStarsOnLaunch() async throws {
        let starStore = StubStarStore([GitRepoID(1): true, GitRepoID(2): false])
        let data = SearchJSON.data([.init(id: 1, starCount: 10), .init(id: 2, starCount: 10)])
        let repository = self._makeRepository(remote: [.success(data)], starStore: starStore)

        try await self._searchAndLoadStars(repository)

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 11)
        #expect(repository.gitRepo(id: GitRepoID(2))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(2))?.starCount == 10)
    }

    /// 保存してあるスターを読めなくても、スターなしで表示を続けること
    @Test func continuesWithoutSavedStarsWhenTheyCannotBeLoaded() async throws {
        let starStore = StubStarStore([GitRepoID(1): true])
        starStore.failsOnLoad = true
        let repository = self._makeRepository(remote: [.success(SearchJSON.data(ids: [1]))], starStore: starStore)

        try await self._searchAndLoadStars(repository)

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
    }

    /// 一覧にないリポジトリのスターを付け外ししようとしたら、見つからないエラーを投げること
    @Test func throwsNotFoundForUnknownGitRepo() async throws {
        let repository = self._makeRepository(remote: [.success(SearchJSON.data(ids: [1]))])
        _ = try await repository.search(.default)

        await #expect(throws: AppError.notFound) {
            try await repository.setStarred(true, id: GitRepoID(99))
        }
    }

    // MARK: - Observation

    /// スターが変わったら、一覧を見ている画面に変更が伝わること（一覧と詳細の両方に反映される仕組み）
    @Test func notifiesObserversWhenStarChanges() async throws {
        let repository = self._makeRepository(remote: [.success(SearchJSON.data(ids: [1]))])
        _ = try await repository.search(.default)
        let changed = Changed()
        withObservationTracking {
            _ = repository.gitRepos
        } onChange: {
            changed.value.withLock { $0 = true }
        }

        try await repository.setStarred(true, id: GitRepoID(1))

        #expect(changed.value.withLock { $0 })
    }
}

/// onChange（Sendable なクロージャ）から書き込むための箱
private final class Changed: Sendable {
    let value = Mutex(false)
}
