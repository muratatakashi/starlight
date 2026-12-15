# 0012. TCA 版を同じリポジトリに足し、TCA は画面の層だけに入れる

- ステータス: 採用
- 日付: 2026-12-11
- 関連: [ADR 0001](0001-module-structure.md)、[設計書](../design.md) §2・§3・§12

## 背景

ADR 0001 で、あとで The Composable Architecture（TCA）版を `FeaturesTCA` と App ターゲット `StarlightTCA` として足すと決めた。MVVM 版ができたので、TCA 版に取りかかる。

TCA を足すと、実行時の依存が Kingfisher だけではなくなる。また TCA はマクロ（`@Reducer`・`@ObservableState`・`@DependencyClient`）を使い、依存（`@Dependency`）に `Sendable` を求める。このアプリはデフォルト分離を MainActor にしているので、その組み合わせで動くかを先に確かめる必要がある。

## 決定

- **機能は MVVM 版とそろえる**：一覧・検索・プル更新・詳細・スター・似ているリポジトリ・ログイン・アカウント・アバターの全画面表示・iPad の分割表示。機能がそろっていないと、差がアーキテクチャの差なのか分からない
- **依存**：`swift-composable-architecture` の 1.26.2 以上（`from: "1.26.2"`、2026-12-11 時点の最新）を足す。依存してよいのは `FeaturesTCA` と `FeaturesTCATests` だけ。`Domain`・`Data`・`DesignSystem`・`FeaturesMVVM` からは使わない
- **モジュールとターゲット**：`FeaturesTCA`・`FeaturesTCATests`（パッケージ）、`StarlightTCA`・`StarlightTCAUITests`（Xcode のプロジェクト）。バンドル ID は `io.github.muratatakashi.StarlightTCA`
- **組み立て**：`StarlightTCA` に専用の `CompositionRoot` を置き、`Data` の実装を組み立てて、TCA の依存（ADR 0013）として Store に渡す。MVVM 版の App ターゲットとはファイルを共有しない（2 つのアプリが互いの都合で壊れないように）
- **デフォルト分離**：`FeaturesTCA` も MainActor をデフォルトにする。ただし `@Reducer` を付ける型は `nonisolated` にする（下の「Step 45 で確かめたこと」）。付け忘れは SwiftLint の custom_rules（`reducer_nonisolated`）で止める
- **マクロ**：コマンドラインと CI のビルドでは `-skipMacroValidation` を付ける（Xcode の画面では、初回にマクロを信頼する）。付けないと、TCA が使うパッケージのマクロ（`CasePathsMacros` など）の許可を求めてビルドが止まる（Step 45 で確認）

## Step 45 で確かめたこと

- MainActor が既定のモジュールで、`@Reducer` の型をそのまま書くと、コンパイルは警告なしで通る。しかし `TestStore` で Action を送ると、`Reducer.reduce(into:action:)` と `_reduce(into:action:)` が無限に呼び合い、スタックを使い切ってクラッシュする（xctest のクラッシュログで確認）
- 型を `nonisolated` にすると通る。`body` が MainActor に隔離されて、`Reducer` の要件の実装として拾われず、既定の実装どうしが呼び合っていたと考えている（クラッシュのスタックから推した仮説）
- モジュールごと既定の分離に戻す案と比べ、`@Reducer` の型だけを外すことにした。View と依存クライアントの組み立ては MainActor のままにでき、MVVM 版と見比べるときに関係のない差（View に書く `@MainActor`）が増えない
- 付け忘れてもコンパイラは何も言わず、実行して初めてクラッシュする。そのため SwiftLint の custom_rules で、`@Reducer` の次の行が `nonisolated` で始まらなければエラーにする（外すと検出されることを確認した）

## 理由

- **画面の層だけを取り替える**：TCA を画面の層に閉じ込めれば、下の層が TCA を知らずに済む。ADR 0001 の「下の層は変えない」を、依存の向きでも守れる
- **最新の安定版**：2.0 はまだ出ていない。1.x の最新に合わせれば、Swift 6 と Observation に対応した書き方（`@ObservableState`、`Store` が MainActor）を使える
- **アプリの組み立てを分ける**：MVVM 版はイニシャライザ注入、TCA 版は `@Dependency` と、依存の渡し方そのものが比べる対象になる。組み立てを共有すると、その違いが見えなくなる

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| 機能を一覧と詳細だけに絞る | ログインのポーリングやシートの出し分けこそ、Effect と状態の書き方の差が出るところ。絞ると比べる意味が薄れる |
| `Domain` にも TCA を入れ、ユースケースを Reducer で書く | 下の層が TCA に依存し、MVVM 版と共有できなくなる |
| `FeaturesTCA` を最初から nonisolated にする | 試す前に規約を外すことになる。外すのは、通らないと確かめてからにする |
| 通らないと分かったあと、`FeaturesTCA` をモジュールごと nonisolated にする | View に `@MainActor` を書いて回ることになり、MVVM 版との差が増える。外す範囲は `@Reducer` の型だけで足りた |
| TCA を 2.0 まで待つ | 出る時期が分からない。1.x の書き方でも、比べたいところ（状態・Effect・テスト）は書ける |
