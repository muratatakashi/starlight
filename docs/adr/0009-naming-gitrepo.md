# 0009. GitHub のリポジトリを表す型を `GitRepo` と呼ぶ

- ステータス: 採用
- 日付: 2026-12-10
- 関連: [設計書](../design.md) §3.2

## 背景

このアプリは、データの窓口に Repository パターン（`〇〇Repository` のプロトコル）を使う。一方で、アプリが扱うのは GitHub の「repository」。そのまま `Repository` と名付けると、窓口は `RepositoryRepository` になり、読む人がどちらの意味か迷う。

## 決定

- GitHub のリポジトリを表す型は `GitRepo`、その id は `GitRepoID` と呼ぶ
- データの窓口は `GitRepoRepository` と呼ぶ。ほかの窓口（`AuthRepository`）と同じ「〇〇Repository」の形にそろえる
- 画面の文言では、ふつうに「リポジトリ」と書く
- `Domain` の `GitRepo` のドキュメントコメントに、「GitHub の repository のこと。設計パターンの Repository とは別」と書く

## 理由

- `Git` を付けるだけで、GitHub のものだと分かり、Repository パターンの名前とぶつからない
- 窓口の名前の形（〇〇Repository）をそろえておくと、「データの窓口はこれ」とすぐ分かる。元にしたアプリと見比べるときにも、対応が取りやすい

## 採用しなかった案

| 案 | 採用しなかった理由 |
| --- | --- |
| 型を `Repository`、窓口を `RepositoryRepository` | どちらの意味か読むたびに迷う |
| 型を `Repo`、窓口を `RepoRepository` | 短いが、`Repo` だけだと何のリポジトリか分かりにくい |
| 型を `GitHubRepo` | 意味ははっきりするが、窓口が `GitHubRepoRepository` と長くなる |
| 窓口の名前を `RepoStore` などに変える | ほかの窓口と名前の形がそろわない。Repository パターンだと分かりにくくなる |
