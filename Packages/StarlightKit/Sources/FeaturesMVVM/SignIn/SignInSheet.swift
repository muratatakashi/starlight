import Domain
import SwiftUI
import UIKit

/// ログインのシート。コードを見せ、使う人がブラウザで入力して許可するのを待つ（Device Flow、ADR 0005）
///
/// シートを閉じると `.task` が取り消され、ポーリングも止まる
public struct SignInSheet: View {
    @State private var _viewModel: SignInViewModel
    @State private var _copyCount = 0
    @Environment(\.dismiss) private var _dismiss
    @Environment(\.openURL) private var _openURL

    /// - Parameter dependencies: ログインのシートが使う依存
    public init(dependencies: SignInDependencies) {
        self.__viewModel = State(initialValue: dependencies.makeViewModel())
    }

    public var body: some View {
        NavigationStack {
            self._content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
                .navigationTitle(Text("signIn.title", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) {
                            self._dismiss()
                        } label: {
                            Text("signIn.cancel", bundle: .module)
                        }
                    }
                }
        }
        .task(id: self._viewModel.attempt) {
            await self._viewModel.start()
        }
        .onChange(of: self._viewModel.phase) { _, phase in
            if phase == .signedIn {
                self._dismiss()
            }
        }
        .sensoryFeedback(.success, trigger: self._viewModel.phase == .signedIn)
        .sensoryFeedback(.selection, trigger: self._copyCount)
    }

    @ViewBuilder private var _content: some View {
        switch self._viewModel.phase {
        case .requestingCode, .signedIn:
            ProgressView {
                Text("signIn.requestingCode", bundle: .module)
            }
        case .waiting(let authorization):
            self._waiting(authorization)
        case .expired:
            self._ended(
                title: Text("signIn.expired.title", bundle: .module),
                message: Text("signIn.expired.message", bundle: .module),
                systemImage: "clock.badge.exclamationmark"
            )
        case .denied:
            self._ended(
                title: Text("signIn.denied.title", bundle: .module),
                message: Text("signIn.denied.message", bundle: .module),
                systemImage: "hand.raised"
            )
        case .failed(let error):
            self._ended(
                title: Text("signIn.failed.title", bundle: .module),
                message: Text(error.message),
                systemImage: "exclamationmark.triangle"
            )
        }
    }

    private func _waiting(_ authorization: DeviceAuthorization) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("signIn.instruction", bundle: .module)
                    .font(.body)
                    .multilineTextAlignment(.center)

                Text(authorization.userCode)
                    .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
                    .textSelection(.enabled)
                    // 読み上げでは 1 文字ずつ読む
                    .speechSpellsOutCharacters()
                    .accessibilityIdentifier("signIn.userCode")

                VStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = authorization.userCode
                        self._copyCount += 1
                    } label: {
                        Label {
                            Text(0 < self._copyCount ? "signIn.copied" : "signIn.copy", bundle: .module)
                        } icon: {
                            Image(systemName: 0 < self._copyCount ? "checkmark" : "doc.on.doc")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        self._openURL(authorization.verificationURI)
                    } label: {
                        Label {
                            Text("signIn.openGitHub", bundle: .module)
                        } icon: {
                            Image(systemName: "safari")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .controlSize(.large)

                HStack(spacing: 8) {
                    ProgressView()
                    Text("signIn.waiting", bundle: .module)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
    }

    private func _ended(title: Text, message: Text, systemImage: String) -> some View {
        ContentUnavailableView {
            Label {
                title
            } icon: {
                Image(systemName: systemImage)
            }
        } description: {
            message
        } actions: {
            Button {
                self._viewModel.retry()
            } label: {
                Text("signIn.retry", bundle: .module)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

#if DEBUG
    #Preview("コードを見せて待つ") {
        SignInSheet(dependencies: SignInDependencies(signIn: PreviewSignInUseCase(outcome: nil)))
    }

    #Preview("期限切れ") {
        SignInSheet(dependencies: SignInDependencies(signIn: PreviewSignInUseCase(outcome: .expired)))
    }

    #Preview("拒否") {
        SignInSheet(dependencies: SignInDependencies(signIn: PreviewSignInUseCase(outcome: .denied)))
    }
#endif
