import Foundation
import Testing

@testable import Data

/// 既定の検索の応答のキャッシュ（Caches ディレクトリのファイル）の保存と読み込みを確かめる
struct SearchResponseCacheTests {
    /// テストごとに別の一時ディレクトリ（まだ作られていない）を使う
    private let _directory = FileManager.default.temporaryDirectory
        .appending(path: "SearchResponseCacheTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// まだ何も保存していないときは、nil を返すこと
    @Test func returnsNilWhenNothingIsSaved() {
        let cache = SearchResponseCache(directory: self._directory)

        #expect(cache.load() == nil)
    }

    /// 保存した内容をそのまま読めること
    @Test func loadsWhatWasSaved() throws {
        let cache = SearchResponseCache(directory: self._directory)
        let data = Data("[1]".utf8)

        try cache.save(data)

        #expect(cache.load() == data)
    }

    /// もう一度保存すると、前の内容を上書きすること
    @Test func overwritesThePreviousData() throws {
        let cache = SearchResponseCache(directory: self._directory)

        try cache.save(Data("[1]".utf8))
        try cache.save(Data("[2]".utf8))

        #expect(cache.load() == Data("[2]".utf8))
    }

    /// アプリを起動し直しても（別のインスタンスからでも）読めること
    @Test func persistsAcrossInstances() throws {
        // 同じディレクトリを使う別のインスタンス（アプリの再起動に相当）からも読める
        try SearchResponseCache(directory: self._directory).save(Data("[3]".utf8))

        #expect(SearchResponseCache(directory: self._directory).load() == Data("[3]".utf8))
    }

    /// 既定の保存先が Caches ディレクトリの search.json であること
    @Test func defaultCacheLivesInCachesDirectory() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]

        #expect(SearchResponseCache().fileURL.path().hasPrefix(caches.path()))
        #expect(SearchResponseCache().fileURL.lastPathComponent == "search.json")
    }
}
