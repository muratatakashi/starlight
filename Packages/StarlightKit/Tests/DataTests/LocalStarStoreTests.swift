import Domain
import SwiftData
import Testing

@testable import Data

/// 端末へのスター状態の保存（SwiftData）を確かめる
struct LocalStarStoreTests {
    private func _makeStore() throws -> LocalStarStore {
        LocalStarStore(container: try LocalStarStore.makeContainer(isStoredInMemoryOnly: true))
    }

    /// まだ何も保存していないときは、空を返すこと
    @Test func loadsNothingInitially() throws {
        let store = try self._makeStore()

        #expect(try store.loadAll().isEmpty)
    }

    /// 保存したスター状態を、リポジトリごとに読めること
    @Test func savesAndLoads() throws {
        let store = try self._makeStore()

        try store.save(isStarred: true, for: GitRepoID(1))
        try store.save(isStarred: false, for: GitRepoID(2))

        #expect(try store.loadAll() == [GitRepoID(1): true, GitRepoID(2): false])
    }

    /// 同じリポジトリをもう一度保存すると、追加ではなく上書きすること
    @Test func overwritesTheSameGitRepo() throws {
        let container = try LocalStarStore.makeContainer(isStoredInMemoryOnly: true)
        let store = LocalStarStore(container: container)

        try store.save(isStarred: true, for: GitRepoID(1))
        try store.save(isStarred: false, for: GitRepoID(1))

        #expect(try store.loadAll() == [GitRepoID(1): false])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<StarRecord>()) == 1)
    }

    /// アプリを起動し直しても（同じ保存先を使う別のインスタンスからでも）読めること
    @Test func persistsAcrossStoresSharingAContainer() throws {
        let container = try LocalStarStore.makeContainer(isStoredInMemoryOnly: true)
        try LocalStarStore(container: container).save(isStarred: true, for: GitRepoID(3))

        #expect(try LocalStarStore(container: container).loadAll() == [GitRepoID(3): true])
    }

    /// 端末への保存先を作れないときは、メモリ上の保存先で続けること
    @Test func fallsBackToMemoryWhenDiskStoreFails() throws {
        struct DiskUnavailable: Error {}
        var requested: [Bool] = []

        let store = try LocalStarStore.make { isStoredInMemoryOnly in
            requested.append(isStoredInMemoryOnly)
            if !isStoredInMemoryOnly {
                throw DiskUnavailable()
            }
            return try LocalStarStore.makeContainer(isStoredInMemoryOnly: true)
        }
        try store.save(isStarred: true, for: GitRepoID(1))

        #expect(requested == [false, true])
        #expect(try store.loadAll() == [GitRepoID(1): true])
    }

    /// 端末への保存先を作れるときは、それを使うこと
    @Test func usesDiskStoreWhenAvailable() throws {
        var requested: [Bool] = []

        _ = try LocalStarStore.make { isStoredInMemoryOnly in
            requested.append(isStoredInMemoryOnly)
            return try LocalStarStore.makeContainer(isStoredInMemoryOnly: true)
        }

        #expect(requested == [false])
    }
}

/// 端末の保存先を、Repository から使う形（`StarStore`）で確かめる
struct LocalStarStoreConformanceTests {
    /// 端末に保存したスター状態は、GitHub のスター数に含まれていないこと（段階 1 の数え方）
    @Test func statesAreNotCountedInStarCount() throws {
        let store = LocalStarStore(container: try LocalStarStore.makeContainer(isStoredInMemoryOnly: true))

        #expect(!store.isCountedInStarCount)
    }

    /// Repository から保存したスター状態を、Repository から読めること
    @Test func savesAndLoadsThroughStarStore() async throws {
        let store = LocalStarStore(container: try LocalStarStore.makeContainer(isStoredInMemoryOnly: true))

        try await store.save(isStarred: true, id: GitRepoID(1), fullName: "example/repo1")

        #expect(await store.loadStates(for: [GitRepoID(1): "example/repo1"]) == [GitRepoID(1): true])
    }
}
