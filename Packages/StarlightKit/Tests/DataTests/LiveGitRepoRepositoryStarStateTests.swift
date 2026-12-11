import Domain
import Foundation
import Testing

@testable import Data

/// Repository のスター状態の読み込み（検索のあとの読み込み、GitHub 上のスター状態の数え方、取り直し、消去）を確かめる。
/// 保存先は Stub で置き換える
struct LiveGitRepoRepositoryStarStateTests {
    private func _makeRepository(
        ids: [Int] = [1, 2],
        starCount: Int = 10,
        starStore: StubStarStore,
        searchCount: Int = 1
    ) -> LiveGitRepoRepository {
        let data = SearchJSON.data(ids.map { SearchJSON.Item(id: $0, starCount: starCount) })
        return LiveGitRepoRepository(
            remote: StubSearchRemoteDataSource(Array(repeating: .success(data), count: searchCount)),
            cache: makeTemporaryCache(),
            starStore: starStore
        )
    }

    /// 検索のあとに、出したリポジトリの id と `owner/repo` を渡してスター状態を読むこと
    @Test func loadsStarStatesForSearchedGitRepos() async throws {
        let starStore = StubStarStore()
        let repository = self._makeRepository(starStore: starStore)

        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value

        #expect(starStore.receivedTargets == [[GitRepoID(1): "example/repo1", GitRepoID(2): "example/repo2"]])
    }

    /// GitHub から読んだスター状態は、スター数に含まれているものとして数えること（ADR 0006）。
    /// 外すと 1 減り、保存先に `owner/repo` を渡すこと
    @Test func countsStatesFromGitHubInStarCount() async throws {
        let starStore = StubStarStore([GitRepoID(1): true], isCountedInStarCount: true)
        let repository = self._makeRepository(starStore: starStore)
        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)

        try await repository.setStarred(false, id: GitRepoID(1))

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 9)
        #expect(starStore.savedFullNames == ["example/repo1"])
    }

    /// 取り直すと、保存先の今の状態を出すこと（ほかの端末やブラウザで付け外ししたスターも反映する）
    @Test func reloadReflectsCurrentStoreState() async throws {
        let starStore = StubStarStore([GitRepoID(1): true], isCountedInStarCount: true)
        let repository = self._makeRepository(starStore: starStore)
        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value
        try await repository.setStarred(false, id: GitRepoID(1))

        starStore.saved[GitRepoID(1)] = true
        repository.reloadStarStates()
        await repository.pendingStarStates?.value

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == true)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
    }

    /// 消すと、すべてスターなしになり、スター数は GitHub の数のままになること（ログアウトしたとき）
    @Test func clearRemovesAllStarStates() async throws {
        let starStore = StubStarStore([GitRepoID(1): true], isCountedInStarCount: true)
        let repository = self._makeRepository(starStore: starStore)
        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value

        repository.clearStarStates()

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
    }

    /// 消す前に始まった読み込みの結果は、あとから届いても使わないこと（ログアウトした人のスターを出し直さない）
    @Test func discardsLoadStartedBeforeClear() async throws {
        let starStore = StubStarStore([GitRepoID(1): true], isCountedInStarCount: true)
        starStore.loadYieldCount = 10
        let repository = self._makeRepository(starStore: starStore)
        _ = try await repository.search(.default)
        let pending = repository.pendingStarStates

        repository.clearStarStates()
        await pending?.value

        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
    }

    /// 保存先のエラーは、そのまま投げること（401 ならログインを促せるように）。表示は元に戻すこと
    @Test func passesSaveErrorAndRollsBack() async throws {
        let starStore = StubStarStore(isCountedInStarCount: true)
        starStore.saveError = .unauthorized
        let repository = self._makeRepository(starStore: starStore)
        _ = try await repository.search(.default)
        await repository.pendingStarStates?.value

        await #expect(throws: AppError.unauthorized) {
            try await repository.setStarred(true, id: GitRepoID(1))
        }
        #expect(repository.gitRepo(id: GitRepoID(1))?.isStarred == false)
        #expect(repository.gitRepo(id: GitRepoID(1))?.starCount == 10)
    }
}
