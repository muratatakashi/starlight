# 用語集

コードとドキュメントで使う言葉をそろえるための一覧。同じものを別の名前で呼ばない。

## リポジトリまわり

| 用語 | 意味 | コードでの名前 |
| --- | --- | --- |
| GitRepo | GitHub のリポジトリ 1 件。設計パターンの Repository と区別するため、GitHub のリポジトリはこう呼ぶ（[ADR 0009](adr/0009-naming-gitrepo.md)） | `GitRepo`、`GitRepoID`、`GitRepoOwner` |
| Repository | データの取得と保存をまとめて引き受ける層（設計パターンの Repository）。GitHub のリポジトリのことではない | `GitRepoRepository`、`AuthRepository` |
| 持ち主（owner） | リポジトリを持っているユーザーまたは組織。`fullName` の `/` の前の部分 | `GitRepoOwner` |
| 既定の検索 | 起動直後に出す検索。`language:swift stars:>1000` をスターの多い順。キャッシュするのはこの検索の結果だけ（[ADR 0008](adr/0008-initial-list-cache-and-rate-limit.md)） | `SearchQuery.default` |
| 似ているリポジトリ | 詳細画面に出す、対象に似たリポジトリ 2 件。トピックの重なり → 言語 → スター数 → id で選ぶ（[ADR 0007](adr/0007-recommendation-algorithm.md)） | `GitRepoRecommender` |
| トピックの重なり | 2 つのリポジトリのトピックの Jaccard 係数（共通のトピック数 ÷ どちらかにあるトピック数）。両方ともトピックがなければ 0 | `TopicOverlap`（`GitRepoRecommender` の中） |

## スター

| 用語 | 意味 | コードでの名前 |
| --- | --- | --- |
| スター状態 | 自分がそのリポジトリにスターを付けているかどうか。自分の操作を反映した今の値 | `GitRepo.isStarred` |
| GitHub 上のスター状態 | スター数を取得した時点で、自分がスターを付けていたかどうか | `StarCount.resolve` の `serverIsStarred` |
| スター数の土台 | GitHub の `stargazers_count` から、自分のスターの分を引いた数。`stargazers_count` は自分のスターを含む数とみなす（[ADR 0006](adr/0006-star-state-per-repo.md)） | `StarCount.resolve` の中の `base` |
| 表示するスター数 | 土台 +（今スター中なら 1）。負にはならない | `StarCount.resolve`、`GitRepo.starCount` |

## 段階

スターの保存先を、端末から GitHub の API へ 2 段階で移す（[ADR 0004](adr/0004-staged-star-migration.md)）。

| 用語 | 意味 |
| --- | --- |
| 段階 1 | スターを端末だけに保存する（SwiftData）。GitHub には送らない |
| 段階 2 | スターを GitHub の API で付け外しする。ログインが要る。`GitRepoRepository` の実装を差し替えて移る |

## エラーと結果

| 用語 | 意味 | コードでの名前 |
| --- | --- | --- |
| キャッシュ表示 | 検索に失敗したとき、前に保存した既定の検索の結果を出している状態 | `SearchOutcome.cached(reason:)` |
| レート制限 | GitHub の API の回数制限。当たったら、使えるようになる時刻を出す | `AppError.rateLimited(resetAt:)` |
