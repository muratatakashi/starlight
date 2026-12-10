/// 指定した時間だけ待つ。テストでは待たずに返す実装に差し替える
protocol Sleeper {
    /// `duration` だけ待つ。待っている間にタスクが取り消されたら `CancellationError` を投げる
    func sleep(for duration: Duration) async throws
}

/// `Task.sleep` で実際に待つ
struct TaskSleeper: Sleeper {
    func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}
