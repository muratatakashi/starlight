import Domain
import Observation

/// ログインのシートの状態を持つ ViewModel
///
/// ポーリングの手順は `SignInUseCase` が持つ。ここでは、画面に何を出すかだけを持つ
@Observable
final class SignInViewModel {
    enum Phase: Equatable {
        /// コードを取っている
        case requestingCode
        /// コードを見せて、ブラウザでの許可を待っている
        case waiting(DeviceAuthorization)
        /// 許可され、ログインできた（シートを閉じる）
        case signedIn
        /// コードの期限が切れた
        case expired
        /// 使う人が拒否した
        case denied
        /// エラーで続けられない
        case failed(AppError)
    }

    private(set) var phase: Phase = .requestingCode
    /// やり直すたびに増える番号。画面はこの番号を `.task(id:)` に渡し、変わったら `start()` をやり直す
    private(set) var attempt = 0

    @ObservationIgnored private let _signIn: any SignInUseCase

    init(signIn: any SignInUseCase) {
        self._signIn = signIn
    }

    /// コードを取り、許可を待つ。シートを閉じて Task が取り消されたら、表示を変えずに終える
    func start() async {
        self.phase = .requestingCode
        let authorization: DeviceAuthorization
        do {
            authorization = try await self._signIn.requestCode()
        } catch {
            if !Task.isCancelled {
                self.phase = .failed(error)
            }
            return
        }
        self.phase = .waiting(authorization)

        do {
            switch try await self._signIn.waitForAuthorization(authorization) {
            case .signedIn:
                self.phase = .signedIn
            case .expired:
                self.phase = .expired
            case .denied:
                self.phase = .denied
            case .cancelled:
                // シートを閉じている途中なので、表示は変えない
                break
            }
        } catch {
            self.phase = .failed(error)
        }
    }

    /// 期限切れ・拒否・エラーのあとに、新しいコードからやり直す
    func retry() {
        self.attempt += 1
    }
}
