import ComposableArchitecture
import Domain
import Testing

@testable import FeaturesTCA

/// アプリ全体の Reducer（起動時のログインの復元、一覧での選択と詳細カラムの遷移）を確かめる
@Suite struct AppFeatureTests {
    /// 起動の Action で、起動済みの状態になり、ログインを復元すること
    @Test func launchedRestoresSignIn() async {
        let restoreCount = LockIsolated(0)
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.authClient.restore = { restoreCount.withValue { $0 += 1 } }
        }

        await store.send(.launched) {
            $0.hasLaunched = true
        }

        #expect(restoreCount.value == 1)
    }

    /// 起動の Action が 2 回来ても、ログインの復元は 1 回だけにすること（画面が出直したとき）
    ///
    /// 復元のエンドポイントは差し替えていないので、2 回目で呼ぶとテストが失敗する
    @Test func launchedTwiceRestoresOnce() async {
        var state = AppFeature.State()
        state.hasLaunched = true
        let store = TestStore(initialState: state) {
            AppFeature()
        }

        await store.send(.launched)
    }

    /// 一覧でリポジトリを選ぶと、詳細カラムにその詳細を出すこと
    @Test func selectingGitRepoShowsDetail() async {
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        }

        await store.send(.gitRepoSelected(GitRepoID(1))) {
            $0.detail = GitRepoDetailFeature.State(id: GitRepoID(1))
        }
        #expect(store.state.selectedID == GitRepoID(1))
    }

    /// 別のリポジトリを選んだら、詳細カラムに積んだ詳細を空にすること
    @Test func selectingAnotherGitRepoClearsPath() async {
        var state = AppFeature.State()
        state.detail = GitRepoDetailFeature.State(id: GitRepoID(1))
        state.path.append(GitRepoDetailFeature.State(id: GitRepoID(2)))
        let store = TestStore(initialState: state) {
            AppFeature()
        }

        await store.send(.gitRepoSelected(GitRepoID(3))) {
            $0.detail = GitRepoDetailFeature.State(id: GitRepoID(3))
            $0.path = StackState()
        }
    }

    /// 同じリポジトリを選び直しても、詳細カラムに積んだ詳細は残すこと
    @Test func selectingSameGitRepoKeepsPath() async {
        var state = AppFeature.State()
        state.detail = GitRepoDetailFeature.State(id: GitRepoID(1))
        state.path.append(GitRepoDetailFeature.State(id: GitRepoID(2)))
        let store = TestStore(initialState: state) {
            AppFeature()
        }

        await store.send(.gitRepoSelected(GitRepoID(1)))
    }

    /// 選択を外したら（iPhone で一覧に戻ったとき）、詳細を閉じて、積んだ詳細も空にすること
    @Test func deselectingClosesDetail() async {
        var state = AppFeature.State()
        state.detail = GitRepoDetailFeature.State(id: GitRepoID(1))
        state.path.append(GitRepoDetailFeature.State(id: GitRepoID(2)))
        let store = TestStore(initialState: state) {
            AppFeature()
        }

        await store.send(.gitRepoSelected(nil)) {
            $0.detail = nil
            $0.path = StackState()
        }
        #expect(store.state.selectedID == nil)
    }
}
