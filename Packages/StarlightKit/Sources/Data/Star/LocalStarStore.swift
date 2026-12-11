import Domain
import Foundation
import SwiftData
import os

/// スター状態を端末（SwiftData）に保存する。段階 1 の保存先で、段階 2 のあともプレビューと UI テストで使う（ADR 0004）
final class LocalStarStore: StarStore {
    private static let _logger = Logger(subsystem: "StarlightKit", category: "LocalStarStore")

    /// `ModelContext` はコンテナを強く参照しないので、コンテナが解放されないようにここで持つ
    private let _container: ModelContainer
    private let _context: ModelContext

    init(container: ModelContainer) {
        self._container = container
        self._context = container.mainContext
    }

    /// スターの保存に使う `ModelContainer` を作る
    static func makeContainer(isStoredInMemoryOnly: Bool) throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: isStoredInMemoryOnly)
        return try ModelContainer(for: StarRecord.self, configurations: configuration)
    }

    /// 保存先を作る。端末への保存先を作れなければ、メモリ上の保存先で続ける
    /// （スターはアプリを終了すると消えるが、一覧と詳細は使える）
    static func make(
        makeContainer: @MainActor (_ isStoredInMemoryOnly: Bool) throws -> ModelContainer = LocalStarStore.makeContainer
    ) throws -> LocalStarStore {
        do {
            return LocalStarStore(container: try makeContainer(false))
        } catch {
            Self._logger.error(
                "スターの保存先を作れないため、メモリ上で続けます: \(String(describing: error), privacy: .public)"
            )
            return LocalStarStore(container: try makeContainer(true))
        }
    }

    func loadAll() throws(AppError) -> [GitRepoID: Bool] {
        do {
            let records = try self._context.fetch(FetchDescriptor<StarRecord>())
            return Dictionary(
                records.map { (GitRepoID($0.gitRepoID), $0.isStarred) },
                uniquingKeysWith: { _, last in last }
            )
        } catch {
            throw .persistence
        }
    }

    func save(isStarred: Bool, for id: GitRepoID) throws(AppError) {
        let rawID = id.rawValue
        do {
            var descriptor = FetchDescriptor<StarRecord>(predicate: #Predicate { $0.gitRepoID == rawID })
            descriptor.fetchLimit = 1
            if let record = try self._context.fetch(descriptor).first {
                record.isStarred = isStarred
                record.updatedAt = .now
            } else {
                self._context.insert(StarRecord(gitRepoID: rawID, isStarred: isStarred, updatedAt: .now))
            }
            try self._context.save()
        } catch {
            // 保存に失敗した変更を取り消して、次の保存に持ち越さない
            self._context.rollback()
            throw .persistence
        }
    }
}

// MARK: - StarStore

extension LocalStarStore {
    var isCountedInStarCount: Bool {
        false
    }

    func loadStates(for targets: [GitRepoID: String]) async -> [GitRepoID: Bool] {
        do {
            return try self.loadAll()
        } catch {
            // 読めなくても一覧は表示できるので、保存済みのスターなしで続ける
            Self._logger.error("保存済みのスターを読み込めませんでした")
            return [:]
        }
    }

    func save(isStarred: Bool, id: GitRepoID, fullName: String) async throws(AppError) {
        try self.save(isStarred: isStarred, for: id)
    }
}
