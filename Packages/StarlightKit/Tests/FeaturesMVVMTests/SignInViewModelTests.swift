import Domain
import Testing

@testable import FeaturesMVVM

/// ログインのシートの ViewModel（コードの表示、許可の待ち、終わり方ごとの表示、やり直し）を確かめる
@Suite struct SignInViewModelTests {
    /// 始める前は、コードを準備している状態であること
    @Test func startsRequestingCode() {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase())

        #expect(viewModel.phase == .requestingCode)
    }

    /// コードを受け取ったら、許可を待っている間はコードを見せる状態になること
    @Test func showsCodeWhileWaiting() async {
        let useCase = StubSignInUseCase()
        useCase.waitsUntilCancelled = true
        let viewModel = SignInViewModel(signIn: useCase)

        let task = Task { await viewModel.start() }
        while viewModel.phase == .requestingCode {
            await Task.yield()
        }

        #expect(viewModel.phase == .waiting(.sample))
        task.cancel()
        await task.value
    }

    /// 待った結果ごとに、対応する状態になること
    @Test(arguments: [
        (SignInOutcome.signedIn, SignInViewModel.Phase.signedIn),
        (SignInOutcome.expired, SignInViewModel.Phase.expired),
        (SignInOutcome.denied, SignInViewModel.Phase.denied),
    ])
    func mapsOutcomeToPhase(outcome: SignInOutcome, expected: SignInViewModel.Phase) async {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase(waitResults: [.success(outcome)]))

        await viewModel.start()

        #expect(viewModel.phase == expected)
    }

    /// 取り消されたとき（シートを閉じた）は、コードを見せたままにすること。閉じる途中で表示を変えないため
    @Test func keepsWaitingPhaseWhenCancelled() async {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase(waitResults: [.success(.cancelled)]))

        await viewModel.start()

        #expect(viewModel.phase == .waiting(.sample))
    }

    /// コードを取れなかったら、エラーの状態になること
    @Test func failsWhenCodeRequestFails() async {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase(codeResults: [.failure(.offline)]))

        await viewModel.start()

        #expect(viewModel.phase == .failed(.offline))
    }

    /// 待っている間にエラーになったら、エラーの状態になること
    @Test func failsWhenWaitingFails() async {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase(waitResults: [.failure(.persistence)]))

        await viewModel.start()

        #expect(viewModel.phase == .failed(.persistence))
    }

    /// やり直すと、試行の番号が増えること（画面はこの番号の変化で `start()` をやり直す）
    @Test func retryIncrementsAttempt() {
        let viewModel = SignInViewModel(signIn: StubSignInUseCase())
        let before = viewModel.attempt

        viewModel.retry()

        #expect(viewModel.attempt == before + 1)
    }

    /// 期限切れのあとにやり直すと、新しいコードを取り直して待つこと
    @Test func restartFetchesNewCode() async {
        let useCase = StubSignInUseCase(
            codeResults: [.success(.sample), .success(.sample)],
            waitResults: [.success(.expired), .success(.signedIn)]
        )
        let viewModel = SignInViewModel(signIn: useCase)

        await viewModel.start()
        #expect(viewModel.phase == .expired)

        await viewModel.start()

        #expect(useCase.requestCount == 2)
        #expect(viewModel.phase == .signedIn)
    }
}
