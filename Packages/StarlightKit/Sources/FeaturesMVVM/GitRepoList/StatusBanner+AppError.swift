import DesignSystem
import Domain
import SwiftUI

extension StatusBanner {
    /// エラーに合ったアイコン・見出し・本文でバナーを作る。`DesignSystem` は `AppError` を知らないので、変換はここで行う（ADR 0014）
    init(error: AppError, onRetry: @escaping () async -> Void) {
        self.init(
            systemImage: error.bannerSystemImage,
            title: Text(error.bannerTitle),
            message: Text(error.message),
            onRetry: onRetry
        )
    }
}

#Preview {
    VStack(spacing: 0) {
        StatusBanner(error: .offline) {
            try? await Task.sleep(for: .seconds(2))
        }
        StatusBanner(error: .rateLimited(resetAt: .now.addingTimeInterval(600))) {}
        StatusBanner(error: .network) {}
        Spacer()
    }
}
