import Observation

/// 今出しているリポジトリと、そのスター状態の Single Source of Truth（ADR 0002）。
///
/// - 実装は `@Observable` なクラスにする。プロトコル越しに `gitRepos` を読んでも Observation の追跡が効く
/// - 「読み込み中」「エラー表示中」といった画面の状態は持たない（ViewModel が持つ）
/// - スターの保存先は実装で決める。段階 1 は端末だけ、段階 2 は GitHub の API（ADR 0004）
@MainActor
public protocol GitRepoRepository: AnyObject, Observable {
    /// 最後に検索した結果。API が返した順のまま。スター数とスター状態は自分の操作を反映した値
    var gitRepos: [GitRepo] { get }

    /// 検索して `gitRepos` を置き換える。既定の検索なら、取得に失敗してもキャッシュがあれば
    /// `.cached` を返し、キャッシュも無ければエラーを投げる（ADR 0008）
    func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome

    /// 最後に検索した条件で検索し直す（プル更新）。まだ検索していなければ既定の検索をする
    func refresh() async throws(AppError) -> SearchOutcome

    /// id でリポジトリを探す。見つからなければ nil
    func gitRepo(id: GitRepoID) -> GitRepo?

    /// スターを付ける（`true`）・外す（`false`）。先に表示を変え、保存に失敗したら元に戻してエラーを投げる
    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError)

    /// 出しているリポジトリのスター状態を、保存先から読み直す。読み終わるのは待たない（ログインしたとき）
    func reloadStarStates()

    /// スター状態をすべて消し、スターなしとして出す。読み込み中の結果も使わない（ログアウトしたとき）
    func clearStarStates()
}

/// `search(_:)` と `refresh()` の結果
nonisolated public enum SearchOutcome: Sendable, Equatable {
    /// ネットワークから取得できた
    case fresh
    /// 取得に失敗し、キャッシュを表示している。`reason` は取得に失敗した理由
    case cached(reason: AppError)
}
