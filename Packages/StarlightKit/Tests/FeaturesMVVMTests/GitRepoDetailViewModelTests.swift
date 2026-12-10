import Domain
import Testing

@testable import FeaturesMVVM

/// 詳細の ViewModel（リポジトリの取り出し、似ているリポジトリ、スターのトグルとエラー）を確かめる
@Suite struct GitRepoDetailViewModelTests {
    private func _makeRepository() -> StubGitRepoRepository {
        StubGitRepoRepository(gitRepos: (1...5).map { makeGitRepo(id: $0, starCount: 10) })
    }

    /// id で表示するリポジトリを取り出せること
    @Test func findsGitRepoByID() {
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(3), repository: self._makeRepository())

        #expect(viewModel.gitRepo?.id == GitRepoID(3))
    }

    /// リポジトリが見つからないときは、リポジトリも似ているリポジトリもないこと（「見つかりませんでした」を出す）
    @Test func gitRepoIsNilWhenNotFound() {
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(99), repository: self._makeRepository())

        #expect(viewModel.gitRepo == nil)
        #expect(viewModel.similarGitRepos.isEmpty)
    }

    /// 似ているリポジトリは、選定アルゴリズムで選んだ、ほかのリポジトリ 2 件であること
    @Test func similarGitReposComeFromRecommender() {
        let repository = self._makeRepository()
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(3), repository: repository)

        let expected = GitRepoRecommender().recommend(for: repository.gitRepos[2], in: repository.gitRepos)
        #expect(viewModel.similarGitRepos.count == 2)
        #expect(viewModel.similarGitRepos.map(\.id) == expected.map(\.id))
        #expect(viewModel.similarGitRepos.allSatisfy { $0.id != GitRepoID(3) })
    }

    /// スターボタンで、スター状態と数がトグルすること
    @Test func togglingStarChangesStateAndCount() async {
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(1), repository: self._makeRepository())

        await viewModel.toggleStar()

        #expect(viewModel.gitRepo?.isStarred == true)
        #expect(viewModel.gitRepo?.starCount == 11)
        #expect(viewModel.alertError == nil)

        await viewModel.toggleStar()

        #expect(viewModel.gitRepo?.isStarred == false)
        #expect(viewModel.gitRepo?.starCount == 10)
    }

    /// スターのトグルに成功するたびに、ハプティクス用の回数が増えること
    @Test func successfulToggleCountsUpForHaptics() async {
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(1), repository: self._makeRepository())

        await viewModel.toggleStar()
        await viewModel.toggleStar()

        #expect(viewModel.starToggleCount == 2)
    }

    /// スターを保存できなかったときは、アラートを出し、スター状態は変えないこと（ハプティクスも鳴らさない）
    @Test func saveFailureSetsAlertErrorAndKeepsState() async {
        let repository = self._makeRepository()
        repository.setStarredError = .persistence
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(1), repository: repository)

        await viewModel.toggleStar()

        #expect(viewModel.alertError == .persistence)
        #expect(viewModel.gitRepo?.isStarred == false)
        #expect(viewModel.starToggleCount == 0)
    }

    /// リポジトリが見つからないときにスターを押しても、何もしないこと
    @Test func togglingStarDoesNothingWhenNotFound() async {
        let viewModel = GitRepoDetailViewModel(id: GitRepoID(99), repository: self._makeRepository())

        await viewModel.toggleStar()

        #expect(viewModel.alertError == nil)
        #expect(viewModel.starToggleCount == 0)
    }
}
