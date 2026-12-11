# 0014. 画面の層にあった共通の見た目を DesignSystem に移す

- ステータス: 採用
- 日付: 2026-12-11
- 関連: [ADR 0001](0001-module-structure.md)、[ADR 0012](0012-adding-tca.md)、[設計書](../design.md) §12

## 背景

一覧の行（`GitRepoRow`）・一覧の上のバナー（`StatusBanner`）・詳細のアバターのボタン（`OwnerAvatarButton`）は、`FeaturesMVVM` の中にある。`FeaturesTCA` は `FeaturesMVVM` に依存できないので、このままでは TCA 版から使えない。

ADR 0001 では「TCA 版を足すとき `DesignSystem` は変えない」と書いた。共通の見た目を `DesignSystem` に移すと、この約束を破ることになる。

## 決定

- `GitRepoRow`・`StatusBanner`・`OwnerAvatarButton` を `DesignSystem` に移し、`public` にする。使う文字列も `DesignSystem` の String Catalog に移す
- `DesignSystem` は `Domain` に依存しない（ADR 0001 のまま）。そのため `StatusBanner` は `AppError` ではなく、アイコン・見出し・本文の文言を受け取る形に変える。`GitRepoRow` と `OwnerAvatarButton` は、もともと表示に要る値だけを受け取っているので、引数は変えない
- `AppError` からユーザー向けの文言への変換（`AppError+Message`）は、今までどおり画面の層に置く。TCA 版には同じ変換を `FeaturesTCA` に置く（画面の層の責務なので、層ごとに持つ）
- 移したあとも、MVVM 版の見た目とテストが変わらないことを、単体テスト・UI テスト・スクリーンショットで確かめる

## 理由

- **差をアーキテクチャだけにする**：見た目が同じコードなら、2 つの版の差は状態の持ち方と画面の組み立てだけになり、見比べやすい
- **もともと見た目だけの部品**：3 つとも、受け取った値を出すだけで、ViewModel にも `Domain` の振る舞いにも依存していない（`StatusBanner` の `AppError` は文言を選ぶためだけに使っている）。`DesignSystem` の責務（共通の View）に収まる
- **ADR 0001 の約束の扱い**：破ったのは「下の層の振る舞い」ではなく「置き場所」。必要になった理由（画面の層が 2 つになって初めて共通になった）をここに残す。`Domain`・`Data` は変えない

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| `FeaturesTCA` に写す | 同じ見た目のコードが 2 つになり、片方だけ直すとずれていく。見比べるときにも、見た目の差なのか設計の差なのかを毎回確かめることになる |
| 共通の画面部品のモジュール（例：`FeaturesShared`）を新しく作る | 部品は 3 つだけ。モジュールを増やすほどの量ではなく、`DesignSystem` の責務と重なる |
| `DesignSystem` を `Domain` に依存させ、`StatusBanner` に `AppError` を渡したままにする | `DesignSystem` が `Domain` を知ることになり、層の向きが変わる |
| `AppError+Message` も `DesignSystem` に移す | `Domain` への依存が要る。文言への変換は画面の層で行う、という決まり（CLAUDE.md）とも食い違う |
