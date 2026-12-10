import Domain
import Foundation

extension AppError {
    /// ユーザーに見せる文言。`Domain` の `AppError` は文言を持たないので、表示側で変換する
    var message: LocalizedStringResource {
        switch self {
        case .offline:
            Self._resource("error.offline")
        case .network, .invalidResponse:
            Self._resource("error.network")
        case .decoding:
            Self._resource("error.decoding")
        case .rateLimited(let resetAt?):
            Self._resource("error.rateLimited.until \(resetAt.formatted(date: .omitted, time: .shortened))")
        case .rateLimited(nil):
            Self._resource("error.rateLimited")
        case .unauthorized:
            Self._resource("error.unauthorized")
        case .persistence:
            Self._resource("error.persistence")
        case .notFound:
            Self._resource("error.notFound")
        }
    }

    /// 一覧の上のバナーの見出し
    var bannerTitle: LocalizedStringResource {
        switch self {
        case .offline:
            Self._resource("banner.title.offline")
        case .rateLimited:
            Self._resource("banner.title.rateLimited")
        default:
            Self._resource("banner.title.other")
        }
    }

    /// 一覧の上のバナーのアイコン（SF Symbols）
    var bannerSystemImage: String {
        switch self {
        case .offline:
            "wifi.slash"
        case .rateLimited:
            "clock"
        default:
            "exclamationmark.triangle"
        }
    }

    private static func _resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
    }
}
