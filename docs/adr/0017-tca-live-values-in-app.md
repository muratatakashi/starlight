# 0017. TCA 版の本物の依存は、App ターゲットで `liveValue` として定義する

- ステータス: 採用
- 日付: 2026-12-16
- 関連: [ADR 0002](0002-single-source-of-truth.md)、[ADR 0012](0012-adding-tca.md)、[ADR 0013](0013-tca-dependency-clients.md)、[設計書](../design.md) §12

## 背景

ADR 0013 で、依存クライアント（`GitRepoClient` など）を `FeaturesTCA` に置き、`TestDependencyKey`（テスト用の値とプレビュー用の値）に準拠させた。本物の値は App ターゲット `StarlightTCA` の CompositionRoot で組み立てる（Step 51 で `LiveClients` として作った）。

Step 54 で、この本物の値を Store の `@Dependency` に届ける必要が出た。ところが App ターゲットは TCA を import しない決まり（ADR 0012）なので、App で `Store` を作ったり `withDependencies` で差し替えたりできない。

最初は、`FeaturesTCA` に公開のクライアントの束（`AppClients`）と、それを受け取る画面（`AppView(clients:)`）を置き、画面の中で Store に差し込む形を考えた。

## 決定

- **本物の値は `liveValue` にする**：App ターゲットで、各クライアントを `DependencyKey` に準拠させ、`liveValue` を定義する（swift-dependencies の「インターフェースと実装を分ける」書き方）。アプリを動かしたときの `@Dependency` は、この値になる
- **`Dependencies` だけを App に見せる**：`FeaturesTCA` が `@_exported import Dependencies` で再公開する。App ターゲットは `import FeaturesTCA` だけで `DependencyKey` を使える。`ComposableArchitecture` は今までどおり import しない
- **組み立ては MainActor の共有の箱**：`liveValue` は MainActor の外で作られるので、MainActor の箱（`LiveDependencies`）をその場では作れない。箱は `LiveDependencies.shared`（最初に使われたときに CompositionRoot で組み立てる）にして、各クロージャから `await` で呼ぶ。5 つのクライアントが同じ箱を使うので、Repository は 1 つのまま（ADR 0002）
- **Store は画面が作る**：`FeaturesTCA` の `RootView` が、自分の `@State` で `AppFeature` の Store を作って持つ。App は `RootView()` を置くだけで、何も渡さない
- テスト用の値（`testValue`）とプレビュー用の値（`previewValue`）は、今までどおり `FeaturesTCA` に置く（プレビュー用の値は、インターフェースと同じモジュールに置く決まりがあるため）

## 理由

- **TCA らしい書き方**：swift-dependencies が勧める形そのもので、クライアントを手で運ぶ口（`AppClients`・`AppView(clients:)`）が要らない
- **比べる材料になる**：MVVM 版は「CompositionRoot がイニシャライザで渡す」（ADR 0015）。TCA 版は「依存の解決をライブラリに任せ、App は実装を登録するだけ」。この違いを README の学んだことに書く
- **TCA への依存は広げない**：App が使うのは `Dependencies` の `DependencyKey` だけ。Reducer や Store には触れない
- **テストは変わらない**：Reducer のテストは今までどおり `testValue` を差し替えて確かめる。App の `liveValue` は使われない

## 気をつけること

- `liveValue` を書き忘れても、ビルドは通る。本物の環境でそのクライアントが呼ばれたときに、swift-dependencies が実行時に知らせる。引数で渡す形ならビルドの時点で気づけたので、ここは弱くなる。TCA 版の UI テストで一通りの操作を通して補う
- 本物の依存は、アプリが動いている間ずっと残る共有の箱になる。今までの App の `@State` と、持つ期間は同じ
- 準拠は App ターゲットで、型（`FeaturesTCA`）とプロトコル（`Dependencies`）がどちらも外のモジュールのものなので、`@retroactive` を付ける

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| `FeaturesTCA` に公開のクライアントの束と、それを受け取る画面（`AppView(clients:)`）を置く | App は TCA に触れずに済むが、クライアントを手で運ぶ口が増える。swift-dependencies が用意している仕組みを使わない理由がない |
| `FeaturesTCA` に Store を返す関数を置き、App が Store を持つ | App が `Store` の型を扱うので、TCA を import するか、型推論に頼って書くことになる |
| App ターゲットで TCA の import を許し、CompositionRoot で Store を作る | ADR 0012 の「TCA は画面の層だけ」が崩れる |
| `project.xcproj` に swift-dependencies を足し、App で `import Dependencies` を書く | パッケージを 2 か所（`Package.swift` と `project.xcproj`）で管理することになる。再公開なら `Package.swift` だけで済む |
