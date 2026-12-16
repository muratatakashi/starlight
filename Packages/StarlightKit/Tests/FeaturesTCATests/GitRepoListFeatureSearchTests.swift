import ComposableArchitecture
import Domain
import Foundation
import Testing

@testable import FeaturesTCA

/// 検索バーからの検索（入力を待つ、前の検索を取り消す、空で既定に戻る、失敗の伝え方）を確かめる
///
/// 時計は `TestClock` に差し替え、待ち時間を進めて確かめる
@Suite struct GitRepoListFeatureSearchTests {
    /// 入力から 0.5 秒待ってから、前後の空白を除いた検索語を一致度順で検索すること
    @Test func searchWaitsBeforeSearching() async {
        let query = SearchQuery(text: "swiftui", sort: .bestMatch)
        let clock = TestClock()
        let store = Self.makeStore(clock: clock) { _ in .fresh }

        await store.send(.binding(.set(\.searchText, "  swiftui "))) {
            $0.searchText = "  swiftui "
        }
        await clock.advance(by: .milliseconds(499))
        await clock.advance(by: .milliseconds(1))
        await store.receive(.searchDelayElapsed(query))
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.lastQuery = query
        }
    }

    /// 待っている間に次の文字が入ったら、前の検索はせず、最後の検索語だけで検索すること
    @Test func typingCancelsPendingSearch() async {
        let query = SearchQuery(text: "ab", sort: .bestMatch)
        let queries = LockIsolated<[SearchQuery]>([])
        let clock = TestClock()
        let store = Self.makeStore(clock: clock) { query in
            queries.withValue { $0.append(query) }
            return .fresh
        }

        await store.send(.binding(.set(\.searchText, "a"))) {
            $0.searchText = "a"
        }
        await clock.advance(by: .milliseconds(300))
        await store.send(.binding(.set(\.searchText, "ab"))) {
            $0.searchText = "ab"
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query))
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.lastQuery = query
        }

        #expect(queries.value == [query])
    }

    /// 通信中の検索を、検索語を消して取り消したとき、取り消しによるエラーはバナーに出さないこと
    ///
    /// 消すと既定の検索に戻るが、最後に検索できた条件と同じなので、新しい検索は走らない
    @Test func cancelledSearchErrorIsIgnored() async {
        let query = SearchQuery(text: "a", sort: .bestMatch)
        let clock = TestClock()
        let store = Self.makeStore(clock: clock) { _ throws(AppError) in
            // 取り消されるまで返さない。取り消されたら、本物と同じく通信のエラーとして投げる
            do {
                try await Task.never()
            } catch {
                throw .network
            }
            return .fresh
        }

        await store.send(.binding(.set(\.searchText, "a"))) {
            $0.searchText = "a"
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query))
        await store.send(.binding(.set(\.searchText, ""))) {
            $0.searchText = ""
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(.default))
    }

    /// 検索語を空（空白だけを含む）にしたら、既定の検索に戻ること
    @Test func emptyTextGoesBackToDefault() async {
        let clock = TestClock()
        var state = GitRepoListFeatureTests.loadedState()
        state.searchText = "a"
        state.lastQuery = SearchQuery(text: "a", sort: .bestMatch)
        let store = Self.makeStore(state: state, clock: clock) { _ in .fresh }

        await store.send(.binding(.set(\.searchText, "  "))) {
            $0.searchText = "  "
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(.default))
        await store.receive(.searchResponse(.default, .success(.fresh))) {
            $0.lastQuery = .default
        }
    }

    /// 最後に検索できた条件と同じなら、検索し直さないこと（空白の違いだけのとき）
    ///
    /// 検索のエンドポイントは呼ばれると失敗を記録する
    @Test func sameQueryIsNotSearchedAgain() async {
        let query = SearchQuery(text: "a", sort: .bestMatch)
        let clock = TestClock()
        var state = GitRepoListFeatureTests.loadedState()
        state.searchText = "a"
        state.lastQuery = query
        let store = Self.makeStore(state: state, clock: clock) { _ in
            Issue.record("同じ条件で検索し直した")
            return .fresh
        }

        await store.send(.binding(.set(\.searchText, "a "))) {
            $0.searchText = "a "
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query))
    }

    /// 検索に失敗したら（レート制限など）、今の一覧を出したままバナーで伝えること
    @Test func searchFailureKeepsListAndShowsBanner() async {
        let resetAt = Date(timeIntervalSince1970: 1_800_000_000)
        let query = SearchQuery(text: "a", sort: .bestMatch)
        let clock = TestClock()
        let store = Self.makeStore(clock: clock) { _ throws(AppError) in throw .rateLimited(resetAt: resetAt) }

        await store.send(.binding(.set(\.searchText, "a"))) {
            $0.searchText = "a"
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query))
        await store.receive(.searchResponse(query, .failure(.rateLimited(resetAt: resetAt)))) {
            $0.bannerError = .rateLimited(resetAt: resetAt)
        }

        #expect(store.state.phase == .loaded)
        #expect(store.state.gitRepos.map(\.id) == [GitRepoID(1)])
    }

    /// 検索に失敗したあとでも、次の検索に成功したらバナーを消すこと
    @Test func searchSuccessHidesBanner() async {
        let query = SearchQuery(text: "ab", sort: .bestMatch)
        let clock = TestClock()
        var state = GitRepoListFeatureTests.loadedState()
        state.bannerError = .network
        let store = Self.makeStore(state: state, clock: clock) { _ in .fresh }

        await store.send(.binding(.set(\.searchText, "ab"))) {
            $0.searchText = "ab"
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query))
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.lastQuery = query
            $0.bannerError = nil
        }
    }

    /// エラー画面から検索したら、読み込み中を経て結果を出すこと
    @Test func searchFromErrorScreenGoesThroughLoading() async {
        let query = SearchQuery(text: "a", sort: .bestMatch)
        let clock = TestClock()
        var state = GitRepoListFeature.State()
        state.phase = .failed(.network)
        let store = Self.makeStore(state: state, clock: clock) { _ in .fresh }

        await store.send(.binding(.set(\.searchText, "a"))) {
            $0.searchText = "a"
        }
        await clock.advance(by: .milliseconds(500))
        await store.receive(.searchDelayElapsed(query)) {
            $0.phase = .loading
        }
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.phase = .loaded
            $0.lastQuery = query
        }
    }

    /// プル更新は待っている検索を取り消し、すぐに検索バーの検索語で検索すること
    @Test func refreshCancelsPendingSearch() async {
        let query = SearchQuery(text: "a", sort: .bestMatch)
        let queries = LockIsolated<[SearchQuery]>([])
        let clock = TestClock()
        let store = Self.makeStore(clock: clock) { query in
            queries.withValue { $0.append(query) }
            return .fresh
        }

        await store.send(.binding(.set(\.searchText, "a"))) {
            $0.searchText = "a"
        }
        await clock.advance(by: .milliseconds(300))
        await store.send(.refreshRequested)
        await store.receive(.searchResponse(query, .success(.fresh))) {
            $0.lastQuery = query
        }
        await clock.advance(by: .milliseconds(500))

        #expect(queries.value == [query])
    }

    /// 時計と検索を差し替えた Store を作る。State の既定は、既定の検索の結果を表示している状態
    static func makeStore(
        state: GitRepoListFeature.State = GitRepoListFeatureTests.loadedState(),
        clock: TestClock<Duration>,
        search: @escaping @Sendable (SearchQuery) async throws(AppError) -> SearchOutcome
    ) -> TestStoreOf<GitRepoListFeature> {
        TestStore(initialState: state) {
            GitRepoListFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.gitRepoClient.search = search
        }
    }
}
