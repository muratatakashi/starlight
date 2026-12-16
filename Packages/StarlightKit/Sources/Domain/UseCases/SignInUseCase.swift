import Foundation

/// ログインの許可を待った結果
nonisolated public enum SignInOutcome: Equatable, Sendable {
    /// 許可され、ログインの状態になった
    case signedIn
    /// コードの期限が切れた。コードの取得からやり直す
    case expired
    /// 使う人が拒否した
    case denied
    /// 待っている間に取り消された（画面を閉じたなど）
    case cancelled
}

/// Device Flow でのログインの手順（ADR 0003・0005）。
/// 画面はまず `requestCode()` でコードを受け取って見せ、次に `waitForAuthorization(_:)` で許可を待つ
@MainActor
public protocol SignInUseCase: AnyObject {
    /// ログインのコードを取る
    func requestCode() async throws(AppError) -> DeviceAuthorization

    /// 許可されるまでポーリングし、許可されたら認証情報を保存してログインの状態にし、スター状態を読み直す。
    /// 通信の失敗（`.offline`・`.network`）では終えず、コードの期限まで続ける。それ以外のエラーは投げる。
    /// 取り消しは、呼んだ側の Task を取り消して行う
    func waitForAuthorization(_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome
}

/// `SignInUseCase` の実装。待ち方と時計を差し替えられるので、テストでは待たずに進められる
public final class LiveSignInUseCase: SignInUseCase {
    /// スターの付け外しに要るスコープ（ADR 0005）
    static let scope = "public_repo"

    private let _deviceFlow: any DeviceFlowService
    private let _authRepository: any AuthRepository
    private let _gitRepoRepository: any GitRepoRepository
    private let _sleep: (Duration) async throws -> Void
    private let _now: () -> Date

    public init(
        deviceFlow: any DeviceFlowService,
        authRepository: any AuthRepository,
        gitRepoRepository: any GitRepoRepository,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping () -> Date = { Date() }
    ) {
        self._deviceFlow = deviceFlow
        self._authRepository = authRepository
        self._gitRepoRepository = gitRepoRepository
        self._sleep = sleep
        self._now = now
    }

    public func requestCode() async throws(AppError) -> DeviceAuthorization {
        try await self._deviceFlow.requestDeviceCode(scope: Self.scope)
    }

    public func waitForAuthorization(_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome {
        var interval = authorization.interval
        while true {
            if let ended = await self._waitForNextPoll(interval: interval, expiresAt: authorization.expiresAt) {
                return ended
            }

            let result: DeviceTokenPollResult
            do {
                result = try await self._deviceFlow.pollToken(deviceCode: authorization.deviceCode)
            } catch {
                // 取り消しで通信が切れたときは、エラーではなく取り消しとして扱う
                if Task.isCancelled {
                    return .cancelled
                }
                // 通信の失敗は一時的なものとみなし、期限が来るまで同じ間隔で続ける。
                // ここで終えると、使う人はブラウザで入れたコードを入れ直すことになる
                if error == .offline || error == .network {
                    continue
                }
                throw error
            }

            switch result {
            case .authorized(let credential):
                try await self._authRepository.signIn(with: credential)
                // ログインした人のスターを一覧に出す。読み終わるのは待たずにシートを閉じる
                self._gitRepoRepository.reloadStarStates()
                return .signedIn
            case .pending:
                continue
            case .slowDown(let newInterval):
                interval = newInterval
            case .expired:
                return .expired
            case .denied:
                return .denied
            }
        }
    }

    /// 次の問い合わせまで待つ。取り消された、またはコードの期限が切れたら、その結果を返す
    private func _waitForNextPoll(interval: Int, expiresAt: Date) async -> SignInOutcome? {
        // GitHub は `interval` 秒より短い間隔での問い合わせを `slow_down` で断るので、問い合わせの前に待つ
        do {
            try await self._sleep(.seconds(interval))
        } catch {
            return .cancelled
        }
        if Task.isCancelled {
            return .cancelled
        }
        if expiresAt <= self._now() {
            return .expired
        }
        return nil
    }
}
