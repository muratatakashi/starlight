@testable import FeaturesMVVM

/// テスト用の待ち。ふだんはすぐ返し、`blockingCallCount` 回分だけは取り消されるまで返さない
final class StubSleeper: Sleeper {
    /// この回数分の `sleep(for:)` は、取り消されるまで返さない（入力の途中で次の文字が来た状況を作る）
    var blockingCallCount = 0
    /// 待つように言われた時間（呼ばれた順）
    private(set) var durations: [Duration] = []

    func sleep(for duration: Duration) async throws {
        self.durations.append(duration)
        if 0 < self.blockingCallCount {
            self.blockingCallCount -= 1
            try await Task.sleep(for: .seconds(3_600))
        }
    }
}
