import Data
import Domain
import FeaturesMVVM
import Foundation

/// アプリの依存を組み立てる場所。どの実装を使うかは、ここだけで決める
@MainActor
struct CompositionRoot {
    let repository: any GitRepoRepository
    let navigation: AppNavigation

    /// 起動引数 `-UITest` があれば、アプリに入れた JSON を返し、スターをメモリ上だけに保存する。
    /// UI テストがネットワークや前回の状態に左右されないようにするため
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> CompositionRoot {
        let repository: any GitRepoRepository
        if arguments.contains("-UITest") {
            repository = GitRepoRepositoryFactory.uiTest(fixture: Self._loadFixture())
        } else {
            repository = GitRepoRepositoryFactory.live()
        }
        return CompositionRoot(repository: repository, navigation: AppNavigation())
    }

    private static func _loadFixture() -> Data {
        guard
            let url = Bundle.main.url(forResource: "search", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else {
            preconditionFailure("UI テスト用の search.json がアプリに入っていません")
        }
        return data
    }
}
