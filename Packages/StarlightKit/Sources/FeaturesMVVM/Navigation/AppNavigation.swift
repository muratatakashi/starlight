import Domain
import Observation

/// 画面遷移の状態。一覧で選んだリポジトリと、詳細カラムに積んだリポジトリ（似ているリポジトリから開いたもの）を持つ
///
/// iPhone では `NavigationSplitView` が畳まれて一覧 → 詳細 → 似ているリポジトリの詳細と積み、
/// iPad では一覧と詳細が並ぶ。どちらもこの 1 つの状態で扱う
@Observable
public final class AppNavigation {
    /// 一覧で選んだリポジトリ。別のリポジトリを選んだら、詳細カラムに積んだリポジトリは空にする
    public var selectedID: GitRepoID? {
        didSet {
            if oldValue != self.selectedID {
                self.detailPath = []
            }
        }
    }

    /// 詳細カラムに積んだリポジトリ（似ているリポジトリから開いた順）
    public var detailPath: [GitRepoID] = []

    public init() {}
}
