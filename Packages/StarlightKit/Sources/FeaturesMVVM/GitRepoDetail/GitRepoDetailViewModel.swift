import Domain
import Observation

/// 詳細の ViewModel
///
/// リポジトリとスター状態は Repository から id で引く（コピーを持たない）。
/// そのため、詳細でスターすると一覧にもそのまま反映され、プル更新後は最新のデータになる
@Observable
final class GitRepoDetailViewModel {
    let id: GitRepoID
    /// スターの保存に失敗したときのエラー。アラートを閉じたら nil に戻す
    var alertError: AppError?
    /// スターの切り替えに成功した回数。ハプティクスのきっかけに使う（失敗したときは鳴らさない）
    private(set) var starToggleCount = 0

    @ObservationIgnored private let _repository: any GitRepoRepository
    @ObservationIgnored private let _recommender: GitRepoRecommender

    init(id: GitRepoID, repository: any GitRepoRepository, recommender: GitRepoRecommender = GitRepoRecommender()) {
        self.id = id
        self._repository = repository
        self._recommender = recommender
    }

    /// 表示するリポジトリ。見つからなければ nil（プル更新や検索で一覧から消えた場合など）
    var gitRepo: GitRepo? {
        self._repository.gitRepo(id: self.id)
    }

    /// 似ているリポジトリ（2 件）。今出している一覧の中から選ぶ
    var similarGitRepos: [GitRepo] {
        guard let gitRepo = self.gitRepo else {
            return []
        }
        return self._recommender.recommend(for: gitRepo, in: self._repository.gitRepos)
    }

    /// スターを付け外しする。リポジトリが見つからなければ何もしない
    func toggleStar() async {
        guard let gitRepo = self.gitRepo else {
            return
        }
        do {
            try await self._repository.setStarred(!gitRepo.isStarred, id: self.id)
            self.starToggleCount += 1
        } catch {
            self.alertError = error
        }
    }
}
