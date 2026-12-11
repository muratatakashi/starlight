import Domain
import Observation

/// ナビゲーションバーのアカウントのボタンの ViewModel。ログインの状態は `AuthRepository` が持つ（Single Source of Truth）
@Observable
final class AccountViewModel {
    /// ログインのシートを出しているか
    var isPresentingSignIn = false
    /// ログアウトで認証情報を消せなかったことを知らせているか
    var isShowingSignOutError = false

    @ObservationIgnored private let _authRepository: any AuthRepository
    @ObservationIgnored private let _signOut: any SignOutUseCase

    init(authRepository: any AuthRepository, signOut: any SignOutUseCase) {
        self._authRepository = authRepository
        self._signOut = signOut
    }

    /// Repository の値をそのまま返す（コピーしない）
    var state: AuthState {
        self._authRepository.state
    }

    /// 起動時に、保存済みの認証情報でログインの状態を確かめる
    func restore() async {
        await self._authRepository.restore()
    }

    /// ログインのシートを出す
    func signIn() {
        self.isPresentingSignIn = true
    }

    /// ログアウトする。認証情報を消せなくても、この起動の間はログアウトの状態になる。そのうえで知らせる
    func signOut() {
        do {
            try self._signOut.signOut()
        } catch {
            self.isShowingSignOutError = true
        }
    }
}
