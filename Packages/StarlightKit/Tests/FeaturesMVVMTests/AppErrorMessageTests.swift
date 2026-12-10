import Domain
import Foundation
import Testing

@testable import FeaturesMVVM

/// エラーの種類ごとの、ユーザー向けの文言とバナーの見出しを確かめる
@Suite struct AppErrorMessageTests {
    /// エラーの種類ごとに、決めた文言が出ること（String Catalog から引けていることも含めて）
    @Test(arguments: [
        (AppError.offline, "インターネットに接続されていません。接続を確認してもう一度お試しください。"),
        (.network, "リポジトリの情報を取得できませんでした。時間をおいてもう一度お試しください。"),
        (.invalidResponse(statusCode: 503), "リポジトリの情報を取得できませんでした。時間をおいてもう一度お試しください。"),
        (.decoding, "リポジトリの情報を読み込めませんでした。時間をおいてもう一度お試しください。"),
        (.rateLimited(resetAt: nil), "検索できる回数の上限に達しました。しばらく待ってからもう一度お試しください。"),
        (.unauthorized, "ログインの有効期限が切れました。もう一度ログインしてください。"),
        (.persistence, "スターを保存できませんでした。もう一度お試しください。"),
        (.notFound, "このリポジトリは見つかりませんでした。"),
    ])
    func messageForEachError(error: AppError, expected: String) {
        #expect(String(localized: error.message) == expected)
    }

    /// レート制限が解ける時刻が分かるときは、その時刻を時と分で出すこと
    @Test func rateLimitedMessageShowsResetTime() {
        let resetAt = Date(timeIntervalSince1970: 1_800_000_000)
        let time = resetAt.formatted(date: .omitted, time: .shortened)

        #expect(String(localized: AppError.rateLimited(resetAt: resetAt).message) == "\(time)まで検索できません。")
    }

    /// バナーの見出しは、オフラインとレート制限とそれ以外で分けること
    @Test(arguments: [
        (AppError.offline, "オフライン表示中"),
        (.rateLimited(resetAt: nil), "検索の上限に達しました"),
        (.network, "最新の結果を表示できません"),
        (.decoding, "最新の結果を表示できません"),
    ])
    func bannerTitleForEachError(error: AppError, expected: String) {
        #expect(String(localized: error.bannerTitle) == expected)
    }
}
