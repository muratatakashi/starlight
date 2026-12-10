import Domain
import Foundation

/// 既定の検索の応答を保存する。オフラインで起動したときに出すためのもので、
/// 再取得できるデータなので、OS が消してよい Caches ディレクトリに置く（ADR 0008）。
/// どの検索の応答を保存するかは呼び出し側（Repository）が決める
final class SearchResponseCache {
    /// 保存先のファイル
    let fileURL: URL

    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]) {
        self.fileURL = directory.appending(path: "search.json", directoryHint: .notDirectory)
    }

    /// 応答を保存する。書き込みはアトミックに行い、途中で失敗しても前のファイルを壊さない
    func save(_ data: Data) throws(AppError) {
        do {
            try FileManager.default.createDirectory(
                at: self.fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: self.fileURL, options: .atomic)
        } catch {
            throw .persistence
        }
    }

    /// 保存した応答を読む。ファイルがない・読めないときは nil
    func load() -> Data? {
        try? Data(contentsOf: self.fileURL)
    }
}
