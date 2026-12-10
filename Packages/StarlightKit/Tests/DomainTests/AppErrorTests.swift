import Foundation
import Testing

@testable import Domain

/// アプリ全体のエラーの等値を確かめる。ViewModel のテストで、どのエラーになったかを比べるのに使う
struct AppErrorTests {
    /// 値を持つエラーは、値まで同じときだけ等しいこと
    @Test func comparesAssociatedValues() {
        let reset = Date(timeIntervalSince1970: 1_000)
        #expect(AppError.invalidResponse(statusCode: 500) == .invalidResponse(statusCode: 500))
        #expect(AppError.invalidResponse(statusCode: 500) != .invalidResponse(statusCode: 404))
        #expect(AppError.rateLimited(resetAt: reset) == .rateLimited(resetAt: reset))
        #expect(AppError.rateLimited(resetAt: reset) != .rateLimited(resetAt: nil))
    }

    /// 種類の違うエラーは等しくないこと
    @Test func distinguishesKinds() {
        #expect(AppError.offline != .network)
        #expect(AppError.unauthorized != .notFound)
    }
}
