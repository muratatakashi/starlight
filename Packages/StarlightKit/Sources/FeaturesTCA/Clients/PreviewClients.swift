#if DEBUG
    import ComposableArchitecture
    import Domain
    import Foundation

    /// プレビュー用の値。通信せず、見本のリポジトリで画面を出す
    nonisolated extension GitRepoClient {
        public static let previewValue = Self(
            search: { _ in .fresh },
            refresh: { .fresh },
            gitRepo: { id in Self._sampleGitRepos.first { $0.id == id } },
            reloadStarStates: {},
            gitRepos: { AsyncStream { $0.yield(Self._sampleGitRepos) } }
        )

        private static let _sampleGitRepos: [GitRepo] = [
            Self._sample(id: 1, name: "parser", language: "Swift", topics: ["parser", "swift"], starCount: 5_400),
            Self._sample(
                id: 2,
                name: "layout-kit",
                language: "Swift",
                topics: ["swiftui", "layout"],
                starCount: 4_300
            ),
            Self._sample(id: 3, name: "net-client", language: "Swift", topics: ["networking"], starCount: 3_200),
        ]

        private static func _sample(
            id: Int,
            name: String,
            language: String,
            topics: [String],
            starCount: Int
        ) -> GitRepo {
            GitRepo(
                id: GitRepoID(id),
                fullName: "example/\(name)",
                owner: GitRepoOwner(
                    login: "example",
                    avatarURL: URL(string: "https://picsum.photos/seed/\(id)/200/200")!
                ),
                description: "プレビュー用の架空のリポジトリ",
                language: language,
                topics: topics,
                forksCount: starCount / 10,
                starCount: starCount,
                isStarred: false
            )
        }
    }

    nonisolated extension AuthClient {
        public static let previewValue = Self(
            state: { AsyncStream { $0.yield(.signedOut) } },
            restore: {}
        )
    }
#endif
