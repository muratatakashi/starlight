import Foundation
import Observation

@testable import Domain

/// ポーリングの結果を順に返す Device Flow の偽物。結果を使い切ったら `.pending` を返し続ける
final class StubDeviceFlowService: DeviceFlowService {
    private let _deviceCodeResult: Result<DeviceAuthorization, AppError>
    private var _pollResults: [Result<DeviceTokenPollResult, AppError>]
    private(set) var receivedScopes: [String] = []
    private(set) var receivedDeviceCodes: [String] = []

    init(
        deviceCodeResult: Result<DeviceAuthorization, AppError> = .success(.sample()),
        pollResults: [Result<DeviceTokenPollResult, AppError>] = []
    ) {
        self._deviceCodeResult = deviceCodeResult
        self._pollResults = pollResults
    }

    func requestDeviceCode(scope: String) async throws(AppError) -> DeviceAuthorization {
        self.receivedScopes.append(scope)
        return try self._deviceCodeResult.get()
    }

    func pollToken(deviceCode: String) async throws(AppError) -> DeviceTokenPollResult {
        self.receivedDeviceCodes.append(deviceCode)
        guard !self._pollResults.isEmpty else {
            return .pending
        }
        return try self._pollResults.removeFirst().get()
    }

    func refresh(refreshToken: String) async throws(AppError) -> AuthCredential {
        throw .unauthorized
    }
}

/// 呼ばれた操作を記録する AuthRepository の偽物
@Observable
final class StubAuthRepository: AuthRepository {
    private(set) var state: AuthState = .signedOut
    @ObservationIgnored private(set) var signedInCredentials: [AuthCredential] = []
    @ObservationIgnored private(set) var signOutCount = 0
    @ObservationIgnored var signInError: AppError?
    @ObservationIgnored var signOutError: AppError?

    func restore() async {}

    func signIn(with credential: AuthCredential) async throws(AppError) {
        self.signedInCredentials.append(credential)
        if let error = self.signInError {
            throw error
        }
        self.state = .signedIn(nil)
    }

    func signOut() throws(AppError) {
        self.signOutCount += 1
        self.state = .signedOut
        if let error = self.signOutError {
            throw error
        }
    }

    func authorized<T>(_ operation: (_ accessToken: String) async throws(AppError) -> T) async throws(AppError) -> T {
        throw .unauthorized
    }
}

/// 待たずに進む時計。待った時間を記録し、その分だけ「今」を進める
final class StubClock {
    private(set) var now: Date
    private(set) var sleptSeconds: [Int] = []
    /// この回数だけ待ったら、次の待ちで取り消された扱いにする
    var cancelAfterSleeps: Int?

    init(now: Date = Date(timeIntervalSince1970: 1_000_000)) {
        self.now = now
    }

    func sleep(_ duration: Duration) async throws {
        if let limit = self.cancelAfterSleeps, limit <= self.sleptSeconds.count {
            throw CancellationError()
        }
        let seconds = Int(duration.components.seconds)
        self.sleptSeconds.append(seconds)
        self.now = self.now.addingTimeInterval(TimeInterval(seconds))
    }
}

extension DeviceAuthorization {
    /// テスト用のコード。期限は `StubClock` の初期時刻から 900 秒後、間隔は 5 秒
    static func sample(expiresIn seconds: TimeInterval = 900, interval: Int = 5) -> DeviceAuthorization {
        DeviceAuthorization(
            deviceCode: "device-code",
            userCode: "ABCD-EFGH",
            verificationURI: URL(string: "https://github.com/login/device")!,
            expiresAt: Date(timeIntervalSince1970: 1_000_000).addingTimeInterval(seconds),
            interval: interval
        )
    }
}

extension AuthCredential {
    /// テスト用の認証情報
    static let sample = AuthCredential(
        accessToken: "access",
        accessTokenExpiresAt: nil,
        refreshToken: nil,
        refreshTokenExpiresAt: nil
    )
}

/// スターの付け外し、スター状態の取り直し・消去が呼ばれたかを記録する GitRepoRepository（ユースケースのテスト用）
@Observable
final class StarStateRecordingRepository: GitRepoRepository {
    private(set) var gitRepos: [GitRepo] = []
    @ObservationIgnored private(set) var reloadStarStatesCount = 0
    @ObservationIgnored private(set) var clearStarStatesCount = 0
    /// nil でなければ、`setStarred(_:id:)` はこのエラーを投げる
    @ObservationIgnored var setStarredError: AppError?
    /// `setStarred(_:id:)` に渡された内容（呼ばれた順）
    @ObservationIgnored private(set) var receivedSetStarred: [SetStarredCall] = []

    struct SetStarredCall: Equatable {
        var isStarred: Bool
        var id: GitRepoID
    }

    func search(_ query: SearchQuery) async throws(AppError) -> SearchOutcome {
        .fresh
    }

    func refresh() async throws(AppError) -> SearchOutcome {
        .fresh
    }

    func gitRepo(id: GitRepoID) -> GitRepo? {
        nil
    }

    func setStarred(_ isStarred: Bool, id: GitRepoID) async throws(AppError) {
        self.receivedSetStarred.append(SetStarredCall(isStarred: isStarred, id: id))
        if let error = self.setStarredError {
            throw error
        }
    }

    func reloadStarStates() {
        self.reloadStarStatesCount += 1
    }

    func clearStarStates() {
        self.clearStarStatesCount += 1
    }
}
