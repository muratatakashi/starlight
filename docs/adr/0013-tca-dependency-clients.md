# 0013. TCA 版では、Repository とユースケースを依存クライアント越しに使い、Repository の値を State に写す

- ステータス: 採用
- 日付: 2026-12-11
- 関連: [ADR 0002](0002-single-source-of-truth.md)、[ADR 0003](0003-use-cases-where-needed.md)、[ADR 0012](0012-adding-tca.md)、[設計書](../design.md) §12

## 背景

MVVM 版では、`@Observable` な `GitRepoRepository` を Single Source of Truth にし、ViewModel はそこを直接読んで、値を写さない（ADR 0002）。

TCA では、画面の状態は Reducer の `State`（値型）が持ち、外の世界とは `@Dependency` で渡した依存を通してやり取りする。依存は `Sendable` でなければならない。ところが `Domain` の `GitRepoRepository`・`AuthRepository`・ユースケースのプロトコルは MainActor のクラス向けで、その existential（`any GitRepoRepository`）は `Sendable` ではない。そのままでは `@Dependency` に入れられない。

## 決定

- **依存クライアント**：`FeaturesTCA` の中に、`@DependencyClient` の構造体を置く。中身は `@Sendable` なクロージャだけにする
  - `GitRepoClient`：`search`・`refresh`・`gitRepo(id:)`・`reloadStarStates` と、`gitRepos`（Repository の `gitRepos` が変わるたびに値を流す `AsyncStream`）
  - `AuthClient`：`state`（変わるたびに流す `AsyncStream`）・`restore`
  - `SignInClient`・`SignOutClient`・`ToggleStarClient`：`Domain` のユースケースを 1 つずつ包む
- **本物の組み立て**：`StarlightTCA` の `CompositionRoot` で、`Data` の実装を MainActor の箱（`final class`、MainActor のクラスなので `Sendable`）に入れ、クロージャから箱越しに呼ぶ。値の変化は標準ライブラリの `Observations` で受けて `AsyncStream` に流す。`Domain`・`Data` には手を入れない（Store への届け方は ADR 0017 で、App で `liveValue` を定義する形にした）
- **状態の持ち方**：持ち主は今までどおり `GitRepoRepository`。各画面の Reducer は、`.task` で `gitRepos` の購読を始め、届いた値を Action で自分の `State` に写す。スターの付け外しや検索の結果は、Repository が変わったことで購読から戻ってくる（Reducer が自分で `State` を書き換えて先回りしない）
- **ユースケース**：ADR 0003 の手順（ログインの確認・ロールバック・ポーリング）は `Domain` のものをそのまま呼ぶ。Reducer に同じ手順を書き直さない
- **テスト**：`TestStore` と、クライアントのテスト用の値（`AsyncStream` を手で流す）で、Action と `State` の変化を 1 つずつ確かめる

## 理由

- **下の層を変えない**：`Sendable` の壁を、画面の層とアプリの組み立ての中だけで越えられる。`Domain` のプロトコルに `Sendable` を足す案だと、MVVM 版しかなかったときには要らなかった制約を下の層に入れることになる
- **TCA らしさを残す**：`State` に写しておけば、画面に出る値はすべて `State` から読める。`TestStore` で、どの Action でどう変わったかを網羅的に確かめられる。これが MVVM 版と比べたいところ
- **持ち主は 1 つのまま**：写しは読むためだけに持ち、書き換えは必ず Repository を通す。一覧と詳細の写しは同じ購読から来るので、両者がずれない
- **比べる材料になる**：「写さない（MVVM）」と「購読して写す（TCA）」の違いは、README の学んだことに書く

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| `Domain` のプロトコルに `Sendable` を足し、そのまま `@Dependency` に入れる | 下の層が変わる。ADR 0001 で確かめたかった「下の層は変えずに済む」が崩れる |
| `State` には画面の状態と id だけを置き、View が Repository を直接読む | `State` から画面が決まらず、`TestStore` で確かめられる範囲が狭くなる。TCA 版を作る意味が薄れる |
| `@Shared` に、Repository を裏に持つ独自のキー（`SharedReaderKey`）を作る | 仕組みが一番重い。今回の比べたいところ（Reducer と Effect）から外れる |
| ユースケースの手順を Reducer に書き直す | 画面の層ごとに手順がずれる。ADR 0003 でユースケースを `Domain` に置いた理由と食い違う |
