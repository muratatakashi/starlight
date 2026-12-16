# 0015. MVVM 版の依存を画面ごとにまとめ、画面は ScreenFactory で作る

- ステータス: 採用
- 日付: 2026-12-16
- 関連: [ADR 0001](0001-module-structure.md)、[ADR 0002](0002-single-source-of-truth.md)、[ADR 0003](0003-use-cases-where-needed.md)、[設計書](../design.md) §2

## 背景

MVVM 版の `RootView` は、`GitRepoRepository`・`AppNavigation`・`AuthRepository`・ログイン・ログアウト・スターのユースケースの 6 つを `init` で受け取り、一覧・詳細・アカウントの ViewModel を自分で作っていた。

- 依存を 1 つ足すたびに、`RootView` の `init`・`StarlightApp`・プレビューの 3 か所が変わる
- `RootView` は「どの画面を出すか」に加えて、「どの画面がどの依存で作られるか」まで知っている
- `CompositionRoot` は依存を `internal` のプロパティで外に見せていて、App の誰からでも Repository に触れる

## 決定

- `FeaturesMVVM` に protocol `ScreenFactory` を置く。一覧（`makeList(selection:)`）・詳細（`makeDetail(id:onSignInRequired:)`）・ログインのシート（`makeSignInSheet()`）を作り、それぞれ具体的な画面の型を返す
- 画面ごとの依存を struct にまとめる：`GitRepoListDependencies`・`GitRepoDetailDependencies`・`SignInDependencies`・`AccountDependencies`。ViewModel を作る処理もここに置く（`internal`）。画面は `public` にし、入口の `init(dependencies:…)` を持つ
- `RootView(factory:navigation:)` にする。`RootView` は ViewModel を作らず、画面は Factory に頼むだけ
- ログインの状態（`AccountViewModel`）は、一覧のツールバー・ログインのシート・ログアウト失敗のアラート・詳細のスターをまたいで使う。そのため画面にはせず、`RootView` が `ScreenFactory.account` から作って持つ
- 一覧の ViewModel は、画面が自分の `@State` で持つ（今までは `RootView` の `@State` から `@Bindable` で受け取っていた）
- App ターゲットの `CompositionRoot` が `ScreenFactory` を実装する。依存は `private` にして、外からは画面越しにだけ使う。一覧と詳細には同じ `GitRepoRepository` を渡す（ADR 0002）

## 理由

- **依存を足すときに触る場所が決まる**：その画面の `〜Dependencies` と `CompositionRoot` だけを変える。`RootView` の `init` は変わらない
- **組み立ては App だけ**：どの実装を使うかを決めるのは `CompositionRoot` だけ、という ADR 0001 の約束を、画面の生成まで広げる。`FeaturesMVVM` は protocol と画面の入口を宣言するだけになる
- **型が具体的**：Factory は具体的な画面の型を返すので、associatedtype も `AnyView` も要らない。ViewModel は `internal` のまま外に出ない
- **ライブラリは要らない**：依存は 5 つで、手で書いても数行。渡し忘れはコンパイル時に分かる（設計書 §2 の DI の方針のまま）
- **ログインの状態だけ例外にする**：画面にすると、シートとアラートの出し入れを画面をまたいでつなぐ仕組みが要る。持ち主を `RootView` に 1 つ残すほうが、状態の持ち主がはっきりする

## 気をつけること

- `makeList` は `RootView` の `body` が評価されるたびに呼ばれ、そのたびに ViewModel が作られる。画面の `@State` には最初に作ったものが残るので、表示は変わらない。ViewModel の `init` は依存を受け取るだけで、通信などの副作用を持たないこと
- TCA 版は、この Factory を使わない。依存は依存クライアントで渡す（ADR 0013）

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| 今のまま `RootView` に依存を並べる | 依存が増えるたびに `RootView`・App・プレビューが変わる。`RootView` が画面の作り方まで知る |
| Factory を `FeaturesMVVM` の具体的な struct にし、ViewModel を返す | 組み立てが `FeaturesMVVM` に入り、ViewModel を `public` にすることになる |
| Factory が `AnyView` を返す | 型が消えて、プレビューやテストで何が返ったか分からなくなる。具体的な型で足りる |
| アカウントも画面として Factory が作る | ツールバー・シート・アラート・詳細のスターをつなぐ仕組みが要り、状態の持ち主がぼやける |
| DI ライブラリ（swift-dependencies など）を使う | 依存は 5 つで、手で書いて足りる。TCA 版の比較対象として、MVVM 版はライブラリなしの形を残したい |
