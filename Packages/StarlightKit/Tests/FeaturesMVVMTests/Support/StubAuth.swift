import Domain
import Foundation
import Observation

@testable import FeaturesMVVM

/// 決めた結果を返すログインのユースケース。`waitForAuthorization` の結果を順に返す
final class StubSignInUseCase: SignInUseCase {
    var codeResults: [Result<DeviceAuthorization, AppError>]
    var waitResults: [Result<SignInOutcome, AppError>]
    /// true なら、`waitForAuthorization` は取り消されるまで返さない
    var waitsUntilCancelled = false
    private(set) var requestCount = 0

    init(
        codeResults: [Result<DeviceAuthorization, AppError>] = [.success(.sample)],
        waitResults: [Result<SignInOutcome, AppError>] = []
    ) {
        self.codeResults = codeResults
        self.waitResults = waitResults
    }

    func requestCode() async throws(AppError) -> DeviceAuthorization {
        self.requestCount += 1
        return try self.codeResults.removeFirst().get()
    }

    func waitForAuthorization(_ authorization: DeviceAuthorization) async throws(AppError) -> SignInOutcome {
        if self.waitsUntilCancelled {
            try? await Task.sleep(for: .seconds(3_600))
            return .cancelled
        }
        return try self.waitResults.removeFirst().get()
    }
}

/// 状態を外から決められる AuthRepository
@Observable
final class StubAuthRepository: AuthRepository {
    var state: AuthState
    @ObservationIgnored private(set) var restoreCount = 0
    @ObservationIgnored private(set) var signOutCount = 0
    @ObservationIgnored var signOutError: AppError?

    init(state: AuthState = .signedOut) {
        self.state = state
    }

    func restore() async {
        self.restoreCount += 1
    }

    func signIn(with credential: AuthCredential) async throws(AppError) {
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

extension DeviceAuthorization {
    /// テスト用のコード
    static let sample = DeviceAuthorization(
        deviceCode: "device-code",
        userCode: "ABCD-EFGH",
        verificationURI: URL(string: "https://github.com/login/device")!,
        expiresAt: Date(timeIntervalSince1970: 1_000_000),
        interval: 5
    )
}
