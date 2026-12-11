import Domain
import Foundation

/// `GitRepoRepository` を作る入口。Data の外に見せるのはこの型だけ
public enum GitRepoRepositoryFactory {
    /// ふだん使う組み立て（段階 2）。GitHub で検索し、スターは GitHub に保存する（ADR 0004）
    /// - Parameter authRepository: スター状態の確認と付け外しに使うログインの状態
    public static func live(authRepository: any AuthRepository) -> any GitRepoRepository {
        LiveGitRepoRepository(
            remote: GitHubSearchRemoteDataSource(),
            cache: SearchResponseCache(),
            starStore: GitHubStarStore(
                checker: StarStatusChecker(remote: GitHubStarStatusRemoteDataSource(), authRepository: authRepository),
                service: GitHubStarService(),
                authRepository: authRepository
            ),
            authRepository: authRepository
        )
    }

    /// UI テスト用。ネットワークに出ずに、検索の条件によらず `fixture` を返す。
    /// スターはメモリ上だけに保存し、キャッシュも毎回別の一時ディレクトリにするので、起動のたびに同じ状態から始まる
    public static func uiTest(fixture: Data) -> any GitRepoRepository {
        let starStore: LocalStarStore
        do {
            starStore = LocalStarStore(container: try LocalStarStore.makeContainer(isStoredInMemoryOnly: true))
        } catch {
            preconditionFailure("スターの保存先を作れませんでした: \(error)")
        }
        return LiveGitRepoRepository(
            remote: FixtureSearchRemoteDataSource(data: fixture),
            cache: SearchResponseCache(
                directory: FileManager.default.temporaryDirectory
                    .appending(path: "UITest-\(UUID().uuidString)", directoryHint: .isDirectory)
            ),
            starStore: starStore
        )
    }
}

/// 決まった応答を返す検索の取得元（UI テスト用）
final class FixtureSearchRemoteDataSource: SearchRemoteDataSource {
    private let _data: Data

    init(data: Data) {
        self._data = data
    }

    func search(_ query: SearchQuery) async throws(AppError) -> Data {
        self._data
    }
}
