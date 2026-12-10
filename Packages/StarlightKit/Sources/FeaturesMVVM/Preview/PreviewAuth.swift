#if DEBUG
    import Domain
    import Foundation
    import Observation

    /// プレビュー用のログインのユースケース。`outcome` が nil なら、許可を待ち続ける
    final class PreviewSignInUseCase: SignInUseCase {
        private let _outcome: SignInOutcome?

        init(outcome: SignInOutcome?) {
            self._outcome = outcome
        }

        func requestCode() async throws(AppError) -> DeviceAuthorization {
            DeviceAuthorization(
                deviceCode: "preview",
                userCode: "WDJB-MJHT",
                verificationURI: URL(string: "https://github.com/login/device")!,
                expiresAt: Date().addingTimeInterval(900),
                interval: 5
            )
        }

        func waitForAuthorization(_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome {
            guard let outcome = self._outcome else {
                try? await Task.sleep(for: .seconds(3_600))
                return .cancelled
            }
            return outcome
        }
    }

    /// プレビュー用の AuthRepository。ログインのシートで許可されると、ログインの状態になる
    @Observable
    final class PreviewAuthRepository: AuthRepository {
        private(set) var state: AuthState

        init(state: AuthState = .signedOut) {
            self.state = state
        }

        func restore() async {}

        func signIn(with credential: AuthCredential) async throws(AppError) {
            self.state = .signedIn(nil)
        }

        func signOut() throws(AppError) {
            self.state = .signedOut
        }

        func authorized<T>(
            _ operation: (_ accessToken: String) async throws(AppError) -> T
        ) async throws(AppError) -> T {
            throw .unauthorized
        }
    }
#endif
