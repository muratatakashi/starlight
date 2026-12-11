#if DEBUG
    import Domain
    import Foundation
    import Observation

    /// プレビュー用の Repository。`scenario` に応じて、一覧の各状態を再現する
    @Observable
    final class PreviewGitRepoRepository: GitRepoRepository {
        enum Scenario {
            /// 取得できる
            case fresh
            /// 取得できるが 0 件
            case empty
            /// 取得に失敗し、キャッシュを表示する
            case cached(reason: AppError)
            /// 取得もキャッシュもできない
            case failed(AppError)
            /// 読み込みが終わらない
            case loadingForever
        }

        fileprivate(set) var gitRepos: [GitRepo] = []
        @ObservationIgnored private let _scenario: Scenario

        init(scenario: Scenario = .fresh) {
            self._scenario = scenario
        }

        func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome {
            switch self._scenario {
            case .fresh:
                self.gitRepos = Self.samples
                return .fresh
            case .empty:
                self.gitRepos = []
                return .fresh
            case .cached(let reason):
                self.gitRepos = Self.samples
                return .cached(reason: reason)
            case .failed(let error):
                throw error
            case .loadingForever:
                try? await Task.sleep(for: .seconds(3_600))
                throw .network
            }
        }

        func refresh() async throws(AppError) -> SearchOutcome {
            try await self.search(.default)
        }

        func gitRepo(id: GitRepoID) -> GitRepo? {
            self.gitRepos.first { $0.id == id }
        }

        func reloadStarStates() {}

        func clearStarStates() {
            self.gitRepos = self.gitRepos.map { gitRepo in
                gitRepo.copy(starCount: gitRepo.starCount - (gitRepo.isStarred ? 1 : 0), isStarred: false)
            }
        }

        func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
            self.gitRepos = self.gitRepos.map { gitRepo in
                guard gitRepo.id == id else {
                    return gitRepo
                }
                let base = gitRepo.starCount - (gitRepo.isStarred ? 1 : 0)
                return gitRepo.copy(starCount: base + (isStarred ? 1 : 0), isStarred: isStarred)
            }
        }

        /// 架空のリポジトリ
        static let samples: [GitRepo] = [
            ("example", "parser", 12_345, true),
            ("example", "network-kit", 1_199, false),
            ("sample-org", "layout-helpers", 3_002, false),
            ("sample-org", "very-long-repository-name-for-layout-check", 1_001, false),
            ("someone", "dotfiles", 1_500, true),
        ]
        .enumerated()
        .map { index, sample in
            GitRepo(
                id: GitRepoID(index + 1),
                fullName: "\(sample.0)/\(sample.1)",
                owner: GitRepoOwner(
                    login: sample.0,
                    avatarURL: URL(string: "https://picsum.photos/seed/\(sample.0)/200/200")!
                ),
                description: "\(sample.1) の説明です。",
                language: "Swift",
                topics: ["swift"],
                forksCount: 10,
                starCount: sample.2,
                isStarred: sample.3
            )
        }
    }

    extension GitRepo {
        fileprivate func copy(starCount: Int, isStarred: Bool) -> GitRepo {
            GitRepo(
                id: self.id,
                fullName: self.fullName,
                owner: self.owner,
                description: self.description,
                language: self.language,
                topics: self.topics,
                forksCount: self.forksCount,
                starCount: starCount,
                isStarred: isStarred
            )
        }
    }
#endif
