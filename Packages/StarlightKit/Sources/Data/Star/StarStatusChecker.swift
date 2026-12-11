import Domain
import os

/// 一覧に出したリポジトリのスター状態を、まとめて確かめる（ADR 0006）
///
/// - ログインしていなければ確かめない（すべてスターなしとして出す）
/// - 同時に投げる数を `maxConcurrentRequests` までに絞る
/// - 1 件の失敗は、その 1 件を結果から外すだけにする。トークンが無効・レート制限なら、残りを投げずにやめる
final class StarStatusChecker {
    /// 同時に投げる数の既定値。1 ページ（30 件ほど）を数回に分けて確かめる
    static let defaultMaxConcurrentRequests = 6

    private let _remote: any StarStatusRemoteDataSource
    private let _authRepository: any AuthRepository
    private let _maxConcurrentRequests: Int
    private let _logger = Logger(subsystem: "StarlightKit", category: "StarStatusChecker")

    init(
        remote: any StarStatusRemoteDataSource,
        authRepository: any AuthRepository,
        maxConcurrentRequests: Int = StarStatusChecker.defaultMaxConcurrentRequests
    ) {
        self._remote = remote
        self._authRepository = authRepository
        self._maxConcurrentRequests = max(1, maxConcurrentRequests)
    }

    /// `targets`（id → `owner/repo`）のスター状態を確かめ、確かめられたものだけを返す
    func check(_ targets: [GitRepoID: String]) async -> [GitRepoID: Bool] {
        if self._authRepository.state == .signedOut {
            return [:]
        }
        // id の順に確かめる。順番を決めておくと、ログやテストで追いやすい
        var pending = targets.sorted { $0.key.rawValue < $1.key.rawValue }[...]
        var result: [GitRepoID: Bool] = [:]

        await withTaskGroup(of: (GitRepoID, Result<Bool, AppError>).self) { group in
            var shouldStop = false
            @MainActor func addNext() {
                guard !shouldStop, let (id, fullName) = pending.popFirst() else {
                    return
                }
                group.addTask {
                    (id, await self._check(fullName: fullName))
                }
            }

            for _ in 0..<self._maxConcurrentRequests {
                addNext()
            }
            for await (id, outcome) in group {
                switch outcome {
                case .success(let isStarred):
                    result[id] = isStarred
                case .failure(.unauthorized), .failure(.rateLimited):
                    // 続けても同じ失敗になるので、残りは投げない
                    shouldStop = true
                    self._logger.error("スター状態の確認をやめました: \(String(describing: outcome), privacy: .public)")
                case .failure(let error):
                    self._logger.error("スター状態を確かめられませんでした: \(String(describing: error), privacy: .public)")
                }
                addNext()
            }
        }
        return result
    }

    private func _check(fullName: String) async -> Result<Bool, AppError> {
        do {
            let isStarred = try await self._authRepository.authorized { accessToken throws(AppError) in
                try await self._remote.isStarred(fullName: fullName, accessToken: accessToken)
            }
            return .success(isStarred)
        } catch {
            return .failure(error)
        }
    }
}
