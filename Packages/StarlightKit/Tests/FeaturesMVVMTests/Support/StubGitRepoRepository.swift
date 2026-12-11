import Domain
import Foundation
import Observation

/// テスト用の Repository。`search(_:)` の結果を順番に返す
@Observable
final class StubGitRepoRepository: GitRepoRepository {
    var gitRepos: [GitRepo]

    /// `search(_:)` が順番に返す結果。空なら `.fresh` を返す
    @ObservationIgnored var searchResults: [Result<SearchOutcome, AppError>] = []
    /// `search(_:)` が成功したとき（`.fresh` / `.cached`）に `gitRepos` に入れる値
    @ObservationIgnored var gitReposAfterSearch: [GitRepo]
    /// `search(_:)` の中で、結果を返す前に呼ぶ。検索中の状態を確かめるのに使う
    @ObservationIgnored var onSearch: (() -> Void)?
    /// この回数分の `search(_:)` は、取り消されるまで返さない。取り消されたら、URLSession の取り消しと同じく `.network` を投げる
    @ObservationIgnored var blockingSearchCount = 0
    /// nil でなければ、`setStarred(_:id:)` はこのエラーを投げ、スター状態を変えない
    @ObservationIgnored var setStarredError: AppError?
    /// `search(_:)` に渡された条件（呼ばれた順）
    @ObservationIgnored private(set) var receivedQueries: [SearchQuery] = []

    init(gitRepos: [GitRepo] = [], gitReposAfterSearch: [GitRepo] = [makeGitRepo(id: 1)]) {
        self.gitRepos = gitRepos
        self.gitReposAfterSearch = gitReposAfterSearch
    }

    func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome {
        self.receivedQueries.append(query)
        self.onSearch?()
        if 0 < self.blockingSearchCount {
            self.blockingSearchCount -= 1
            try? await Task.sleep(for: .seconds(3_600))
            throw .network
        }
        let result = self.searchResults.isEmpty ? .success(.fresh) : self.searchResults.removeFirst()
        switch result {
        case .success(let outcome):
            self.gitRepos = self.gitReposAfterSearch
            return outcome
        case .failure(let error):
            throw error
        }
    }

    func refresh() async throws(AppError) -> SearchOutcome {
        try await self.search(self.receivedQueries.last ?? .default)
    }

    func gitRepo(id: GitRepoID) -> GitRepo? {
        self.gitRepos.first { $0.id == id }
    }

    /// 本物と同じく、スター状態と数を変える
    func reloadStarStates() {}

    /// ログアウトしたときと同じく、すべてスターなしにする
    func clearStarStates() {
        self.gitRepos = self.gitRepos.map { gitRepo in
            makeGitRepo(
                id: gitRepo.id.rawValue,
                starCount: gitRepo.starCount - (gitRepo.isStarred ? 1 : 0),
                isStarred: false
            )
        }
    }

    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
        if let error = self.setStarredError {
            throw error
        }
        guard let index = self.gitRepos.firstIndex(where: { $0.id == id }) else {
            throw .notFound
        }
        let current = self.gitRepos[index]
        let base = current.starCount - (current.isStarred ? 1 : 0)
        self.gitRepos[index] = makeGitRepo(
            id: current.id.rawValue,
            starCount: base + (isStarred ? 1 : 0),
            isStarred: isStarred
        )
    }
}
