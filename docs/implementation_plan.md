# 実装計画：Starlight

- 設計: [design.md](design.md)、ADR: [adr/](adr)、方針: [CLAUDE.md](../CLAUDE.md)

## 前提

### PR の分け方

PR ごとに issue を作る（各 PR に着手するときに作成する）。ブランチとコミットの `#N` は、その PR の issue 番号。どの PR も `main` から切り、`main` へマージする。

| PR | 内容 | ブランチ | ステップ | 段階（ADR 0004） |
| --- | --- | --- | --- | --- |
| 1 | プロジェクト設定 | `feature/project_setup_#N` | 1〜6 | ― |
| 2 | Domain | `feature/domain_#N` | 7〜11 | 1 |
| 3 | Data（検索・キャッシュ・ローカルのスター） | `feature/data_#N` | 12〜18 | 1 |
| 4 | DesignSystem | `feature/design_system_#N` | 19〜20 | 1 |
| 5 | 一覧と検索 | `feature/repo_list_#N` | 21〜24 | 1 |
| 6 | 詳細とスター | `feature/repo_detail_#N` | 25〜27 | 1 |
| 7 | 画像ビューア | `feature/image_viewer_#N` | 28 | 1 |
| 8 | ログイン | `feature/sign_in_#N` | 29〜35 | 2 |
| 9 | スターを GitHub API へ | `feature/github_star_#N` | 36〜40 | 2 |
| 10 | 仕上げと README | `feature/polish_#N` | 41〜43 | ― |
| 11 | TCA 版の設計と計画 | `feature/tca_design_#N` | 44 | ― |
| 12 | TCA 版の土台 | `feature/tca_setup_#N` | 45〜47 | ― |
| 13 | 共通の見た目を DesignSystem へ | `feature/shared_views_#N` | 48〜49 | ― |
| 13a | MVVM 版の依存を ScreenFactory で渡す | `feature/screen_factory_#N` | ―（計画の外で足した。ADR 0015） | ― |
| 14 | TCA の依存クライアント | `feature/tca_clients_#N` | 50〜51 | ― |
| 15 | TCA 版の一覧と検索 | `feature/tca_list_#N` | 52〜54 | ― |
| 16 | TCA 版のログイン | `feature/tca_sign_in_#N` | 55〜56 | ― |
| 17 | TCA 版の詳細とスター | `feature/tca_detail_#N` | 57〜59 | ― |
| 18 | TCA 版の仕上げと README | `feature/tca_polish_#N` | 60〜62 | ― |

### 進め方

- 1 ステップ = 1 コミット
- テストのあるステップは TDD で進める。テストを先に書いて失敗を確認し、実装して通してから、テストと実装を 1 コミットにする
- コミット前に、ステップの「テスト」欄の確認と Lint を通す（Step 3 で Lint を入れたあと）
- 元にしたアプリのコードは、層ごとに写しながら作り直す。名前・コメント・テストのデータに、元にしたアプリの言葉を残さない（各 PR の最後に grep で確かめる）

### コマンド（Step 2 で確定させ、CLAUDE.md に書く）

```bash
# パッケージの単体テスト（パッケージのディレクトリで実行する）
cd Packages/StarlightKit && xcodebuild test -scheme StarlightKit-Package -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# アプリのビルドと UI テスト
xcodebuild test -project Starlight.xcodeproj -scheme Starlight -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2'

# Lint
swiftlint lint --strict
swift format lint --strict --recursive Starlight StarlightUITests Packages/StarlightKit/Package.swift Packages/StarlightKit/Sources Packages/StarlightKit/Tests
```

## 実装ステップ

### PR 1：プロジェクト設定

### Step 1: Xcode のプロジェクトを作る ⚠️
- **概要**: アプリのターゲット `Starlight` を作る。Swift 6、デフォルト分離は MainActor、iOS 27.0 以上、iPhone / iPad のみ。元にしたアプリのプロジェクトファイル（Xcode 27 の JSON 形式）を写して名前とバンドル ID を変えるか、Xcode の新規作成で作る
- **対象ファイル**: `Starlight.xcodeproj/`、`Starlight/StarlightApp.swift`、`Starlight/Assets.xcassets`
- **依存**: なし
- **テスト**: `xcodebuild build` が iPhone 17（iOS 27.2）向けに成功する。`-showBuildSettings` で設定値を確認する。プロジェクトファイルに元にしたアプリの名前が残っていないことを grep で確認する
- **コミット**: `chore: #N Xcode のプロジェクトを作る`

### Step 2: ローカルパッケージを作ってアプリにリンクする ⚠️
- **概要**: `Packages/StarlightKit` に `Domain` / `Data` / `DesignSystem` / `FeaturesMVVM` と、`DomainTests` / `DataTests` / `FeaturesMVVMTests` を作る。依存は設計書 §3.1 のとおり。Kingfisher（8.17.0 以上）を `DesignSystem` に足す。アプリから仮の `RootView` を表示する。確定したコマンドを CLAUDE.md に書く
- **対象ファイル**: `Packages/StarlightKit/Package.swift`、各モジュールの仮ファイル、`project.xcproj`、`CLAUDE.md`
- **依存**: Step 1
- **テスト**: パッケージのテスト（空のテスト 1 件ずつ）とアプリのビルドが通る
- **コミット**: `chore: #N ローカルパッケージ StarlightKit を作る`

### Step 3: Lint を入れる
- **概要**: `.swiftlint.yml`（custom_rules：`_` で始める private の名前、`>` / `>=` の禁止）と `.swift-format` を置く。元にしたアプリの設定を写す
- **対象ファイル**: `.swiftlint.yml`、`.swift-format`
- **依存**: Step 2
- **テスト**: `swiftlint lint --strict` と `swift format lint --strict …` が 0 件。わざと規約違反を書いたファイルで検出されることを確かめてから消す
- **コミット**: `chore: #N SwiftLint と swift-format を入れる`

### Step 4: UI テストのターゲットを足す ⚠️
- **概要**: `StarlightUITests` を足し、共有スキーム `Starlight.xcscheme` に UI テストを入れる
- **対象ファイル**: `StarlightUITests/`、`project.xcproj`、`xcshareddata/xcschemes/Starlight.xcscheme`
- **依存**: Step 2
- **テスト**: 空の UI テスト 1 件が `xcodebuild test -scheme Starlight` で通る
- **コミット**: `chore: #N UI テストのターゲットを足す`

### Step 5: CI を作る ⚠️
- **概要**: GitHub Actions でビルド・パッケージの単体テスト・UI テスト・Lint を流す。すべての PR と `main` へのプッシュで動かす。**標準のランナー**を使う（大きいランナーは公開リポジトリでも有料）。Xcode 27.2 が入った標準のランナーのラベルを確かめてから決める
- **対象ファイル**: `.github/workflows/ci.yml`
- **依存**: Step 3、Step 4
- **テスト**: この PR で CI の全ジョブが成功する。ジョブのログで、使ったランナーが標準のものであることを確かめる
- **コミット**: `ci: #N GitHub Actions でビルド・テスト・Lint を流す`

### Step 6: OAuth アプリの client ID を置く場所を作る
- **概要**: `Config/Starlight.xcconfig` に `GITHUB_CLIENT_ID` を置き、Info.plist 経由でアプリから読めるようにする。値は PR 8 までに作者が登録した OAuth アプリのものを入れる（公開してよい値）
- **対象ファイル**: `Config/Starlight.xcconfig`、`project.xcproj`、Info.plist の設定
- **依存**: Step 1
- **テスト**: ビルドした Info.plist に値が入っていることを確かめる
- **コミット**: `chore: #N OAuth アプリの client ID をビルド設定に置く`

### PR 2：Domain

### Step 7: 基本の型
- **概要**: `GitRepoID`、`GitRepo`（`fullName`・`owner`・`description`・`language`・`topics`・`forksCount`・`starCount`・`isStarred`）、`GitRepoOwner`（`login`・`avatarURL`）、`SearchQuery`（既定の検索語）、`AppError`
- **対象ファイル**: `Sources/Domain/GitRepo.swift` など、`Tests/DomainTests/`
- **依存**: PR 1
- **テスト**: `SearchQuery.default` の検索語と並び順、`AppError` の等値
- **コミット**: `feat: #N Domain の基本の型を追加`

### Step 8: スター数の計算
- **概要**: `StarCount.resolve(serverCount:serverIsStarred:isStarred:)`。負にならない
- **対象ファイル**: `Sources/Domain/StarCount.swift`、`Tests/DomainTests/StarCountTests.swift`
- **依存**: Step 7
- **テスト**: 4 通りの組み合わせと、0 件で矛盾したときに負にならないこと
- **コミット**: `feat: #N スター数の計算を追加`

### Step 9: 似ているリポジトリの選定
- **概要**: `GitRepoRecommender`。Jaccard 係数 → 言語 → スター数 → id。件数は引数
- **対象ファイル**: `Sources/Domain/GitRepoRecommender.swift`、`Tests/DomainTests/GitRepoRecommenderTests.swift`
- **依存**: Step 7
- **テスト**: 対象を除く、各段の優先順位、トピックが両方とも空のとき 0、件数に満たないとき、入力の順を変えても同じ結果
- **コミット**: `feat: #N 似ているリポジトリの選定を追加`

### Step 10: Repository のプロトコル
- **概要**: `GitRepoRepository`（`gitRepos`、`search(_:)`、`refresh()`、`gitRepo(id:)`、`setStarred(_:id:)`）と、検索の結果（`fresh` / `cached(reason:)`）
- **対象ファイル**: `Sources/Domain/GitRepoRepository.swift`
- **依存**: Step 7
- **テスト**: ビルドが通る（振る舞いは PR 3 の実装でテストする）
- **コミット**: `feat: #N GitRepoRepository のプロトコルを追加`

### Step 11: 用語集
- **概要**: `GitRepo` と Repository パターンの区別、スター数の土台と表示、段階 1 / 2 を `docs/glossary.md` に書く
- **対象ファイル**: `docs/glossary.md`
- **依存**: Step 7〜10
- **テスト**: リンクが実在するファイルを指す
- **コミット**: `docs: #N 用語集を追加`

### PR 3：Data（検索・キャッシュ・ローカルのスター）

### Step 12: DTO とデコード
- **概要**: 検索の応答（`total_count`・`items`）と、リポジトリ・オーナーの DTO。壊れた要素は飛ばしてログに残す。fixture は Swift の小さなリポジトリを模した**自作の JSON**（実在のデータを写さない）
- **対象ファイル**: `Sources/Data/DTO/`、`Sources/Data/GitRepoDecoder.swift`、`Tests/DataTests/Fixtures/search.json`
- **依存**: PR 2
- **テスト**: 全項目の変換、`description` / `language` が null、`topics` がない、壊れた要素を飛ばす、有効な要素がなければ `.decoding`
- **コミット**: `feat: #N 検索の応答の DTO とデコードを追加`

### Step 13: API クライアント
- **概要**: `GitHubAPIClient`。`Accept: application/vnd.github+json`、API のバージョンのヘッダ、15 秒のタイムアウト、`URLCache` を使わない。ステータスコードと `URLError` を `AppError` に変換する。403 / 429 で `x-ratelimit-remaining: 0` なら `.rateLimited(resetAt:)`
- **対象ファイル**: `Sources/Data/GitHubAPIClient.swift`、`Tests/DataTests/Support/StubURLProtocol.swift`
- **依存**: Step 12
- **テスト**: `URLProtocol` の Stub で、成功・各エラー・レート制限（リセット時刻の読み取り）・ヘッダ
- **コミット**: `feat: #N GitHub の API クライアントを追加`

### Step 14: 検索のデータソース
- **概要**: `SearchRemoteDataSource`。`q`・`sort=stars`・`order=desc` を組み立てて呼ぶ
- **対象ファイル**: `Sources/Data/SearchRemoteDataSource.swift`
- **依存**: Step 13
- **テスト**: 組み立てた URL のクエリ、生の JSON を返すこと
- **コミット**: `feat: #N 検索のデータソースを追加`

### Step 15: 検索結果のキャッシュ
- **概要**: `SearchResponseCache`。既定の検索語の結果だけを Caches の `search.json` にアトミックに書く
- **対象ファイル**: `Sources/Data/SearchResponseCache.swift`
- **依存**: Step 12
- **テスト**: 未保存なら nil、保存と読み込み、上書き、別のインスタンスから読める、既定の保存先
- **コミット**: `feat: #N 検索結果のキャッシュを追加`

### Step 16: ローカルのスターの保存先 ⚠️
- **概要**: `StarStore` プロトコル（`Data` の内部）と、SwiftData の `LocalStarStore`（`StarRecord`）。作れないときはメモリ上で続ける
- **対象ファイル**: `Sources/Data/LocalStarStore.swift`
- **依存**: PR 2
- **テスト**: 空、保存と読み込み、上書き、同じ保存先の別インスタンスから読める
- **コミット**: `feat: #N ローカルのスターの保存先を追加`

### Step 17: Repository の実装
- **概要**: `LiveGitRepoRepository`。検索（JSON の順）、既定の検索語ならキャッシュに保存、起動時の失敗はキャッシュへ切り替え、検索の失敗は今の一覧を残す、スターの楽観的更新と失敗時のロールバック、保存してあるスターを反映
- **対象ファイル**: `Sources/Data/LiveGitRepoRepository.swift`
- **依存**: Step 14〜16
- **テスト**: 元にしたアプリの Repository のテストと同じ観点（取得、キャッシュへの切り替え、エラー、スターのトグル・ロールバック・再取得後も残る、Observation の通知）に、検索語ごとのキャッシュの扱いを足す
- **コミット**: `feat: #N GitRepoRepository の実装を追加`

### Step 18: Repository の組み立て
- **概要**: `GitRepoRepositoryFactory`。ふだんの組み立てと、UI テスト用（fixture を返し、スターはメモリに保存）
- **対象ファイル**: `Sources/Data/GitRepoRepositoryFactory.swift`
- **依存**: Step 17
- **テスト**: UI テスト用は fixture を返し、起動のたびにスターのない状態から始まる
- **コミット**: `feat: #N Repository の組み立てを追加`

### PR 4：DesignSystem

### Step 19: 色・スターの表示・フローティングボタン
- **概要**: スターの色（黄色系、ライト / ダーク）、`StarBadge`（一覧の行の数とアイコン）、`FloatingStarButton`（`star` / `star.fill`、`symbolEffect`、VoiceOver でトグル）
- **対象ファイル**: `Sources/DesignSystem/`
- **依存**: PR 1
- **テスト**: プレビューで目視。アクセシビリティのラベルと値
- **コミット**: `feat: #N スターの色とボタンを追加`

### Step 20: RemoteImage
- **概要**: Kingfisher で表示サイズに縮小してキャッシュ。アバターは円形でも使える。失敗時は SF Symbols を重ねる
- **対象ファイル**: `Sources/DesignSystem/RemoteImage.swift`
- **依存**: PR 1
- **テスト**: ビルドで警告が出ないこと（strict concurrency）。プレビューで目視
- **コミット**: `feat: #N RemoteImage を追加`

### PR 5：一覧と検索

### Step 21: 一覧の ViewModel
- **概要**: `GitRepoListViewModel`。読み込み中 / 表示 / エラー、オフラインのバナー、プル更新、検索語の変更（0.5 秒待つ。空なら既定に戻す）、レート制限の表示
- **対象ファイル**: `Sources/FeaturesMVVM/GitRepoList/GitRepoListViewModel.swift`、`Tests/FeaturesMVVMTests/`
- **依存**: PR 2、PR 3（Stub は `FeaturesMVVMTests` に手書きする）
- **テスト**: 元にしたアプリの一覧の ViewModel と同じ観点に、検索（待つ、前の検索を取り消す、空で既定に戻る）とレート制限を足す。時計はプロトコルで差し替える
- **コミット**: `feat: #N 一覧の ViewModel を追加`

### Step 22: 一覧の画面
- **概要**: `GitRepoListView` と `GitRepoRow`（Equatable）、スケルトン、エラー画面、バナー、`.searchable`、String Catalog
- **対象ファイル**: `Sources/FeaturesMVVM/GitRepoList/`、`Resources/Localizable.xcstrings`
- **依存**: Step 21、PR 4
- **テスト**: エラーの文言のテスト。プレビューで目視
- **コミット**: `feat: #N 一覧の画面を追加`

### Step 23: アプリの組み立てと遷移 ⚠️
- **概要**: `CompositionRoot`、`AppNavigation`（選んだリポジトリと、詳細で積んだリポジトリ）、`RootView`（`NavigationSplitView`）。`-UITest` で UI テスト用の Repository を使う
- **対象ファイル**: `Starlight/CompositionRoot.swift`、`Sources/FeaturesMVVM/Navigation/`
- **依存**: Step 22
- **テスト**: `AppNavigation` の単体テスト。iPhone と iPad のシミュレータで一覧が出ることを確かめる
- **コミット**: `feat: #N アプリの組み立てと遷移を追加`

### Step 24: 実際の API で動かす
- **概要**: シミュレータで、既定の検索語の一覧、検索、オフライン（ネットワークを切る）、レート制限（短時間に検索を繰り返す）を確かめる。見つかった問題を直す
- **対象ファイル**: 問題があったところ
- **依存**: Step 23
- **テスト**: スクリーンショットで確認し、PR に貼る
- **コミット**: 直したものがあれば `fix: #N …`

### PR 6：詳細とスター

### Step 25: 詳細の ViewModel
- **概要**: `GitRepoDetailViewModel`。id で取り出す、似ているリポジトリ 2 件、スターのトグル（段階 1 は Repository を直接呼ぶ）、ハプティクス用の回数、エラーのアラート
- **対象ファイル**: `Sources/FeaturesMVVM/GitRepoDetail/GitRepoDetailViewModel.swift`
- **依存**: PR 5
- **テスト**: 元にしたアプリの詳細の ViewModel と同じ観点
- **コミット**: `feat: #N 詳細の ViewModel を追加`

### Step 26: 詳細の画面
- **概要**: 名前・オーナー・トピック・言語・スター数・フォーク数・説明・アバター・似ているリポジトリのカード、フローティングボタン、似ているリポジトリへの遷移
- **対象ファイル**: `Sources/FeaturesMVVM/GitRepoDetail/`
- **依存**: Step 25
- **テスト**: プレビューとシミュレータで目視。iPad で似ているリポジトリが詳細カラムに積まれる
- **コミット**: `feat: #N 詳細の画面を追加`

### Step 27: UI テスト
- **概要**: 「詳細でスター → 一覧に戻ると数と色が変わっている」
- **対象ファイル**: `StarlightUITests/StarFlowTests.swift`
- **依存**: Step 26
- **テスト**: UI テストが通る
- **コミット**: `test: #N スターが一覧に反映される UI テストを追加`

### PR 7：画像ビューア

### Step 28: 全画面表示 ⚠️
- **概要**: 元にしたアプリの `ZoomableImageViewer` と `ZoomableScrollView` を `DesignSystem` に写し、詳細のアバターから開く。Reduce Motion ではクロスフェード
- **対象ファイル**: `Sources/DesignSystem/ZoomableImageViewer.swift`、`ZoomableScrollView.swift`、詳細の画面
- **依存**: PR 6
- **テスト**: シミュレータの画面録画で、開く・閉じる・下スワイプ・Reduce Motion を確かめる
- **コミット**: `feat: #N アバターの全画面表示を追加`

### PR 8：ログイン（段階 2）

### Step 29: トークンの保存先
- **概要**: `TokenStore` プロトコル（`Domain`）と、Keychain の実装（`Data`）。アクセストークン・その期限・リフレッシュトークン・その期限を 1 組（`AuthCredential`）にして、Keychain の 1 項目に保存する（ADR 0011）
- **対象ファイル**: `Sources/Domain/AuthCredential.swift`、`Sources/Domain/TokenStore.swift`、`Sources/Data/Auth/KeychainClient.swift`、`Sources/Data/Auth/KeychainTokenStore.swift`
- **依存**: PR 1
- **テスト**: 保存・読み込み・上書き・削除・Keychain のエラーと壊れたデータの扱い。パッケージのテストは Keychain の権限がないプロセスで動く（`errSecMissingEntitlement`）ため、`SecItem` の呼び出しを `KeychainClient` の後ろに置き、メモリ上の偽物で確かめる。本物の Keychain は Step 35 で確かめる
- **コミット**: `feat: #N トークンの保存先を Keychain に追加`

### Step 30: Device Flow のクライアント
- **概要**: `DeviceFlowClient`。`POST /login/device/code`、`POST /login/oauth/access_token`。エラーコード（`authorization_pending`・`slow_down`・`expired_token`・`access_denied`）を型にする。応答の `expires_in`・`refresh_token`・`refresh_token_expires_in` を読む。リフレッシュトークンでの更新（`grant_type=refresh_token`）も持つ
- **対象ファイル**: `Sources/Domain/DeviceFlow.swift`（`DeviceAuthorization`・`DeviceTokenPollResult`・`DeviceFlowService`。Step 33 のユースケースが Domain から使うため）、`Sources/Data/Auth/DeviceFlowClient.swift`
- **依存**: Step 13
- **テスト**: `URLProtocol` の Stub で、各応答の変換（期限は受け取った時刻からの時刻にする）。更新で送るパラメータ。どのリクエストにも `client_secret` がないこと
- **コミット**: `feat: #N Device Flow のクライアントを追加`

### Step 31: AuthRepository
- **概要**: `AuthRepository` プロトコル（`Domain`、ログイン状態）と実装（`Data`）。起動時に Keychain のトークンで `GET /user` を呼び、401 ならトークンを消す。401 以外の失敗（オフラインなど）ではトークンを残し、ユーザーなしのログイン状態（`.signedIn(nil)`）にする。`GitHubAPIClient` にアクセストークンを渡せるようにする
- **対象ファイル**: `Sources/Domain/GitHubUser.swift`、`Sources/Domain/AuthRepository.swift`、`Sources/Data/Auth/UserRemoteDataSource.swift`、`Sources/Data/Auth/LiveAuthRepository.swift`、`Sources/Data/Remote/GitHubAPIClient.swift`
- **依存**: Step 29、Step 30
- **テスト**: 起動時のログイン状態の復元、401 でログアウト状態になる
- **コミット**: `feat: #N AuthRepository を追加`

### Step 32: トークンの更新
- **概要**: `AuthRepository` に `authorized(_:)` を足す。アクセストークンを使う操作をこれで包むと、期限の 5 分前なら先に更新し、401 のときは 1 回だけ更新してやり直す。起動時の `GET /user` もこれを通す。更新は同時に 1 つだけ走らせ、走っている更新があればその結果を待つ。新しい 1 組を保存してから使う。更新が拒否されたら、ログアウト状態にする（ADR 0011）
- **対象ファイル**: `Sources/Domain/AuthRepository.swift`、`Sources/Data/Auth/LiveAuthRepository.swift`
- **依存**: Step 31
- **テスト**: 時計を差し替えて、期限前は更新しない・5 分前なら更新する。同時に 2 回求めても更新は 1 回。401 で 1 回だけ更新する。拒否でログアウト状態になる。保存に失敗したときの扱い
- **コミット**: `feat: #N トークンの更新を追加`

### Step 33: SignInUseCase と SignOutUseCase
- **概要**: ポーリング（`interval` を守る、`slow_down` で延ばす、期限切れ・拒否で終わる、取り消せる、通信の失敗では終えずに期限まで続ける）、トークンの保存、ユーザーの取得。画面はまず `requestCode()` でコードを受け取って見せ、次に `waitForAuthorization(_:)` で許可を待つ。ログアウトは今はトークンを消すだけで、スター状態を消すのは PR 9 で足す
- **対象ファイル**: `Sources/Domain/UseCases/SignInUseCase.swift`、`SignOutUseCase.swift`、`Tests/DomainTests/SignInUseCaseTests.swift`、`SignOutUseCaseTests.swift`、`Tests/DomainTests/Support/AuthStubs.swift`
- **依存**: Step 31
- **テスト**: 時計を差し替えて待たずに、ポーリングの間隔・延長・終了・取り消し・通信の失敗のあとも続けること
- **コミット**: `feat: #N ログインとログアウトのユースケースを追加`

### Step 34: ログインの画面
- **概要**: `SignInViewModel` とシート（`user_code` の表示とコピー、`verification_uri` を開くボタン、待っている間の表示、期限切れのやり直し）。ナビゲーションバーのアカウントのボタン（ログイン / ログアウト）
- **対象ファイル**: `Sources/FeaturesMVVM/SignIn/`（`SignInViewModel`・`SignInSheet`・`AccountViewModel`・`AccountButton`）、`Sources/FeaturesMVVM/RootView.swift`、`Sources/FeaturesMVVM/Preview/PreviewAuth.swift`、`Sources/Data/Auth/AuthFactory.swift`（UI テスト用の組み立てを含む）、`Starlight/CompositionRoot.swift`、`Tests/FeaturesMVVMTests/SignInViewModelTests.swift`・`AccountViewModelTests.swift`
- **依存**: Step 33
- **テスト**: ViewModel の状態遷移。プレビューで目視
- **コミット**: `feat: #N ログインの画面を追加`

### Step 35: 実際の GitHub でログインする ⚠️
- **概要**: 作者が登録した OAuth アプリ（Device Flow を有効にしたもの）の client ID で、シミュレータからログイン・ログアウトする
- **対象ファイル**: 問題があったところ
- **依存**: Step 34、Step 6（client ID）
- **テスト**: ログイン → アプリを起動し直してもログインしたまま → ログアウト。作者の GitHub の「Authorized OAuth Apps」にアプリが出る。保存した期限を過去にずらして起動し、client secret なしで更新できること（ADR 0011 の「確かめること」）。起動し直してもログインしたままであることで、本物の Keychain への保存を確かめる（Step 29）
- **コミット**: 直したものがあれば `fix: #N …`

### PR 9：スターを GitHub API へ（段階 2）

### Step 36: スター状態の確認
- **概要**: `StarStatusChecker`。リポジトリごとに `GET /user/starred/{owner}/{repo}`（204 / 404）。同時に投げる数を絞る。1 件の通信は `GitHubStarStatusRemoteDataSource` に分け、まとめて確かめる処理（同時数・失敗の扱い）を通信から切り離してテストする。トークンは `AuthRepository.authorized` から受け取る（更新の決まりを通す）
- **対象ファイル**: `Sources/Data/Star/StarStatusRemoteDataSource.swift`、`Sources/Data/Star/StarStatusChecker.swift`、`Tests/DataTests/StarStatusRemoteDataSourceTests.swift`、`StarStatusCheckerTests.swift`
- **依存**: PR 8
- **テスト**: 204 / 404 / その他のエラー、同時数の上限、未ログインでは確かめない、1 件の失敗は外すだけ、401・レート制限で残りを投げない
- **コミット**: `feat: #N スター状態の確認を追加`

### Step 37: GitHub のスターの保存先
- **概要**: `GitHubStarService`（`PUT` / `DELETE /user/starred/{owner}/{repo}`、`Content-Length: 0`）。`StarStore` と同じ形で `LiveGitRepoRepository` に差し替えられるようにする。`GitHubAPIClient` に、本文のない PUT・DELETE を送る `send(_:path:accessToken:)` を足す。付け外しは非同期でトークンと `owner/repo` が要るので、`StarStore` とは別の `StarService` プロトコルにし、Repository への組み込みは Step 38 で行う
- **対象ファイル**: `Sources/Data/Star/GitHubStarService.swift`、`Sources/Data/Remote/GitHubAPIClient.swift`、`Tests/DataTests/GitHubStarServiceTests.swift`、`GitHubAPIClientTests.swift`
- **依存**: Step 36
- **テスト**: 送るメソッドとパス、204 で成功、401 で `.unauthorized`
- **コミット**: `feat: #N GitHub のスターの保存先を追加`

### Step 38: Repository を差し替える
- **概要**: ふだんの組み立てで、スターの保存先を `GitHubStarService` に、スター状態を `StarStatusChecker` に替える。ログアウトしたらスター状態を消す。UI テスト用は `LocalStarStore` のまま
  - `StarStore` を「スター状態を読む・保存する」非同期の形にし、端末版（`LocalStarStore`）と GitHub 版（`GitHubStarStore`。`StarStatusChecker` と `GitHubStarService` を組み合わせる）の 2 つが実装する。Repository はこのプロトコルだけを見る（作者と決めた案 A）
  - 読んだスター状態が GitHub のスター数に含まれるか（`isCountedInStarCount`）で、スター数の数え方を切り替える（ADR 0006）
  - 一覧は先に出し、スター状態は検索のあとに読んでから反映する。読み直しが終わったら、保存中でない自分の操作は捨てて保存先の状態を正とする。消去のあとに届いた古い読み込みの結果は使わない
  - `GitRepoRepository` に `reloadStarStates()`（ログインしたとき）と `clearStarStates()`（ログアウトしたとき）を足し、`SignInUseCase`・`SignOutUseCase` から呼ぶ
- **対象ファイル**: `Sources/Data/GitRepoRepositoryFactory.swift`、`LiveGitRepoRepository.swift`、`Sources/Data/Star/StarStore.swift`・`LocalStarStore.swift`・`GitHubStarStore.swift`、`Sources/Domain/GitRepoRepository.swift`、`Sources/Domain/UseCases/SignInUseCase.swift`・`SignOutUseCase.swift`、`Starlight/CompositionRoot.swift`、各テストと Stub
- **依存**: Step 37
- **テスト**: Repository のテストに、ログイン中のスター状態の反映とログアウトでの消去を足す。`GitHubStarStore` の単体テスト、ユースケースからの読み直し・消去の呼び出し
- **コミット**: `feat: #N スターの保存先を GitHub API に差し替える`

### Step 39: ToggleStarUseCase ⚠️
- **概要**: ログインを確かめ、未ログインなら `.unauthorized` を返す。詳細の ViewModel を、Repository を直接呼ぶ形からこのユースケースを呼ぶ形に替え、`.unauthorized` でログインのシートを出す
  - トークンが無効になって `.unauthorized` が返ったときも、アラートではなくログインのシートを出す。シートはルート画面が持つので、詳細の画面は `onSignInRequired` で知らせる
  - UI テストはスターの付け外しにログインが要るので、起動引数 `-UITestSignedIn` でダミーの認証情報を入れてログインの状態から始める（`-UITest` だけなら今までどおり未ログイン）
- **対象ファイル**: `Sources/Domain/UseCases/ToggleStarUseCase.swift`、詳細の ViewModel と画面、`RootView.swift`、`Sources/Data/Auth/AuthFactory.swift`、`Starlight/CompositionRoot.swift`・`StarlightApp.swift`、`StarlightUITests/StarFlowTests.swift`
- **依存**: Step 38、Step 34
- **テスト**: ユースケースの単体テスト、詳細の ViewModel のテストの更新（未ログイン・トークンの失効でログインを求める）
- **コミット**: `feat: #N スターの付け外しをユースケースに移す`

### Step 40: 段階 2 の振り返り
- **概要**: 段階 1 → 2 で変えたファイルを `git diff --stat` で数え、画面の層で変えたところとその理由を ADR 0004 の「影響」に書く
- **対象ファイル**: `docs/adr/0004-staged-star-migration.md`
- **依存**: Step 39
- **テスト**: 書いた差分の数が `git diff --stat` と合う
- **コミット**: `docs: #N スターの差し替えで変えたところを ADR 0004 に記録`

### PR 10：仕上げと README

### Step 41: Dynamic Type・VoiceOver・ダークモードの点検
- **概要**: 最大の文字サイズでのレイアウト、VoiceOver のラベル、ダークモード、iPad の確認。アクセシビリティの監査（`performAccessibilityAudit`）
- **対象ファイル**: 問題があったところ
- **依存**: PR 9
- **テスト**: スクリーンショットで確認
- **コミット**: `fix: #N …`

### Step 42: スクリーンショット
- **概要**: iPhone / iPad × ライト / ダークで撮る。写るのは公開リポジトリの情報だけにする
- **対象ファイル**: `docs/screenshots/`
- **依存**: Step 41
- **テスト**: 目で確認
- **コミット**: `docs: #N スクリーンショットを追加`

### Step 43: README
- **概要**: 動かし方（OAuth アプリの登録を含む）、設計の概要、学んだこと（とくに段階 1 → 2 の差分とユースケースの置き方）、採用しなかった案、今後（TCA 版、ページネーション）
- **対象ファイル**: `README.md`
- **依存**: Step 42
- **テスト**: リンクと画像が実在するファイルを指す
- **コミット**: `docs: #N README を書く`

### PR 11：TCA 版の設計と計画

TCA 版の設計は [設計書](design.md) §12、[ADR 0012](adr/0012-adding-tca.md)・[0013](adr/0013-tca-dependency-clients.md)・[0014](adr/0014-shared-views-in-design-system.md)。

### Step 44: TCA 版の設計と計画を書く
- **概要**: ADR 0012〜0014、設計書 §12、この計画の PR 11〜18、CLAUDE.md・README の TCA 版の記述を書く
- **対象ファイル**: `docs/adr/0012-adding-tca.md`、`docs/adr/0013-tca-dependency-clients.md`、`docs/adr/0014-shared-views-in-design-system.md`、`docs/design.md`、`docs/implementation_plan.md`、`CLAUDE.md`、`README.md`
- **依存**: PR 10
- **テスト**: リンクが実在するファイルを指す。元にしたアプリの言葉が残っていないことを grep で確かめる
- **コミット**: `docs: #N TCA 版の設計と実装計画を書く`

### PR 12：TCA 版の土台

### Step 45: TCA を足し、`FeaturesTCA` を作る ⚠️
- **概要**: `Package.swift` に `swift-composable-architecture`（`from: "1.26.2"`）と、`FeaturesTCA`・`FeaturesTCATests` を足す。仮の Reducer を 1 つ作り、MainActor をデフォルトにしたまま `@Reducer`・`@ObservableState` が通るかを確かめる。コマンドラインで `-skipMacroValidation` が要るかも確かめ、結果を ADR 0012 と CLAUDE.md のコマンドに書く
- **対象ファイル**: `Packages/StarlightKit/Package.swift`、`Packages/StarlightKit/Sources/FeaturesTCA/`、`Packages/StarlightKit/Tests/FeaturesTCATests/`、`docs/adr/0012-adding-tca.md`、`CLAUDE.md`、`README.md`（実行時の依存の記述）
- **依存**: PR 11
- **テスト**: 仮の Reducer の `TestStore` のテスト 1 件と、既存のパッケージのテストが通る
- **コミット**: `chore: #N TCA を足して FeaturesTCA を作る`

### Step 46: App ターゲット `StarlightTCA` と UI テストのターゲットを作る ⚠️
- **概要**: `project.xcproj` に `StarlightTCA`（バンドル ID `io.github.muratatakashi.StarlightTCA`、xcconfig は MVVM 版と同じもの）と `StarlightTCAUITests` を足す。共有スキーム `StarlightTCA.xcscheme` を作る。UI テストのソースは `StarlightUITests` のものを両方のターゲットに入れる。アプリは仮の画面を出す
- **対象ファイル**: `Starlight.xcodeproj/project.xcproj`、`Starlight.xcodeproj/xcshareddata/xcschemes/StarlightTCA.xcscheme`、`StarlightTCA/`、`CLAUDE.md`
- **依存**: Step 45
- **テスト**: `xcodebuild build` が `StarlightTCA` スキームで通る。MVVM 版のビルドと UI テストが今までどおり通る
- **コミット**: `chore: #N TCA 版のアプリと UI テストのターゲットを作る`

### Step 47: CI に TCA 版を足す
- **概要**: CI のワークフローに、TCA 版のアプリのビルドを足す（`build-for-testing`。UI テストは画面ができる Step 59 で `test` に切り替える）。`-skipMacroValidation` を付ける。Lint と format の対象に `StarlightTCA` を足す
- **対象ファイル**: `.github/workflows/ci.yml`、`.swiftlint.yml`、`CLAUDE.md`
- **依存**: Step 46
- **テスト**: PR の CI が通る
- **コミット**: `chore: #N CI で TCA 版をビルドしてテストする`

### PR 13：共通の見た目を DesignSystem へ

### Step 48: 一覧の行とアバターのボタンを移す
- **概要**: `GitRepoRow`・`OwnerAvatarButton` を `DesignSystem` に移して `public` にする。使う文字列を `DesignSystem` の String Catalog に移す（ADR 0014）
- **対象ファイル**: `Packages/StarlightKit/Sources/DesignSystem/`、`Packages/StarlightKit/Sources/FeaturesMVVM/`、両方の `Localizable.xcstrings`
- **依存**: PR 11
- **テスト**: パッケージのテストと MVVM 版の UI テストが今までどおり通る。一覧と詳細のスクリーンショットを移す前と見比べる
- **コミット**: `refactor: #N 一覧の行とアバターのボタンを DesignSystem に移す`

### Step 49: バナーを文言で受け取る形にして移す
- **概要**: `StatusBanner` を、`AppError` ではなくアイコン・見出し・本文を受け取る形に変えて `DesignSystem` に移す。`AppError` からの変換は `FeaturesMVVM` に残す
- **対象ファイル**: `Packages/StarlightKit/Sources/DesignSystem/StatusBanner.swift`、`Packages/StarlightKit/Sources/FeaturesMVVM/GitRepoList/`
- **依存**: Step 48
- **テスト**: 同上。オフライン・レート制限のバナーを見比べる
- **コミット**: `refactor: #N バナーを文言で受け取る形にして DesignSystem に移す`

### PR 14：TCA の依存クライアント

### Step 50: 依存クライアントを作る
- **概要**: `GitRepoClient`・`AuthClient`・`SignInClient`・`SignOutClient`・`ToggleStarClient` を `@DependencyClient` で作る。テスト用の値（呼ぶと失敗するもの）とプレビュー用の値を用意する（ADR 0013）
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/Clients/`
- **依存**: Step 45
- **テスト**: テスト用の値で、`AsyncStream` から流した値を受け取れることを確かめる
- **コミット**: `feat: #N TCA の依存クライアントを作る`

### Step 50a: Domain の値の型を nonisolated にする（計画の外）
- **概要**: Step 50 の作業中に、`Domain` の値の型の `Equatable` などの準拠が MainActor に属していて、nonisolated の Reducer の `State` に入れられないと分かった。`Domain` の `struct`・`enum` に `nonisolated` を付ける（ADR 0016）。振る舞いは変えない
- **対象ファイル**: `Packages/StarlightKit/Sources/Domain/`、`docs/adr/0016-nonisolated-domain-values.md`、`docs/design.md`、`CLAUDE.md`
- **依存**: Step 45
- **テスト**: パッケージのテストと MVVM 版の UI テストが今までどおり通る。TCA 版のビルドが通る。`[GitRepo]` を `State` に持つ一時的な Reducer がビルドできる（一時ファイルはコミットしない）
- **コミット**: `refactor: #N Domain の値の型を nonisolated にする`

### Step 51: 本物のクライアントを組み立てる ⚠️
- **概要**: `StarlightTCA` の `CompositionRoot` で、`Data` の実装を MainActor の箱に入れ、クライアントのクロージャから呼ぶ。`gitRepos` と `state` の変化を `Observations` で `AsyncStream` に流す。起動引数 `-UITest`・`-UITestSignedIn` を MVVM 版と同じに扱う
- **対象ファイル**: `StarlightTCA/CompositionRoot.swift`、`StarlightTCA/LiveClients.swift`
- **依存**: Step 46、Step 50
- **テスト**: アプリのビルドが通る。仮の画面で、一覧の件数が出ることをシミュレータで確かめる。`Domain`・`Data` に差分がないことを `git diff --stat` で確かめる
- **コミット**: `feat: #N TCA 版で本物のクライアントを組み立てる`

### PR 15：TCA 版の一覧と検索

### Step 52: 一覧の Reducer
- **概要**: `GitRepoListFeature`。最初の検索、購読して写す、検索語の変更（0.5 秒待ち、前の検索は取り消す）、プル更新、キャッシュのバナー、エラー画面とリトライ
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/GitRepoList/GitRepoListFeature.swift`、`Packages/StarlightKit/Tests/FeaturesTCATests/GitRepoListFeatureTests.swift`
- **依存**: Step 50
- **テスト**: `TestStore` と `TestClock` で、MVVM 版の一覧の ViewModel のテストと同じ場面を確かめる
- **コミット**: `feat: #N TCA 版の一覧の Reducer`

### Step 53: 一覧の画面
- **概要**: `GitRepoListView`（TCA 版）。スケルトン・行・バナー・エラー画面・検索バー・プル更新。`AppError` の文言を `FeaturesTCA` に置く
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/GitRepoList/`、`Packages/StarlightKit/Sources/FeaturesTCA/Common/AppError+Message.swift`、`Packages/StarlightKit/Sources/FeaturesTCA/Resources/Localizable.xcstrings`
- **依存**: Step 49、Step 52
- **テスト**: プレビューとシミュレータで確認
- **コミット**: `feat: #N TCA 版の一覧の画面`

### Step 54: アプリの Reducer と遷移 ⚠️
- **概要**: `AppFeature` と `RootView`（TCA 版）。`NavigationSplitView` と、詳細カラムの `StackState`。起動時のログインの復元。詳細はまだ仮の画面（id だけを持つ `GitRepoDetailFeature`）。本物の依存は App ターゲットで `liveValue` として定義する（ADR 0017。作業中に決めた）
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/App/`、`Packages/StarlightKit/Sources/FeaturesTCA/GitRepoDetail/`、`Packages/StarlightKit/Sources/FeaturesTCA/Exports.swift`、`Packages/StarlightKit/Package.swift`、`StarlightTCA/`、`docs/adr/0017-tca-live-values-in-app.md`、`docs/design.md`、`CLAUDE.md`
- **依存**: Step 51、Step 53
- **テスト**: `AppFeature` の `TestStore` のテスト。iPhone と iPad のシミュレータで一覧から仮の詳細へ移れる
- **コミット**: `feat: #N TCA 版のアプリの組み立てと遷移`

### PR 16：TCA 版のログイン

### Step 55: ログインとアカウントの Reducer
- **概要**: `SignInFeature`（コードの要求、許可を待つ、キャンセル、期限切れのやり直し）と `AccountFeature`（状態の購読、ログアウト）。手順は `SignInClient` 越しに `Domain` のユースケースに任せる
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/SignIn/`、`Packages/StarlightKit/Tests/FeaturesTCATests/`
- **依存**: Step 54
- **テスト**: `TestStore` で、MVVM 版のログインの ViewModel のテストと同じ場面を確かめる
- **コミット**: `feat: #N TCA 版のログインの Reducer`

### Step 56: ログインのシートとアカウントのボタン
- **概要**: シートとナビゲーションバーのボタン。`AppFeature` からシートを出す
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/SignIn/`、`Packages/StarlightKit/Sources/FeaturesTCA/App/`
- **依存**: Step 55
- **テスト**: シミュレータで、本物の GitHub でログインとログアウトができる（許可は作者が行う）
- **コミット**: `feat: #N TCA 版のログインの画面`

### PR 17：TCA 版の詳細とスター

### Step 57: 詳細の Reducer
- **概要**: `GitRepoDetailFeature`。購読して写す、似ているリポジトリ、スターのボタン（未ログインならログインのシートを求める、失敗したらアラート）、見つからないとき
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/GitRepoDetail/`、`Packages/StarlightKit/Tests/FeaturesTCATests/`
- **依存**: Step 55
- **テスト**: `TestStore` で、MVVM 版の詳細の ViewModel のテストと同じ場面を確かめる
- **コミット**: `feat: #N TCA 版の詳細の Reducer`

### Step 58: 詳細の画面
- **概要**: `GitRepoDetailView`（TCA 版）。フローティングのスターのボタン、アバターの全画面表示、似ているリポジトリへの遷移（iPad では詳細カラムに積む）
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/GitRepoDetail/`
- **依存**: Step 57
- **テスト**: iPhone と iPad のシミュレータで、スターの付け外しが一覧に反映される
- **コミット**: `feat: #N TCA 版の詳細の画面`

### Step 59: UI テスト
- **概要**: 共有した `StarFlowTests`・`AccessibilityAuditTests` を `StarlightTCA` で通す。識別子が足りなければ TCA 版の画面に足す。CI の TCA 版のジョブを `build-for-testing` から `test` に切り替える
- **対象ファイル**: `Packages/StarlightKit/Sources/FeaturesTCA/`、`.github/workflows/ci.yml`、`CLAUDE.md`、必要なら `StarlightUITests/`
- **依存**: Step 58
- **テスト**: 2 つのアプリの UI テストがどちらも通る
- **コミット**: `test: #N TCA 版で UI テストを通す`

### PR 18：TCA 版の仕上げと README

### Step 60: Dynamic Type・VoiceOver・ダークモードの点検
- **概要**: Step 41 と同じ点検を TCA 版で行う
- **対象ファイル**: 問題があったところ
- **依存**: PR 17
- **テスト**: スクリーンショットで確認
- **コミット**: `fix: #N …`

### Step 61: 下の層を変えたかの振り返り
- **概要**: PR 12〜17 で `Domain`・`Data`・`DesignSystem` を変えたところを `git diff --stat` で数え、理由を ADR 0001 の「影響」に書く
- **対象ファイル**: `docs/adr/0001-module-structure.md`
- **依存**: Step 60
- **テスト**: 書いた差分の数が `git diff --stat` と合う
- **コミット**: `docs: #N TCA 版を足して変えた下の層を ADR 0001 に記録`

### Step 62: README
- **概要**: TCA 版の動かし方、MVVM 版との比べ（状態の持ち方・依存の渡し方・テストの書き方・コードの量）、学んだこと、採用しなかった案を足す
- **対象ファイル**: `README.md`
- **依存**: Step 61
- **テスト**: リンクと画像が実在するファイルを指す
- **コミット**: `docs: #N README に TCA 版を書く`

## 並行して進められる作業

- PR 4（DesignSystem）は PR 2・3 と並行できる
- PR 8 の Step 29〜30 は PR 3 のあとならいつでも始められる
- Step 6（client ID の置き場所）と、作者による OAuth アプリの登録は、PR 8 までに済めばよい
- PR 13（共通の見た目）は PR 12・14 と並行できる。Step 53 までに済めばよい
- PR 14 の Step 50 は Step 45 のあとならいつでも始められる

## リスクのあるステップ

| ステップ | リスク | 外れたときの方針 |
| --- | --- | --- |
| 1・2・4 | JSON 形式のプロジェクトファイルを手で作る・編集する | 2 回失敗したら、作者に Xcode の画面で作ってもらう |
| 5 | Xcode 27.2 が入った標準のランナーがない | 手動実行だけにするか、Xcode の版を CI で選べる範囲に合わせる。決めたことを ADR に残す |
| 16 | SwiftData とデフォルト MainActor の組み合わせ | 元にしたアプリと同じ形（`@Model` を `Data` に閉じ込める）にする |
| 23 | 畳まれた `NavigationSplitView` の中の `NavigationStack` | 元にしたアプリで動いた形を写す |
| 28 | 自前の開閉アニメーションを、アバター（正方形・円形）に合わせる | 縦横比 1:1 で枠を作る。角丸の扱いを変える |
| 35 | 作者の OAuth アプリの準備ができていない | PR 8 の Step 34 までは Stub で進め、Step 35 だけ後回しにする |
| 35 | OAuth アプリでは client secret なしでトークンを更新できない | 更新に失敗したらログアウトする動きのまま出し、8 時間ごとのログインになることを ADR 0011 に追記して作者に相談する |
| 39 | 段階 2 で画面の層（詳細の ViewModel）を変えることになる | 想定した変更として ADR 0004 に記録する（Step 40） |
| 45 | TCA のマクロが、MainActor をデフォルトにしたモジュールで通らない | `FeaturesTCA` だけ既定の分離に戻し、ADR 0012 に理由を追記する |
| 46 | JSON 形式のプロジェクトファイルに、2 つ目のアプリと UI テストのターゲットを足す | 2 回失敗したら、作者に Xcode の画面で作ってもらう |
| 51 | MainActor の Repository を `Sendable` なクロージャから呼ぶ・`Observations` で変化を流す | 箱の形を変えて試す。`Domain`・`Data` を変える必要が出たら ADR 0013 に記録してから変える |
| 54 | `NavigationSplitView` の詳細カラムに `StackState` を置く | MVVM 版の `AppNavigation` と同じ形（詳細カラムに `NavigationStack`）にそろえ、TCA の `NavigationStack(path:)` に載せる |

## 進捗

- [x] PR 1：プロジェクト設定（Step 1〜6）
- [x] PR 2：Domain（Step 7〜11）
- [x] PR 3：Data（Step 12〜18）
- [x] PR 4：DesignSystem（Step 19〜20）
- [x] PR 5：一覧と検索（Step 21〜24）
- [x] PR 6：詳細とスター（Step 25〜27）
- [x] PR 7：画像ビューア（Step 28）
- [x] PR 8：ログイン（Step 29〜35）
- [x] PR 9：スターを GitHub API へ（Step 36〜40）
- [x] PR 10：仕上げと README（Step 41〜43）
- [ ] PR 11：TCA 版の設計と計画（Step 44）
- [ ] PR 12：TCA 版の土台（Step 45〜47）
- [ ] PR 13：共通の見た目を DesignSystem へ（Step 48〜49）
- [ ] PR 13a：MVVM 版の依存を ScreenFactory で渡す（計画の外。ADR 0015）
- [ ] PR 14：TCA の依存クライアント（Step 50〜51）
- [ ] PR 15：TCA 版の一覧と検索（Step 52〜54）
- [ ] PR 16：TCA 版のログイン（Step 55〜56）
- [ ] PR 17：TCA 版の詳細とスター（Step 57〜59）
- [ ] PR 18：TCA 版の仕上げと README（Step 60〜62）
