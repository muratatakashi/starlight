# Starlight

GitHub のリポジトリを検索して、スターを付けたり外したりできる iOS アプリです。SwiftUI でのレイヤードアーキテクチャ（Domain / Data / DesignSystem / Features、必要なところだけのユースケース層）を振り返るための学習記録として作っています。

| iPhone（一覧） | iPhone（詳細・ダーク） | iPad |
| --- | --- | --- |
| <img src="docs/screenshots/iphone-list-light.png" width="240" alt="リポジトリ一覧"> | <img src="docs/screenshots/iphone-detail-dark.png" width="240" alt="リポジトリ詳細（ダークモード）"> | <img src="docs/screenshots/ipad-light.png" width="330" alt="iPad の分割表示"> |

ほかのスクリーンショット（ライト / ダークの組）は [`docs/screenshots/`](docs/screenshots) にあります。2026-12-11 時点の GitHub の公開データです。

## できること

- **一覧**：起動すると既定の検索語（`language:swift stars:>1000`）の結果を出す。検索バーで検索語を変えられる。自分がスターを付けているリポジトリは色が変わる
- **詳細**：オーナー・トピック・言語・スター数・フォーク数・説明と、似ているリポジトリ 2 件。右下のボタンでスターを付け外しする
- **ログイン**：GitHub の Device Flow。表示されたコードをブラウザで入力して許可する
- **オフライン**：最後に取得した最初の一覧を表示し、「オフライン表示中」のバナーを出す
- iPhone と iPad（`NavigationSplitView`）、ダークモード、Dynamic Type、VoiceOver に対応

## 動かし方

### 必要なもの

- Xcode 27.2 以上、iOS 27.0 以上のシミュレータ（iPhone 17 で確認しています）
- 実行時の依存は Kingfisher と、TCA 版の画面の層だけが使う TCA（swift-composable-architecture）です（Swift Package Manager で自動で取得されます）

### シミュレータで動かす

1. `Starlight.xcodeproj` を開く
2. スキーム `Starlight` を選んで実行する

ログインには作者が登録した OAuth アプリ（client ID は [`Config/Starlight.xcconfig`](Config/Starlight.xcconfig)）を使います。client ID は公開してよい値で、Device Flow では client secret を使いません（[ADR 0005](docs/adr/0005-device-flow-and-keychain.md)）。

ネットワークに出ずに試すときは、起動引数に `-UITest` を付けます。アプリに入れたテスト用のデータを使い、スターはメモリ上だけに保存します（`-UITestSignedIn` を足すとログイン中の状態から始まります）。

### 実機で動かす

署名のチーム ID は git に入れていません。`Config/Local.xcconfig` を作って書いてください（このファイルは `.gitignore` 済みで、なくてもシミュレータ向けにはビルドできます）。

```
DEVELOPMENT_TEAM = <あなたのチーム ID>
```

### 自分の OAuth アプリを使う

1. GitHub の Settings → Developer settings → OAuth Apps で新しいアプリを登録する
   - Homepage URL・Authorization callback URL は登録に必須ですが、Device Flow では使いません。自分のリポジトリの URL などで構いません
2. アプリの設定で **Enable Device Flow** をオンにする（オフのままだとログインできません）
3. 期限付きのトークン（アクセストークン 8 時間、リフレッシュトークン 6 か月）で使う前提です（[ADR 0011](docs/adr/0011-expiring-tokens-and-refresh.md)）
4. `Config/Local.xcconfig` に client ID を書く（`Starlight.xcconfig` の値を上書きします）

```
GITHUB_CLIENT_ID = <あなたの client ID>
```

client secret は生成も保存もしないでください。アプリはトークンの取得にも更新にも secret を使いません。

### テストと Lint

```bash
# パッケージの単体テスト（パッケージのディレクトリで実行する）
cd Packages/StarlightKit && xcodebuild test -skipMacroValidation -scheme StarlightKit-Package -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# アプリのビルドと UI テスト（スターが一覧に反映されること、アクセシビリティの監査）
xcodebuild test -project Starlight.xcodeproj -scheme Starlight -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# Lint（どちらも 0 件で通す）
swiftlint lint --strict
swift format lint --strict --recursive Starlight StarlightTCA StarlightUITests Packages/StarlightKit/Package.swift Packages/StarlightKit/Sources Packages/StarlightKit/Tests
```

テストは実際のネットワークに出ません。API・保存先・Keychain・時計はプロトコルで差し替えています。CI（GitHub Actions）はすべての PR でこの 3 つを流します。

## 設計の概要

詳しくは [設計書](docs/design.md) と [ADR](docs/adr) にあります。

```mermaid
graph TD
    App["Starlight（App）<br>CompositionRoot で組み立てる"] --> FeaturesMVVM
    App --> Data
    FeaturesMVVM["FeaturesMVVM<br>View と ViewModel"] --> Domain
    FeaturesMVVM --> DesignSystem
    Data["Data<br>API・DTO・Keychain・SwiftData・キャッシュ"] --> Domain
    Domain["Domain<br>エンティティ・Repository のプロトコル・ユースケース"]
    DesignSystem["DesignSystem<br>色・共通の View（Kingfisher はここだけ）"]
```

| 判断 | 内容 | ADR |
| --- | --- | --- |
| モジュール | ローカル Swift Package に 4 モジュール。層の境界をアクセス制御で守る。画面の層だけを取り替えられる形にする | [0001](docs/adr/0001-module-structure.md) |
| 状態 | `@Observable` な `GitRepoRepository` が Single Source of Truth。一覧と詳細は同じものを見るので、同期の処理がない | [0002](docs/adr/0002-single-source-of-truth.md) |
| ユースケース | 2 つ以上の Repository をまたぐか、手順をテストしたい操作だけ（`SignIn`・`SignOut`・`ToggleStar`）。それ以外は ViewModel から Repository を直接呼ぶ | [0003](docs/adr/0003-use-cases-where-needed.md) |
| スター | まず端末の保存（SwiftData）で作り、あとから GitHub API に差し替えた | [0004](docs/adr/0004-staged-star-migration.md) |
| ログイン | OAuth アプリの Device Flow。トークンは Keychain。期限付きのトークンを secret なしで更新する | [0005](docs/adr/0005-device-flow-and-keychain.md)・[0011](docs/adr/0011-expiring-tokens-and-refresh.md) |
| スター数 | `stargazers_count` は自分のスターを含むとみなし、付け外しの前後で二重に数えない | [0006](docs/adr/0006-star-state-per-repo.md) |
| 似ているリポジトリ | トピックの Jaccard 係数、言語、スター数、id の順で決める純粋関数 | [0007](docs/adr/0007-recommendation-algorithm.md) |
| キャッシュとレート制限 | 既定の検索語の結果だけを Caches に置く。制限に当たったらリセットの時刻を出す | [0008](docs/adr/0008-initial-list-cache-and-rate-limit.md) |
| 依存の渡し方 | 画面ごとの依存（`〜Dependencies`）にまとめ、画面は App の `CompositionRoot` が `ScreenFactory` として作る。依存を足しても `RootView` は変わらない | [0015](docs/adr/0015-screen-factory.md) |

### 前提と解釈

- **補助の文字の色**：オーナー名やスター数には HIG 標準の補助テキスト色（`Color.secondary`）を使っています。ライトモードではコントラスト比が約 3.4:1 で、WCAG の 4.5:1 に届きません。標準の見た目を保ち、「コントラストを上げる」設定で OS が濃くする動きに任せることにしました。アクセシビリティの監査の UI テストでは、この指摘を理由付きで除外しています（`StarlightUITests/AccessibilityAuditTests.swift`）
- **一覧のスター**：一覧では表示だけで、付け外しは詳細でだけできます。スクロール中の誤タップを防ぐためです
- **未ログインでスターを押したとき**：端末には保存せず、ログインのシートを出します（[ADR 0004](docs/adr/0004-staged-star-migration.md)）

## 学んだこと

### 「差し替えれば移れる」は、前提が同じときだけ成り立つ

スターの保存先を端末から GitHub に替えたとき、一覧と詳細の ViewModel・View は変えずに済みました。`StarStore` のプロトコルを同期から非同期に変えても、変更は `Data` の中で閉じました。

一方で「スターを付けるにはログインが要る」という、段階 1 になかった前提は画面まで届きました。詳細の画面はログインを求めるシートを出す必要があり、Repository のプロトコルにもログインとログアウトのときにスター状態を読み直す・消すメソッドが増えました。

段階 1 → 2 で変えたファイルは 67 個（+4,380 / −128 行）。そのうち `FeaturesMVVM` は 10 個、`DesignSystem` は 0 個でした。数え方と内訳は [ADR 0004 の「影響」](docs/adr/0004-staged-star-migration.md) にあります。

### ユースケースは、前提が増えたところに置くと効く

段階 1 では、スターの付け外しは Repository を 1 回呼ぶだけだったので、ViewModel から直接呼んでいました。段階 2 で「ログインしているか確かめてから付ける」という手順が入ったところで `ToggleStarUseCase` に移しました。手順はユースケースの中に閉じ、画面は「ログインを求める」という結果（`.unauthorized`）だけを受け取ればよくなりました。

最初から全部の操作をユースケースにしていたら、段階 1 の大半は中継するだけの型になっていたはずです。必要になった時点で置いたので、置いた理由がコードの変更として残りました（[ADR 0003](docs/adr/0003-use-cases-where-needed.md)）。

## 採用しなかった案

各 ADR の「採用しなかった案」から、大きなものを抜き出しています。

| 案 | 採用しなかった理由 | ADR |
| --- | --- | --- |
| モジュールを分けず、フォルダで層を分ける | 層をまたぐ参照をコンパイラが止めてくれない | [0001](docs/adr/0001-module-structure.md) |
| TCA 版を別のリポジトリやブランチにする | 下の層がずれていき、同時に開いて見比べられない | [0001](docs/adr/0001-module-structure.md) |
| 画面ごとに状態のコピーを持ち、通知で同期する | 知らせ漏れで表示が食い違う。同期の処理とテストが増える | [0002](docs/adr/0002-single-source-of-truth.md) |
| すべての操作をユースケースにする | 大半が中継だけになり、型が増える割に得るものが少ない | [0003](docs/adr/0003-use-cases-where-needed.md) |
| 最初から GitHub API でスターを付ける | 「差し替えられる設計」を確かめる機会がなくなる | [0004](docs/adr/0004-staged-star-migration.md) |
| 未ログインのスターを端末に保存し、ログイン後に送る | 端末と GitHub の食い違いの扱いが要り、本題から外れる | [0004](docs/adr/0004-staged-star-migration.md) |
| `ASWebAuthenticationSession` + 認可コード | トークンを取るのに client secret が要る | [0005](docs/adr/0005-device-flow-and-keychain.md) |
| 個人用のアクセストークン（PAT）を貼ってもらう | ユーザーの手間が大きく、スコープを付けすぎやすい | [0005](docs/adr/0005-device-flow-and-keychain.md) |
| トークンを UserDefaults に保存する | 暗号化されない | [0005](docs/adr/0005-device-flow-and-keychain.md) |
| ログイン時に自分のスター一覧を全部取る | スターが多いほど重く、付け外しとの整合も要る | [0006](docs/adr/0006-star-state-per-repo.md) |
| 似ているリポジトリを、同じトピックで検索し直して選ぶ | 検索のレート制限を使い、オフラインで出せない | [0007](docs/adr/0007-recommendation-algorithm.md) |
| 検索語ごとに結果をキャッシュする | 件数や消す順番の管理が要る。オフラインで役に立つのは起動時の一覧だけ | [0008](docs/adr/0008-initial-list-cache-and-rate-limit.md) |

## 今後

- **TCA 版**（作っているところ）：`FeaturesTCA` と App ターゲット `StarlightTCA` を足し、MVVM 版と同じ `Domain`・`Data` の上で見比べる。設計は [設計書 §12](docs/design.md#12-tca-版) と [ADR 0012](docs/adr/0012-adding-tca.md)・[0013](docs/adr/0013-tca-dependency-clients.md)・[0014](docs/adr/0014-shared-views-in-design-system.md)
- **ページネーション**：今は検索結果の最初のページだけを出している。無限スクロールを足す
- **自分のスター一覧**：iPad のサイドバーに、ログイン中のユーザーがスターを付けたリポジトリを出す

## ドキュメント

- [設計書](docs/design.md)
- [ADR](docs/adr)
- [実装計画](docs/implementation_plan.md)（進捗もここで管理しています）
- [用語集](docs/glossary.md)
