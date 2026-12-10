import Domain
import Foundation
import Testing

@testable import Data

/// 検索の応答のデコード（null やキーの欠けの扱い、壊れた要素の扱い、GitRepo への変換）を確かめる
struct GitRepoDecoderTests {
    /// テスト用のリポジトリ 1 件分。値は JSON の書き方のまま持つ。
    /// `overrides` で一部の値を差し替え、nil を入れるとキーを消す
    private func _item(_ overrides: [String: String?] = [:]) -> String {
        var item: [String: String] = [
            "id": "1",
            "full_name": "\"example/alpha\"",
            "owner": "{\"login\": \"example\", \"avatar_url\": \"https://example.com/a.png\"}",
            "description": "\"説明\"",
            "language": "\"Swift\"",
            "topics": "[\"ios\", \"swiftui\"]",
            "stargazers_count": "120",
            "forks_count": "8",
        ]
        for (key, value) in overrides {
            item[key] = value
        }
        let fields = item.keys.sorted().map { key in "\"\(key)\": \(item[key] ?? "null")" }
        return "{" + fields.joined(separator: ", ") + "}"
    }

    private func _response(_ items: [String]) -> Data {
        Data(("{\"total_count\": \(items.count), \"items\": [" + items.joined(separator: ", ") + "]}").utf8)
    }

    // MARK: - 変換

    /// 応答の各項目が、取り違えずに対応する値になること
    @Test func convertsAllFields() throws {
        let record = try #require(try GitRepoDecoder.decode(self._response([self._item()])).first)

        #expect(record.id == GitRepoID(1))
        #expect(record.fullName == "example/alpha")
        #expect(record.owner == GitRepoOwner(login: "example", avatarURL: URL(string: "https://example.com/a.png")!))
        #expect(record.description == "説明")
        #expect(record.language == "Swift")
        #expect(record.topics == ["ios", "swiftui"])
        #expect(record.serverStarCount == 120)
        #expect(record.forksCount == 8)
    }

    /// description と language が null でも読めること（GitHub は未設定のとき null を返す）
    @Test func acceptsNullDescriptionAndLanguage() throws {
        let item = self._item(["description": "null", "language": "null"])
        let record = try #require(try GitRepoDecoder.decode(self._response([item])).first)

        #expect(record.description == nil)
        #expect(record.language == nil)
    }

    /// topics のキーがなければ、トピックなしとして読むこと
    @Test func treatsMissingTopicsAsEmpty() throws {
        let record = try #require(try GitRepoDecoder.decode(self._response([self._item(["topics": nil])])).first)

        #expect(record.topics.isEmpty)
    }

    /// 応答の順のまま返すこと
    @Test func keepsResponseOrder() throws {
        let data = self._response([self._item(["id": "3"]), self._item(["id": "1"]), self._item(["id": "2"])])

        #expect(try GitRepoDecoder.decode(data).map(\.id.rawValue) == [3, 1, 2])
    }

    // MARK: - 壊れた要素

    /// 壊れた要素が 1 件あっても、その要素だけを飛ばしてほかは読むこと
    @Test(
        arguments: [
            ["full_name": nil],  // 必須のキーがない
            ["owner": "null"],  // 持ち主がない
            ["owner": "{\"login\": \"x\", \"avatar_url\": \"not a url\"}"],  // アバターの URL が http(s) ではない
            ["stargazers_count": "\"多い\""],  // 型が違う
        ] as [[String: String?]]
    )
    func skipsBrokenItemAndKeepsOthers(broken: [String: String?]) throws {
        var brokenWithID = broken
        brokenWithID["id"] = "2"
        let data = self._response([self._item(["id": "1"]), self._item(brokenWithID), self._item(["id": "3"])])

        #expect(try GitRepoDecoder.decode(data).map(\.id.rawValue) == [1, 3])
    }

    /// 検索の結果が 0 件なのは正しい応答なので、空の配列を返すこと
    @Test func returnsEmptyForNoResults() throws {
        #expect(try GitRepoDecoder.decode(self._response([])).isEmpty)
    }

    /// 要素があるのに 1 件も読めないときは、デコードのエラーにすること
    @Test func throwsDecodingWhenEveryItemIsBroken() {
        let data = self._response([self._item(["full_name": nil]), self._item(["owner": "null"])])

        #expect(throws: AppError.decoding) {
            try GitRepoDecoder.decode(data)
        }
    }

    /// 検索の応答の形でないもの（items がない、配列、JSON でない文字列、空）は、デコードのエラーにすること
    @Test(arguments: ["{}", "[]", "not json", ""])
    func throwsDecodingForMalformedResponse(json: String) {
        #expect(throws: AppError.decoding) {
            try GitRepoDecoder.decode(Data(json.utf8))
        }
    }

    // MARK: - fixture

    /// テスト用の自作の応答（Fixtures/search.json）を 6 件すべて読めること
    @Test func decodesEveryItemOfFixture() throws {
        let url = try #require(
            Bundle.module.url(forResource: "search", withExtension: "json", subdirectory: "Fixtures")
        )

        let records = try GitRepoDecoder.decode(try Data(contentsOf: url))

        #expect(records.count == 6)
        #expect(Set(records.map(\.id)).count == 6)
        #expect(records.filter { $0.language == nil }.count == 1)
    }

    // MARK: - GitRepo への変換

    /// GitRepo にするとき、今のスター状態に合わせてスター数を計算し直すこと
    @Test func makesGitRepoWithResolvedStarCount() throws {
        let record = try #require(try GitRepoDecoder.decode(self._response([self._item()])).first)

        let notStarred = record.makeGitRepo(serverIsStarred: false, isStarred: false)
        let starred = record.makeGitRepo(serverIsStarred: false, isStarred: true)
        let unstarred = record.makeGitRepo(serverIsStarred: true, isStarred: false)

        #expect(notStarred.starCount == 120)
        #expect(notStarred.isStarred == false)
        #expect(starred.starCount == 121)
        #expect(starred.isStarred == true)
        #expect(unstarred.starCount == 119)
        #expect(starred.fullName == record.fullName)
    }
}
