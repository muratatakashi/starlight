# 0016. Domain の値の型を nonisolated にする

- ステータス: 採用
- 日付: 2026-12-16
- 関連: [ADR 0001](0001-module-structure.md)、[ADR 0012](0012-adding-tca.md)、[ADR 0013](0013-tca-dependency-clients.md)、[設計書](../design.md) §12

## 背景

パッケージのモジュールは、どれもデフォルト分離を MainActor にしている（ADR 0010）。そのため `Domain` の `struct`・`enum` も、初期化子・プロパティ・プロトコルへの準拠（`Equatable` など）まで MainActor に属していた。`Sendable` を付けていても、準拠そのものは MainActor の上でしか使えない（isolated conformance）。

MVVM 版は画面の層も MainActor なので、これで困らなかった。TCA 版では次の 2 つがぶつかる。

- TCA の `@Reducer` の型は `nonisolated` にしないと、実行時に無限に呼び合ってクラッシュする（ADR 0012）
- Reducer の `State` と `Action` は `Equatable` にする（`TestStore` で比べるため）。`State` に `[GitRepo]` を入れると、`GitRepo` の MainActor の `Equatable` を nonisolated の文脈で使うことになり、ビルドが通らない

Step 50 で、一時的な Reducer を作って確かめた：

> main actor-isolated conformance of 'GitRepo' to 'Equatable' cannot be used in nonisolated context

依存クライアント（`nonisolated` の構造体）の中でも、`GitRepo` を作る・比べることができなかった。

## 決定

- `Domain` の値の型（`struct`・`enum`）に `nonisolated` を付ける。対象は `GitRepo`・`GitRepoID`・`GitRepoOwner`・`GitHubUser`・`SearchQuery`・`SearchOutcome`・`AppError`・`AuthState`・`AuthCredential`・`DeviceAuthorization`・`DeviceTokenPollResult`・`SignInOutcome`・`StarCount`・`GitRepoRecommender`（中の `private` な型も含む）
- プロトコル（`GitRepoRepository`・`AuthRepository`・ユースケースなど）と、ユースケースのクラスは、今までどおり MainActor のまま
- 付けるのは注釈だけで、振る舞いは変えない
- これから `Domain` に値の型を足すときも `nonisolated` にする（CLAUDE.md のコード規約）

## 理由

- **値はどのアクターのものでもない**：中身は不変の値と純粋な関数だけで、守るべき可変の状態を持たない。MainActor に縛る理由がない
- **MVVM 版は変わらない**：nonisolated の型は MainActor の上からもそのまま使える。パッケージのテスト・MVVM 版の UI テストは変更前と同じ件数で通った
- **下の層の変更が一番小さい**：14 の型に注釈を 1 語ずつ足すだけ（`GitRepoRecommender` の中の `private` な型 2 つを含む）。ADR 0013 で避けた「プロトコルに `Sendable` を足す」とは違い、Repository やユースケースの形は変わらない
- ADR 0001・0012 では「TCA 版を足しても `Domain` は変えない」としていた。今回は、デフォルト分離を MainActor にしたことで、値の型にまで分離が付いていたのを外す変更で、モジュールの責務や API は変わらない。変える必要が出た理由をここに残す

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| `FeaturesTCA` に、`GitRepo` を写した nonisolated の型を作り、クライアントで詰め替える | `Domain` は変えずに済むが、同じ形の型が 2 つになり、詰め替えのコードとテストが増える。似ているリポジトリの選定（`GitRepoRecommender`）も TCA 側から呼べない |
| `Domain` のモジュールごと、デフォルト分離を MainActor にしない | Repository のプロトコルやユースケースのクラスの分離まで変わり、影響が大きい |
| Reducer を MainActor にする | 実行時にクラッシュする（ADR 0012） |
| 値の型の準拠だけを `nonisolated` にする（`extension GitRepo: nonisolated Equatable` のように） | 初期化子やプロパティは MainActor に残るので、クライアントやプレビューで値を作れない |
