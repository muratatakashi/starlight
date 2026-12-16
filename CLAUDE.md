# CLAUDE.md

Starlight：GitHub のリポジトリを検索して、詳細を見たりスターを付け外ししたりできる iOS アプリ。SwiftUI でのレイヤードアーキテクチャを振り返るための学習記録として、公開リポジトリで作る。
判断はすべて理由付きで記録する（→ [ドキュメント](#ドキュメント)）。

## アプリの内容

- リポジトリ一覧（起動直後の画面）：既定の検索語（`language:swift stars:>1000`、スターの多い順）の検索結果。各行にオーナーのアバター・リポジトリ名・スター数。自分がスターを付けているかで色を変える。検索バーで検索語を変えられる。行を選ぶと詳細へ
- リポジトリ詳細：名前・オーナー・トピック（複数）・言語・スター数・フォーク数・説明・アバター・似ているリポジトリ 2 件。スターのボタンはフローティング
- ログイン：OAuth アプリの Device Flow
- スターのアイコンは SF Symbols。細部のレイアウト・フォントは HIG に従う

## 技術スタック

- SwiftUI + Observation（`@Observable`）。Swift 6 言語モード、デフォルト分離は MainActor
- iOS 27.0 以上。iPhone と iPad（`NavigationSplitView`）。Mac / visionOS は対象外
- 実行時依存は Kingfisher と TCA（`swift-composable-architecture`）のみ。TCA に依存してよいのは `FeaturesTCA` と `FeaturesTCATests` だけ（ADR 0012）。App ターゲット `StarlightTCA` は、`FeaturesTCA` が再公開する `Dependencies` だけを使う（ADR 0017）。開発用に SwiftLint / swift-format
- 依存注入はイニシャライザ注入。組み立ては App ターゲットの CompositionRoot に集約する。MVVM 版は画面ごとの依存（`〜Dependencies`）にまとめ、画面は CompositionRoot が `ScreenFactory` として作る（ADR 0015）。TCA 版は、App ターゲットで依存クライアントを `DependencyKey` に準拠させて `liveValue` を定義し、`@Dependency` が解決する（ADR 0013・0017）
- データは GitHub REST API

## モジュール構成

ローカル Swift Package に 4 モジュール。App ターゲットは組み立てだけを持つ（ADR 0001）。

| モジュール | 責務 | 依存してよい先 |
| --- | --- | --- |
| `Domain` | エンティティ（struct）、Repository プロトコル、ユースケース、似ているリポジトリの選定、`AppError` | なし |
| `Data` | API クライアント、DTO とデコード、Repository 実装、Keychain、SwiftData、JSON キャッシュ | `Domain` |
| `DesignSystem` | 色・共通 View（`RemoteImage` など） | なし（Kingfisher） |
| `FeaturesMVVM` | 画面の View と ViewModel（MVVM） | `Domain`, `DesignSystem` |

- 層の境界はアクセス制御で守る。モジュール外に見せるものだけ `public` にする
- Kingfisher を import するのは `DesignSystem` の `RemoteImage` だけ
- SwiftData の `@Model` は `Data` の中に閉じる。`Domain` より外には struct だけを渡す
- TCA 版（`FeaturesTCA` と App ターゲット `StarlightTCA`）を足している途中（設計書 §12、実装計画の PR 11〜18）。`Domain`・`Data` は変えない。変える必要が出たら ADR に残す（値の型を `nonisolated` にした。ADR 0016）。共通の見た目は `DesignSystem` に移して両方の版で使う（ADR 0014）

## 名前

- GitHub のリポジトリを表す型は `GitRepo`（id は `GitRepoID`）。データの窓口は `GitRepoRepository`（ADR 0009）
- 画面の文言では「リポジトリ」と書く

## 状態とデータ

- **Single Source of Truth**：今出しているリポジトリとスター状態は、`@Observable` な `GitRepoRepository` が 1 か所で持つ。一覧と詳細の ViewModel はそこを参照し、コピーや同期処理を持たない（ADR 0002）
- **ユースケース**：2 つ以上の Repository をまたぐ操作か、画面から切り離してテストしたい手順がある操作だけをユースケースにする（`Domain` に置く）。Repository を 1 回呼ぶだけの操作は ViewModel から直接呼ぶ（ADR 0003）
- **スター**：段階 1 はローカル（SwiftData）、段階 2 で GitHub API に差し替える（ADR 0004）。ログインしていないときにスターを押したらログインを促し、ローカルには保存しない（段階 2 以降）
- **スター状態**：ログイン中は、一覧に出したリポジトリごとに `GET /user/starred/{owner}/{repo}` で確かめる（ADR 0006）
- **スター数**：`stargazers_count` は自分のスターを含む数とみなす。土台 = `stargazers_count` −（確かめた時点でスターを付けていたら 1）、表示 = 土台 +（今スターを付けていたら 1）
- **キャッシュ**：既定の検索語の最後の結果（生の JSON）だけを Caches のファイルに置く。`URLCache` は使わない（ADR 0008）
- 取得失敗時：キャッシュがあれば表示して「オフライン表示中」バナー。なければエラー画面 + リトライ
- **レート制限**：検索は未ログインで 1 分に 10 回、ログイン中で 30 回。検索バーの入力は 0.5 秒待ってから検索する
- **ログイン**：Device Flow。トークンは Keychain。client secret はアプリに入れない（ADR 0005）
- エラーは typed throws の `AppError`。ユーザー向け文言への変換は画面の層で行う

## 似ているリポジトリの選定アルゴリズム

`Domain` の純粋関数。入力が同じなら結果は常に同じ（決定的）（ADR 0007）。

1. 対象を除いた、今出しているリポジトリを候補にする
2. トピックの Jaccard 係数の大きい順
3. 同じなら言語が同じものを先に、なお同じならスター数の多い順、最後に `id` の小さい順
4. 先頭から件数分（2 件）を返す。件数は引数で渡す

## 画面の決定事項

- 一覧のスターは表示のみ（付け外しは詳細だけ。スクロール中の誤タップ防止）
- 詳細：フローティングボタンは右下の円形、`star` / `star.fill`、スター中は黄色系のアクセント。`symbolEffect` とハプティクス。VoiceOver ではトグルとして読み上げる
- 詳細のアバターをタップすると、元の位置から広がって全画面表示になる（自前の開閉。Reduce Motion ではクロスフェード）
- 似ているリポジトリをタップするとその詳細へ遷移する（iPad では詳細カラム内で積む）
- iPad でプル更新したら、表示中の詳細は id で最新データに差し替える。見つからなければ「このリポジトリは見つかりませんでした」
- スケルトン表示、プル更新、Dynamic Type、VoiceOver ラベル、ダークモード、数値の書式（`12,345`）に対応する
- 文字列は String Catalog でキー化する。言語は日本語のみ

## コード規約

- クラス・構造体のプロパティとメソッドの参照には必ず `self.` を付ける
- private なプロパティ名は `_` で始める（例: `private var _cache`）
- 比較は `<` / `<=` だけで書く（`3 < count`、`0 <= i && i < 10`）
- クロージャで `self` をキャプチャする時は循環参照を確認し、必要なら `[weak self]` を使う
- 識別子は英語、コメントとドキュメントは日本語
- テストには、型ごととテストごとに「何を確かめているか」の `///` コメントを書く
- TCA 版の `@Reducer` の型は `nonisolated` にする（付け忘れると、警告なしで実行時に無限に呼び合ってクラッシュする。ADR 0012）
- `Domain` の値の型（`struct`・`enum`）は `nonisolated` にする。MainActor のままだと `Equatable` などの準拠が nonisolated の Reducer から使えない（ADR 0016）
- `_` で始める規約・`<` / `<=` の規約・`@Reducer` の `nonisolated` は SwiftLint の custom_rules（`.swiftlint.yml`）で検出する。`self.` を付ける規約は Lint で検出できないのでレビューで担保する

## テスト

- TDD で進める。単体テストは Swift Testing、UI テストは XCUITest
- 単体テストの対象：DTO のデコード、スター数の計算、選定アルゴリズム、ユースケース（ログインの確認、ロールバック、ポーリングの間隔）、Repository、ViewModel の状態遷移
- UI テスト：「詳細でスター → 一覧に戻ると数と色が変わっている」を 1 本（起動引数 `-UITest` でローカルの保存先を使う）
- ネットワーク・保存先・Keychain・時計はプロトコルの差し替えでテストする。テストから実ネットワークには出ない

## コマンド

```bash
# パッケージの単体テスト（パッケージのディレクトリで実行する。StarlightKit-Package スキームはそこでしか出ない）
# TCA のマクロの許可を求めて止まらないよう、-skipMacroValidation を付ける（ADR 0012）
cd Packages/StarlightKit && xcodebuild test -skipMacroValidation -scheme StarlightKit-Package -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# アプリのビルドと UI テスト
xcodebuild test -project Starlight.xcodeproj -scheme Starlight -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# TCA 版のアプリのビルド（UI テストは Step 59 で通すまで、ビルドだけ確かめる）
xcodebuild build-for-testing -skipMacroValidation -project Starlight.xcodeproj -scheme StarlightTCA -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# Lint（どちらも 0 件で通す）
swiftlint lint --strict
swift format lint --strict --recursive Starlight StarlightTCA StarlightUITests Packages/StarlightKit/Package.swift Packages/StarlightKit/Sources Packages/StarlightKit/Tests
```

- `project.xcproj` は Xcode 27 の JSON 形式。パッケージの製品をアプリにリンクするには、ターゲットの `package-product-members` に `{ "package": "StarlightKit", "product-name": "<製品名>", "build-phase": { "build-phase": "frameworks" } }` を足す
- ターゲット間の依存は `{ "kind": "localTarget", "target": "<ターゲット名>" }`。スキームは自動生成だとテストが入らないので、共有スキーム `xcshareddata/xcschemes/Starlight.xcscheme`・`StarlightTCA.xcscheme` で UI テストを指定している（`BlueprintIdentifier` はターゲットの `id`）
- UI テストのソース（`StarlightUITests/`）は、`StarlightUITests` と `StarlightTCAUITests` の両方のターゲットに入れている（フォルダの `target-membership`）。2 つの版で同じテストを動かすため、アクセシビリティの識別子はそろえる
- `-UITest` で読む JSON（`Fixtures/search.json`）も、`Starlight` と `StarlightTCA` の両方のターゲットに入れている（フォルダの `target-membership`）
- 構成を xcconfig の上に載せるには、`configurations` の要素を `{ "name": "Debug", "file": { "anchor": "Config", "relative-path": "Starlight.xcconfig" } }` にする（`anchor` は `files` にある `Config` フォルダ）。client ID は `Config/Starlight.xcconfig` の `GITHUB_CLIENT_ID` → `Starlight-Info.plist` の `GitHubClientID` で読む。チーム ID などは git に入れない `Config/Local.xcconfig` に書く
- ビルドや Xcode を開いたときに `project.xcproj` が書き換わることがある。意図しない書き換えはコミットしない

## Git 運用

- `main` から `feature/*` ブランチを切り、`main` への PR でマージする
- PR ごとに issue を作る。コミットとブランチの `#N` はその issue 番号。PR の本文に `Closes #N` を書く
- コミットメッセージは日本語 + Conventional Commits の接頭辞（`feat:` `fix:` `docs:` `test:` `refactor:` `chore:`）
- PR 本文には変更内容と設計意図、検証結果を書く
- CI は GitHub Actions でビルド・テスト・Lint。公開リポジトリなので標準のランナーは無料。すべての PR で動かす（大きいランナーは使わない）
- プッシュ・PR 作成・マージ・issue の作成はその都度ユーザーに確認する
- 公開リポジトリなので、元にしたアプリに関わる名前・文章・データ・画像を入れない

## ドキュメント

- `README.md`：動かし方、設計の概要、学んだこと、採用しなかった案、今後
- `docs/design.md`：設計書。`docs/adr/`：判断ごとの ADR。新しい設計判断をしたら ADR を追加し、設計書の一覧から辿れるようにする
- `docs/implementation_plan.md`：実装計画。作業前に読み、進捗はそこで管理する
