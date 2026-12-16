import ComposableArchitecture
import Domain
import Foundation
import Testing

@testable import FeaturesTCA

/// 依存クライアント（ADR 0013）のテスト用の値とプレビュー用の値を確かめる
@Suite struct DependencyClientTests {
    /// 差し替えた `gitRepos` の `AsyncStream` から、流した値を順に受け取れること
    @Test func gitReposStreamDeliversValues() async {
        let (stream, continuation) = AsyncStream<[GitRepo]>.makeStream()
        let first = [Self._gitRepo(id: 1)]
        let second = [Self._gitRepo(id: 1), Self._gitRepo(id: 2)]

        await withDependencies {
            $0.gitRepoClient.gitRepos = { stream }
        } operation: {
            @Dependency(\.gitRepoClient) var gitRepoClient
            var iterator = await gitRepoClient.gitRepos().makeAsyncIterator()
            continuation.yield(first)
            continuation.yield(second)
            continuation.finish()

            #expect(await iterator.next() == first)
            #expect(await iterator.next() == second)
            #expect(await iterator.next() == nil)
        }
    }

    /// 差し替えた `state` の `AsyncStream` から、ログインの状態を受け取れること
    @Test func authStateStreamDeliversValues() async {
        let (stream, continuation) = AsyncStream<AuthState>.makeStream()

        await withDependencies {
            $0.authClient.state = { stream }
        } operation: {
            @Dependency(\.authClient) var authClient
            var iterator = await authClient.state().makeAsyncIterator()
            continuation.yield(.signedOut)
            continuation.yield(.signedIn(nil))
            continuation.finish()

            #expect(await iterator.next() == .signedOut)
            #expect(await iterator.next() == .signedIn(nil))
        }
    }

    /// テスト用の値は、差し替えていないエンドポイントを呼ぶとテストの失敗として知らせること
    @Test func testValueReportsUnimplementedEndpoint() async {
        await withKnownIssue {
            _ = try? await GitRepoClient.testValue.search(.default)
        }
        await withKnownIssue {
            try? await ToggleStarClient.testValue.setStarred(true, GitRepoID(1))
        }
    }

    /// プレビュー用の値は、検索に成功し、見本のリポジトリを流すこと
    @Test func previewValueProvidesSampleGitRepos() async throws {
        let client = GitRepoClient.previewValue

        let outcome = try await client.search(.default)
        var iterator = await client.gitRepos().makeAsyncIterator()
        let gitRepos = await iterator.next()

        #expect(outcome == .fresh)
        #expect(gitRepos?.isEmpty == false)
    }

    private static func _gitRepo(id: Int) -> GitRepo {
        GitRepo(
            id: GitRepoID(id),
            fullName: "owner\(id)/repo\(id)",
            owner: GitRepoOwner(login: "owner\(id)", avatarURL: URL(string: "https://example.com/\(id).png")!),
            description: nil,
            language: nil,
            topics: [],
            forksCount: 0,
            starCount: 0,
            isStarred: false
        )
    }
}
