import Foundation
import Testing

@testable import Domain

/// ログインの手順（コードの取得、間隔を守ったポーリング、保存）を、待たずに確かめる
struct SignInUseCaseTests {
    private func makeUseCase(
        deviceFlow: StubDeviceFlowService,
        repository: StubAuthRepository = StubAuthRepository(),
        gitRepoRepository: StarStateRecordingRepository = StarStateRecordingRepository(),
        clock: StubClock = StubClock()
    ) -> LiveSignInUseCase {
        LiveSignInUseCase(
            deviceFlow: deviceFlow,
            authRepository: repository,
            gitRepoRepository: gitRepoRepository,
            sleep: { try await clock.sleep($0) },
            now: { clock.now }
        )
    }

    /// コードを `public_repo` のスコープで取り、そのまま返すこと
    @Test func requestsCodeWithPublicRepoScope() async throws {
        let deviceFlow = StubDeviceFlowService()
        let useCase = self.makeUseCase(deviceFlow: deviceFlow)

        let authorization = try await useCase.requestCode()

        #expect(authorization == .sample())
        #expect(deviceFlow.receivedScopes == ["public_repo"])
    }

    /// コードを取れなければ、そのエラーを投げること
    @Test func requestCodeThrowsError() async {
        let useCase = self.makeUseCase(deviceFlow: StubDeviceFlowService(deviceCodeResult: .failure(.offline)))

        await #expect(throws: AppError.offline) {
            try await useCase.requestCode()
        }
    }

    /// 許可されるまで `interval` 秒ずつ待ってポーリングし、許可されたら認証情報を Repository に渡すこと
    @Test func pollsAtIntervalUntilAuthorized() async throws {
        let deviceFlow = StubDeviceFlowService(pollResults: [
            .success(.pending), .success(.pending), .success(.authorized(.sample)),
        ])
        let repository = StubAuthRepository()
        let clock = StubClock()
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, repository: repository, clock: clock)

        let outcome = try await useCase.waitForAuthorization(.sample(interval: 5))

        #expect(outcome == .signedIn)
        #expect(clock.sleptSeconds == [5, 5, 5])
        #expect(deviceFlow.receivedDeviceCodes == ["device-code", "device-code", "device-code"])
        #expect(repository.signedInCredentials == [.sample])
    }

    /// ログインできたら、スター状態を取り直すこと（ログインした人のスターを一覧に出すため）
    @Test func reloadsStarStatesAfterSignIn() async throws {
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = self.makeUseCase(
            deviceFlow: StubDeviceFlowService(pollResults: [.success(.authorized(.sample))]),
            gitRepoRepository: gitRepoRepository
        )

        _ = try await useCase.waitForAuthorization(.sample())

        #expect(gitRepoRepository.reloadStarStatesCount == 1)
    }

    /// ログインできなかったとき（期限切れ）は、スター状態を取り直さないこと
    @Test func doesNotReloadStarStatesWithoutSignIn() async throws {
        let gitRepoRepository = StarStateRecordingRepository()
        let useCase = self.makeUseCase(
            deviceFlow: StubDeviceFlowService(pollResults: [.success(.expired)]),
            gitRepoRepository: gitRepoRepository
        )

        _ = try await useCase.waitForAuthorization(.sample())

        #expect(gitRepoRepository.reloadStarStatesCount == 0)
    }

    /// `slow_down` を受けたら、それ以降は返された間隔で待つこと
    @Test func extendsIntervalOnSlowDown() async throws {
        let deviceFlow = StubDeviceFlowService(pollResults: [
            .success(.slowDown(interval: 10)), .success(.pending), .success(.authorized(.sample)),
        ])
        let clock = StubClock()
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, clock: clock)

        _ = try await useCase.waitForAuthorization(.sample(interval: 5))

        #expect(clock.sleptSeconds == [5, 10, 10])
    }

    /// GitHub が期限切れ・拒否を返したら、Repository を呼ばずにその結果で終わること
    @Test(arguments: [
        (DeviceTokenPollResult.expired, SignInOutcome.expired),
        (DeviceTokenPollResult.denied, SignInOutcome.denied),
    ])
    func endsOnExpiredOrDenied(result: DeviceTokenPollResult, expected: SignInOutcome) async throws {
        let repository = StubAuthRepository()
        let deviceFlow = StubDeviceFlowService(pollResults: [.success(result)])
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, repository: repository)

        let outcome = try await useCase.waitForAuthorization(.sample())

        #expect(outcome == expected)
        #expect(repository.signedInCredentials.isEmpty)
    }

    /// GitHub が `pending` を返し続けても、コードの期限を過ぎたらポーリングをやめて期限切れで終わること
    @Test func endsWhenCodeExpiresLocally() async throws {
        let deviceFlow = StubDeviceFlowService()
        let clock = StubClock()
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, clock: clock)

        let outcome = try await useCase.waitForAuthorization(.sample(expiresIn: 12, interval: 5))

        #expect(outcome == .expired)
        // 5 秒後・10 秒後は期限内なので問い合わせ、15 秒後は期限を過ぎているので問い合わせない
        #expect(deviceFlow.receivedDeviceCodes.count == 2)
    }

    /// 待っている間に取り消されたら、問い合わせをやめて取り消しで終わること
    @Test func endsWhenCancelled() async throws {
        let deviceFlow = StubDeviceFlowService()
        let repository = StubAuthRepository()
        let clock = StubClock()
        clock.cancelAfterSleeps = 2
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, repository: repository, clock: clock)

        let outcome = try await useCase.waitForAuthorization(.sample())

        #expect(outcome == .cancelled)
        #expect(deviceFlow.receivedDeviceCodes.count == 2)
        #expect(repository.signedInCredentials.isEmpty)
    }

    /// ポーリングが通信エラー（オフライン・通信の失敗）になっても、同じ間隔でポーリングを続けること。
    /// コードを入れ直させないため、期限が来るまでは一時的な失敗として扱う
    @Test(arguments: [AppError.offline, AppError.network])
    func keepsPollingOnNetworkError(error: AppError) async throws {
        let deviceFlow = StubDeviceFlowService(pollResults: [
            .failure(error), .failure(error), .success(.authorized(.sample)),
        ])
        let repository = StubAuthRepository()
        let clock = StubClock()
        let useCase = self.makeUseCase(deviceFlow: deviceFlow, repository: repository, clock: clock)

        let outcome = try await useCase.waitForAuthorization(.sample(interval: 5))

        #expect(outcome == .signedIn)
        #expect(clock.sleptSeconds == [5, 5, 5])
        #expect(repository.signedInCredentials == [.sample])
    }

    /// 通信エラーが続いたまま期限を過ぎたら、期限切れで終わること
    @Test func endsAsExpiredWhenNetworkErrorsContinue() async throws {
        let deviceFlow = StubDeviceFlowService(pollResults: [
            .failure(.offline), .failure(.offline), .failure(.offline),
        ])
        let useCase = self.makeUseCase(deviceFlow: deviceFlow)

        let outcome = try await useCase.waitForAuthorization(.sample(expiresIn: 12, interval: 5))

        #expect(outcome == .expired)
        #expect(deviceFlow.receivedDeviceCodes.count == 2)
    }

    /// 通信エラー以外（応答の形が不正、想定外のステータス）は続けても直らないので、そのエラーを投げること
    @Test(arguments: [AppError.decoding, AppError.invalidResponse(statusCode: 200)])
    func throwsNonNetworkError(error: AppError) async {
        let deviceFlow = StubDeviceFlowService(pollResults: [.success(.pending), .failure(error)])
        let useCase = self.makeUseCase(deviceFlow: deviceFlow)

        await #expect(throws: error) {
            try await useCase.waitForAuthorization(.sample())
        }
    }

    /// 許可されたあと、保存に失敗したらそのエラーを投げること
    @Test func signInErrorIsThrown() async {
        let repository = StubAuthRepository()
        repository.signInError = .persistence
        let useCase = self.makeUseCase(
            deviceFlow: StubDeviceFlowService(pollResults: [.success(.authorized(.sample))]),
            repository: repository
        )

        await #expect(throws: AppError.persistence) {
            try await useCase.waitForAuthorization(.sample())
        }
    }
}
