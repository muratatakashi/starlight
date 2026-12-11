import Domain
import Observation

/// 詳細の ViewModel
///
/// リポジトリとスター状態は Repository から id で引く（コピーを持たない）。
/// そのため、詳細でスターすると一覧にもそのまま反映され、プル更新後は最新のデータになる。
/// スターの付け外しは `ToggleStarUseCase` に任せ、ログインが要るときはログインを求める
@Observable
final class GitRepoDetailViewModel {
    let id: GitRepoID
    /// スターの保存に失敗したときのエラー。アラートを閉じたら nil に戻す
    var alertError: AppError?
    /// スターの切り替えに成功した回数。ハプティクスのきっかけに使う（失敗したときは鳴らさない）
    private(set) var starToggleCount = 0
    /// ログインを求めた回数。画面はこれが増えたらログインのシートを出す
    private(set) var signInRequestCount = 0

    @ObservationIgnored private let _repository: any GitRepoRepository
    @ObservationIgnored private let _toggleStar: any ToggleStarUseCase
    @ObservationIgnored private let _recommender: GitRepoRecommender

    init(
        id: GitRepoID,
        repository: any GitRepoRepository,
        toggleStar: any ToggleStarUseCase,
        recommender: GitRepoRecommender = GitRepoRecommender()
    ) {
        self.id = id
        self._repository = repository
        self._toggleStar = toggleStar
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

    /// スターを付け外しする。リポジトリが見つからなければ何もしない。
    /// ログインしていない、またはトークンが無効になったときは、アラートではなくログインを求める
    func toggleStar() async {
        guard let gitRepo = self.gitRepo else {
            return
        }
        do {
            try await self._toggleStar.setStarred(!gitRepo.isStarred, id: self.id)
            self.starToggleCount += 1
        } catch .unauthorized {
            self.signInRequestCount += 1
        } catch {
            self.alertError = error
        }
    }
}
