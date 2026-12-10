import Domain
import Testing

@testable import FeaturesMVVM

/// 画面遷移の状態（一覧で選んだリポジトリと、詳細の中で積んだ似ているリポジトリ）を確かめる
@Suite struct AppNavigationTests {
    /// 起動直後は、リポジトリを選んでおらず、詳細にも何も積んでいないこと
    @Test func startsWithNothingSelected() {
        let navigation = AppNavigation()

        #expect(navigation.selectedID == nil)
        #expect(navigation.detailPath.isEmpty)
    }

    /// 一覧で別のリポジトリを選んだら、前のリポジトリの詳細で積んだリポジトリを捨てること
    @Test func selectingAnotherGitRepoClearsDetailPath() {
        let navigation = AppNavigation()
        navigation.selectedID = GitRepoID(1)
        navigation.detailPath = [GitRepoID(2), GitRepoID(3)]

        navigation.selectedID = GitRepoID(4)

        #expect(navigation.detailPath.isEmpty)
    }

    /// 選んでいたリポジトリを外したら、詳細で積んだリポジトリも捨てること
    @Test func clearingSelectionClearsDetailPath() {
        let navigation = AppNavigation()
        navigation.selectedID = GitRepoID(1)
        navigation.detailPath = [GitRepoID(2)]

        navigation.selectedID = nil

        #expect(navigation.detailPath.isEmpty)
    }

    /// 同じリポジトリを選び直しても、詳細で積んだリポジトリはそのままにすること
    @Test func selectingSameGitRepoKeepsDetailPath() {
        let navigation = AppNavigation()
        navigation.selectedID = GitRepoID(1)
        navigation.detailPath = [GitRepoID(2)]

        navigation.selectedID = GitRepoID(1)

        #expect(navigation.detailPath == [GitRepoID(2)])
    }
}
