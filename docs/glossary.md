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

## 型の名前の付け方

型の名前の終わりの言葉で、役割を表す。上の行ほど画面に近く、下の行ほど外の世界（サーバー・OS）に近い。

| 終わりの言葉 | 役割 | 見分けるところ | コードでの名前 |
| --- | --- | --- | --- |
| Repository | データの本家（Single Source of Truth）。画面から見える入口で、DataSource や Store を組み合わせ、自分の操作の状態も混ぜる | 画面がそこだけを見れば足りる | `GitRepoRepository`、`AuthRepository` |
| Service | データではなく、操作のまとまり。Domain から使う通信の窓口を、やることの単位で表す | 中心が名詞（データ）ではなく動詞（やること） | `DeviceFlowService` |
| DataSource | 1 種類のデータの取り出し口。Repository の下に置き、取り出し元ごとに差し替える | 「どこから取るか」を表す。Remote・Fixture などの前置きを付ける | `SearchRemoteDataSource`、`UserRemoteDataSource`、`FixtureSearchRemoteDataSource` |
| Store | 端末に保存し、あとで読み出す場所 | 保存・読み込み・削除の形で、中身を持ち続ける | `StarStore`、`LocalStarStore`、`TokenStore`、`KeychainTokenStore` |
| Client | 外の相手（HTTP の API・OS の API）とのやりとりを薄く包む窓口。業務の意味は持たない | リクエストの組み立て、ヘッダ、ステータスコードやエラーの変換だけを知っている | `GitHubAPIClient`、`DeviceFlowClient`、`KeychainClient` |

- 迷ったら、上の表の下から順に当てはまるかを見る（外の相手を包むだけなら Client、持ち続けるなら Store、取り出し元なら DataSource、データの本家なら Repository）
- Service は何でも入れられる言葉なので、ほかに当てはまらないときだけ使う
- プロトコルと実装で終わりの言葉が違うことがある。`DeviceFlowService`（Domain のプロトコル。ログインの操作として見た名前）を、`DeviceFlowClient`（Data の実装。GitHub とのやりとりとして見た名前）が実装している
- 実装の前置きで、何を使うかを表す：`Live`（ふだん使う本物）、`Local`（端末）、`Keychain`、`GitHub`、`Fixture`（UI テスト用の決まった応答）、`Stub`・`InMemory`（テスト用）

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
