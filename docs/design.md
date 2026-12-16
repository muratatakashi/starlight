# 設計書：Starlight

GitHub のリポジトリを検索して、詳細を見たりスターを付けたり外したりできる iOS アプリ。SwiftUI でのレイヤードアーキテクチャを振り返るための学習記録として作る。

- 判断の理由は `docs/adr/` に書く（§10 の一覧）
- 状態: 下書き（実装前）。ADR は書き終えた

## 1. 概要

| 画面 | 内容 |
| --- | --- |
| リポジトリ一覧（起動直後） | 検索結果をリストで出す。各行にオーナーのアバター・リポジトリ名・スター数。自分がスターを付けているかで色を変える。検索バーで検索語を変えられる |
| リポジトリ詳細 | 名前・オーナー・トピック（複数）・言語・スター数・フォーク数・説明・オーナーのアバター（大きく）・似ているリポジトリ 2 件。フローティングボタンでスターを付け外しする |
| ログイン | Device Flow のコードを出し、ブラウザでの許可を待つシート |

- 対応環境：iOS 27.0 以上、iPhone と iPad（`NavigationSplitView`）。Mac / visionOS は対象外
- データ：GitHub REST API

## 2. 設計方針と選定理由

| 項目 | 方針 | 理由（要約） |
| --- | --- | --- |
| UI | SwiftUI + Observation | iOS 27 限定で最新の API を制約なく使える |
| アーキテクチャ | MVVM（`FeaturesMVVM`）。TCA 版（`FeaturesTCA`）を横に並べる（§12） | 画面の層だけを取り替えて比べる。下の層は共有する（ADR 0001・0012） |
| ユースケース層 | 必要なところだけ置く | 複数の Repository を組み合わせる・手順がある操作だけをユースケースにする。呼ぶだけのものは作らない（ADR 0003） |
| 言語モード | Swift 6、デフォルト MainActor | データ競合をコンパイル時に検出する |
| モジュール | ローカル Swift Package に `Domain` / `Data` / `DesignSystem` / `FeaturesMVVM` | 層の境界をアクセス制御で守る |
| 状態の持ち方 | `GitRepoRepository` が Single Source of Truth | 一覧と詳細の同期処理を持たない（ADR 0002） |
| スター | まずローカル（SwiftData）で作り、Repository の実装を差し替えて GitHub API に移る | 「差し替えられる設計」を実際に差し替えて確かめる（ADR 0004） |
| ログイン | OAuth アプリの Device Flow。トークンは Keychain | client secret をアプリに入れずに済む（ADR 0005） |
| 一覧のキャッシュ | 既定の検索語の最後の結果を Caches のファイルに置く | 再取得できるデータなので OS が消してよい場所に置く |
| 画像 | Kingfisher（`RemoteImage` に閉じ込める） | ダウンサンプリングとキャッシュがそろっている |
| DI | イニシャライザ注入。組み立ては App の CompositionRoot。MVVM 版は画面ごとの依存にまとめ、画面は CompositionRoot が `ScreenFactory` として作る | ライブラリなしで十分。渡し忘れはコンパイル時に分かる。依存を足しても `RootView` は変わらない（ADR 0015） |

## 3. 構成

### 3.1 モジュール依存

```mermaid
graph TD
    App["App（Starlight）<br/>CompositionRoot"]
    AppTCA["App（StarlightTCA）<br/>CompositionRoot（§12）"]
    MVVM["FeaturesMVVM<br/>View / ViewModel"]
    TCA["FeaturesTCA<br/>Reducer / View（§12）"]
    Data["Data<br/>API / DTO / Repository 実装 / Keychain / SwiftData / キャッシュ"]
    DS["DesignSystem<br/>RemoteImage / StarBadge / 色"]
    Domain["Domain<br/>エンティティ / Repository プロトコル / ユースケース / おすすめの選定"]

    App --> MVVM
    App --> Data
    AppTCA -.-> TCA
    AppTCA -.-> Data
    MVVM --> Domain
    MVVM --> DS
    TCA -.-> Domain
    TCA -.-> DS
    Data --> Domain
```

- 画面の層（`FeaturesMVVM` / `FeaturesTCA`）は `Data` を知らない。Repository とユースケースは `Domain` のプロトコル越しに受け取る
- `Domain` はどこにも依存しない
- Kingfisher を import するのは `DesignSystem` の `RemoteImage` だけ

### 3.2 主要な型（`Domain`）

| 型 | 役割 |
| --- | --- |
| `GitRepoID` | GitHub のリポジトリの id |
| `GitRepo` | リポジトリ（GitHub の「repository」。設計パターンの Repository と区別するため `GitRepo` と呼ぶ）。`fullName`・`owner`・`description`・`language`・`topics`・`forksCount`・`starCount`（表示用）・`isStarred` |
| `SearchQuery` | 検索語と並び順。既定は `language:swift stars:>1000` をスターの多い順 |
| `GitRepoRepository` | `@Observable`。今出しているリポジトリと、そのスター状態を 1 か所で持つ。検索・再取得・スターの付け外し |
| `AuthRepository` | `@Observable`。ログイン状態（未ログイン / ログイン中のユーザー）。Device Flow の開始・トークンの取得・ログアウト |
| `ToggleStarUseCase` | ログインを確かめる → スターを付け外しする → 失敗したら元に戻す |
| `SignInUseCase` | Device Flow のコードを取る → 許可を待つ（間隔を守ってポーリング）→ トークンを保存 → スター状態を取り直す |
| `SignOutUseCase` | トークンを消す → スター状態を消す |
| `GitRepoRecommender` | 似ているリポジトリを選ぶ純粋関数（§6） |
| `AppError` | typed throws のエラー。`offline` / `network` / `decoding` / `invalidResponse(statusCode:)` / `rateLimited(resetAt:)` / `unauthorized` / `persistence` / `notFound` |

## 4. データの流れ

### 4.1 起動と検索

1. 一覧の ViewModel が `GitRepoRepository.search(_:)` を既定の検索語で呼ぶ
2. Repository が `GET /search/repositories` を呼び、結果を JSON の順のまま持つ。既定の検索語の結果だけキャッシュに保存する
3. ログイン中なら、出したリポジトリごとに `GET /user/starred/{owner}/{repo}`（204 = 付いている、404 = 付いていない）でスター状態を確かめる。同時に投げる数は絞る。確かめ終わるまではスターなしで出す（ADR 0006）
4. 検索バーの入力は 0.5 秒待ってから検索する（レート制限：未ログインは 1 分に 10 回、ログイン中は 30 回）

### 4.2 スターの付け外し

```mermaid
sequenceDiagram
    participant V as 詳細の ViewModel
    participant U as ToggleStarUseCase
    participant A as AuthRepository
    participant R as GitRepoRepository
    participant G as GitHub API

    V->>U: toggle(id)
    U->>A: ログインしている？
    alt 未ログイン
        U-->>V: AppError.unauthorized（ログインのシートを出す）
    else ログイン中
        U->>R: setStarred(id, 反対の値)
        R->>R: 先に表示を変える（楽観的更新）
        R->>G: PUT / DELETE /user/starred/{owner}/{repo}
        alt 失敗
            R->>R: 表示を元に戻す
            R-->>V: エラー（アラート）
        end
    end
```

### 4.3 スター数

`stargazers_count` は自分のスターを含む数とみなす。土台 = `stargazers_count` −（取得時に自分がスターを付けていたら 1）、表示 = 土台 +（今スターを付けていたら 1）。詳しくは [ADR 0006](adr/0006-star-state-per-repo.md)。

### 4.4 ログイン（Device Flow）

1. `POST https://github.com/login/device/code`（`client_id`、`scope=public_repo`）→ `user_code`・`verification_uri`・`interval`・`device_code`
2. シートに `user_code` を出し、`verification_uri` をブラウザで開くボタンを置く
3. `POST https://github.com/login/oauth/access_token`（`client_id`・`device_code`・`grant_type=urn:ietf:params:oauth:grant-type:device_code`）を `interval` 秒おきにポーリングする
   - `authorization_pending`：続ける
   - `slow_down`：返ってきた新しい `interval` に変える
   - `expired_token`（15 分）：やり直しを出す
   - `access_denied`：キャンセル扱い
4. トークンを Keychain に保存し、`GET /user` でユーザーを取る
5. アクセストークンは 8 時間で切れる。期限の 5 分前か、401 が返ったときに、リフレッシュトークンで更新する（同時に 1 つだけ）。更新できなければログアウトする（ADR 0011）

- `client_secret` は Device Flow では要らない（GitHub のドキュメントで確認済み）。client ID は公開してよい値なので、ビルド設定（xcconfig）に置く
- スターの付け外しには `public_repo` のスコープが要る（同じく確認済み）
- OAuth アプリの登録と Device Flow の有効化は、GitHub の設定画面で作者が行う

## 5. 段階的な移行（スター）

| 段階 | `GitRepoRepository` の実装 | スターの保存先 | ログイン |
| --- | --- | --- | --- |
| 1 | `LiveGitRepoRepository` + `LocalStarStore` | SwiftData（端末だけ） | なし |
| 2 | `LiveGitRepoRepository` + `GitHubStarService` | GitHub | Device Flow |

- 段階 1 → 2 で、画面の層とユースケースのコードを変えずに済むことを確かめる。変えたところがあれば ADR に理由を残す
- 段階 2 のあとも、`LocalStarStore` はプレビューと UI テスト用に残す（起動引数 `-UITest`）

## 6. 似ているリポジトリの選定

`Domain` の純粋関数。入力が同じなら結果は常に同じ。

1. 対象のリポジトリを除いた、今出しているリポジトリを候補にする
2. トピックの重なり（Jaccard 係数 = 共通のトピック数 ÷ どちらかにあるトピック数）の大きい順
3. 同じなら、言語が同じものを先に
4. なお同じなら、スター数の多い順、最後に `id` の小さい順
5. 先頭から 2 件を返す（件数は引数）

## 7. 画面の決定事項

- 一覧のスターは表示だけ（付け外しは詳細だけ。スクロール中の誤タップを防ぐ）
- 詳細のフローティングボタンは右下の円形。`star` / `star.fill`、スター中は黄色系のアクセント。`symbolEffect` とハプティクス。VoiceOver ではトグルとして読む
- 詳細のアバターをタップすると全画面表示（元にしたアプリの画像ビューアを引き継ぐ。[ADR 0010](adr/0010-inherited-decisions.md)）
- 似ているリポジトリをタップするとその詳細へ（iPad では詳細カラムの中で積む）
- ログインしていないときにスターを押したら、ログインのシートを出す。ローカルには保存しない
- ナビゲーションバーにアカウントのボタン（ログイン / ログアウト）
- スケルトン表示、プル更新、Dynamic Type、VoiceOver、ダークモード、数値の書式（`12,345`）
- 文字列は String Catalog でキー化する。言語は日本語のみ

## 8. エラー処理

| 場面 | 表示 |
| --- | --- |
| 起動時の取得に失敗、キャッシュあり | キャッシュを出し「オフライン表示中」のバナー |
| 起動時の取得に失敗、キャッシュなし | エラー画面 + リトライ |
| 検索に失敗 | 今の一覧を出したままバナー |
| レート制限（403 / 429、残り 0） | 「◯時◯分まで検索できません」。ログインすると上限が上がることを添える |
| スターの付け外しに失敗 | 表示を元に戻してアラート |
| トークンが無効（401） | 1 回だけトークンを更新してやり直す。それでもだめならログアウト状態にしてログインのシートを促す（ADR 0011） |

- ユーザー向けの文言への変換は画面の層で行う

## 9. テスト

- TDD。単体テストは Swift Testing、UI テストは XCUITest
- 単体テストの対象：DTO のデコード、スター数の計算、選定アルゴリズム、ユースケース（ログインの確認・ロールバック・ポーリングの間隔）、Repository（キャッシュへの切り替え、楽観的更新）、ViewModel の状態遷移
- ネットワークは `URLProtocol` の Stub、Keychain はプロトコルの差し替えでテストする。テストから実ネットワークには出ない
- UI テスト：「詳細でスター → 一覧に戻ると数と色が変わっている」（`-UITest` でローカルの保存先を使う）
- CI：公開リポジトリなので、GitHub の標準のランナーは無料（GitHub のドキュメントで確認済み。大きいランナーは有料）。すべての PR で動かす。ラベルは `xcode-27`（actions/runner-images の README で標準のランナーだと確認済み。`-xlarge` が付くものが大きいランナー）

## 10. ADR

| 番号 | 内容 |
| --- | --- |
| [0001](adr/0001-module-structure.md) | モジュール分割と、画面の層を取り替えられる形（MVVM と、あとで TCA） |
| [0002](adr/0002-single-source-of-truth.md) | `GitRepoRepository` を Single Source of Truth にする |
| [0003](adr/0003-use-cases-where-needed.md) | ユースケース層は必要なところだけに置く |
| [0004](adr/0004-staged-star-migration.md) | スターをローカルから GitHub API へ段階的に移す |
| [0005](adr/0005-device-flow-and-keychain.md) | ログインは Device Flow、トークンは Keychain |
| [0006](adr/0006-star-state-per-repo.md) | スター状態はリポジトリごとに確かめる |
| [0007](adr/0007-recommendation-algorithm.md) | 似ているリポジトリの選定アルゴリズム |
| [0008](adr/0008-initial-list-cache-and-rate-limit.md) | 一覧の初期表示・キャッシュ・レート制限 |
| [0009](adr/0009-naming-gitrepo.md) | 名前（`GitRepo`） |
| [0010](adr/0010-inherited-decisions.md) | Swift 6 / Observation / Kingfisher など、元にしたアプリから引き継いだ判断 |
| [0011](adr/0011-expiring-tokens-and-refresh.md) | アクセストークンは期限付きにし、リフレッシュトークンで更新する |
| [0012](adr/0012-adding-tca.md) | TCA 版を同じリポジトリに足し、TCA は画面の層だけに入れる |
| [0013](adr/0013-tca-dependency-clients.md) | TCA 版では、Repository とユースケースを依存クライアント越しに使い、Repository の値を State に写す |
| [0014](adr/0014-shared-views-in-design-system.md) | 画面の層にあった共通の見た目を DesignSystem に移す |
| [0015](adr/0015-screen-factory.md) | MVVM 版の依存を画面ごとにまとめ、画面は ScreenFactory で作る |
| [0016](adr/0016-nonisolated-domain-values.md) | Domain の値の型を nonisolated にする |
| [0017](adr/0017-tca-live-values-in-app.md) | TCA 版の本物の依存は、App ターゲットで `liveValue` として定義する |

## 11. 未決のこと

- ページネーション（無限スクロール）を最初から入れるか、あとにするか
- iPad のサイドバーに「自分のスター」の一覧を出すか（ログイン後の追加機能の候補）

## 12. TCA 版

MVVM 版と同じ機能を、The Composable Architecture（TCA）で作る。`Domain`・`Data` は変えずに共有する（ADR 0012）。

### 12.1 モジュールとターゲット

| 名前 | 種類 | 内容 | 依存 |
| --- | --- | --- | --- |
| `FeaturesTCA` | パッケージのモジュール | Reducer・View・依存クライアント・`AppError` の文言 | `Domain`、`DesignSystem`、TCA |
| `FeaturesTCATests` | パッケージのテスト | `TestStore` での Reducer のテスト | `FeaturesTCA` |
| `StarlightTCA` | アプリ | 依存クライアントの `liveValue`（`Data` の実装を MainActor の箱に入れて包む。ADR 0017） | `FeaturesTCA`、`Data` |
| `StarlightTCAUITests` | UI テスト | MVVM 版と同じテスト（ソースを 2 つの UI テストのターゲットで共有する） | ― |

- TCA は `swift-composable-architecture` の 1.26.2 以上。`FeaturesTCA` と `FeaturesTCATests` だけが依存する
- 一覧の行・バナー・アバターのボタンは `DesignSystem` に移し、両方の版で使う（ADR 0014）
- アクセシビリティの識別子は MVVM 版と同じにする。UI テストのソースを共有できるようにするため

### 12.2 Reducer

| Reducer | 持つ状態 | 主な Action |
| --- | --- | --- |
| `AppFeature` | 一覧・詳細のパス・ログインのシート・アカウント | 起動（ログインの復元）、子の Action の中継 |
| `GitRepoListFeature` | 検索語・読み込みの段階・写したリポジトリ・バナーのエラー | `task`（購読の開始と最初の検索）、検索語の変更（0.5 秒待つ）、プル更新、リトライ、`gitReposChanged` |
| `GitRepoDetailFeature` | 表示中の id・写したリポジトリ・似ているリポジトリ・アラート | `task`（購読）、スターのボタン、似ているリポジトリの選択、`gitReposChanged` |
| `SignInFeature` | コード・待っている状態・エラー | コードの要求、ブラウザを開く、許可を待つ（キャンセルできる）、やり直し |
| `AccountFeature` | ログインの状態 | `task`（購読）、ログアウト |

- iPad では `NavigationSplitView` の詳細カラムに、詳細の `StackState` を置く。似ているリポジトリはそこに積む
- 未ログインでスターを押したら、`ToggleStarClient` が返す `AppError.unauthorized` を受けて、ログインのシートを出す

### 12.3 データの流れ

```mermaid
sequenceDiagram
    participant V as 詳細の View
    participant D as GitRepoDetailFeature
    participant C as ToggleStarClient / GitRepoClient
    participant R as GitRepoRepository

    V->>D: starButtonTapped
    D->>C: setStarred(反対の値, id)
    C->>R: ToggleStarUseCase 越しに付け外し
    R-->>C: gitRepos が変わる（Observations）
    C-->>D: gitReposChanged（購読から届く）
    D->>D: State の写しを更新
    alt 失敗
        C-->>D: AppError
        D->>D: アラートを出す（表示は Repository が元に戻す）
    end
```

- 持ち主は `GitRepoRepository` のまま。Reducer は購読して写すだけで、先回りして `State` を書き換えない（ADR 0013）
- 一覧と詳細は同じ購読元から写すので、詳細でスターを付けると一覧の写しも同じ値になる

### 12.4 テスト

- 単体テスト：`FeaturesTCATests` で、各 Reducer の Action ごとの `State` の変化と Effect を `TestStore` で確かめる。時計は `TestClock`、クライアントはテスト用の値に差し替える
- UI テスト：MVVM 版の `StarFlowTests`・`AccessibilityAuditTests` を、`StarlightTCAUITests` でも動かす
- CI：TCA 版のアプリのテストを足す。マクロの検証は `-skipMacroValidation` で飛ばす（ADR 0012）
