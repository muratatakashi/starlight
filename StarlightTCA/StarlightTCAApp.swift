import Domain
import FeaturesTCA
import SwiftUI

/// TCA 版のアプリ（設計書 §12）
///
/// 今は依存クライアントの組み立てを確かめる仮の画面を出す。Reducer の画面は Step 54 で差し替える
@main
struct StarlightTCAApp: App {
    @State private var _root = CompositionRoot.make()

    var body: some Scene {
        WindowGroup {
            _ClientCheckView(clients: self._root.clients)
        }
    }
}

/// 仮の画面。既定の検索語で検索し、購読から届いたリポジトリの件数を出す（Step 54 で消す）
private struct _ClientCheckView: View {
    let clients: LiveClients
    @State private var _count: Int?
    @State private var _error: AppError?

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "Starlight TCA")
                .font(.headline)
            if let error = self._error {
                Text(verbatim: "error: \(error)")
            } else if let count = self._count {
                Text(verbatim: "gitRepos: \(count)")
                    .accessibilityIdentifier("tca.clientCheck.count")
            } else {
                ProgressView()
            }
        }
        .task {
            let stream = await self.clients.gitRepo.gitRepos()
            Task {
                do throws(AppError) {
                    _ = try await self.clients.gitRepo.search(.default)
                } catch {
                    self._error = error
                }
            }
            for await gitRepos in stream {
                self._count = gitRepos.count
            }
        }
    }
}
