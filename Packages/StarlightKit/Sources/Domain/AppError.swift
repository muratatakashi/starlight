import Foundation

/// アプリ全体のエラー。typed throws で使う。ユーザー向けの文言への変換は表示側で行う
nonisolated public enum AppError: Error, Equatable, Sendable {
    /// 通信できない状態（機内モード、圏外など）
    case offline
    /// オフライン以外の通信エラー（タイムアウトを含む）
    case network
    /// レスポンスの JSON の形が不正
    case decoding
    /// HTTP ステータスが想定外（2xx 以外で、ほかのケースに当たらないもの）
    case invalidResponse(statusCode: Int)
    /// API のレート制限に当たった。`resetAt` は使えるようになる時刻（レスポンスから分からなければ nil）
    case rateLimited(resetAt: Date?)
    /// ログインしていない、またはトークンが無効
    case unauthorized
    /// スター状態やトークンの保存・読み込みに失敗した
    case persistence
    /// 指定したリポジトリがない
    case notFound
}
