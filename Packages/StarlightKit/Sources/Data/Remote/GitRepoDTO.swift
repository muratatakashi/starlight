import Domain
import Foundation

/// 検索の応答（`GET /search/repositories`）。要素は 1 件ずつ読めたかどうかを持つ
struct SearchResponseDTO: Decodable {
    let totalCount: Int
    let items: [LossyGitRepoDTO]

    private enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case items
    }
}

/// 1 要素のデコードの失敗で応答全体が失敗しないよう、結果を包む
struct LossyGitRepoDTO: Decodable {
    let result: Result<GitRepoDTO, any Error>

    init(from decoder: any Decoder) throws {
        do {
            self.result = .success(try GitRepoDTO(from: decoder))
        } catch {
            self.result = .failure(error)
        }
    }
}

/// リポジトリ 1 件分。使う項目だけを受け取り、`GitRepoRecord` への変換で値を検証する
struct GitRepoDTO: Decodable {
    let id: Int
    let fullName: String
    let owner: OwnerDTO
    /// 未設定なら null
    let description: String?
    /// GitHub が判定できなければ null
    let language: String?
    /// キーがないこともある
    let topics: [String]
    let stargazersCount: Int
    let forksCount: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case fullName = "full_name"
        case owner
        case description
        case language
        case topics
        case stargazersCount = "stargazers_count"
        case forksCount = "forks_count"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.fullName = try container.decode(String.self, forKey: .fullName)
        self.owner = try container.decode(OwnerDTO.self, forKey: .owner)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.language = try container.decodeIfPresent(String.self, forKey: .language)
        self.topics = try container.decodeIfPresent([String].self, forKey: .topics) ?? []
        self.stargazersCount = try container.decode(Int.self, forKey: .stargazersCount)
        self.forksCount = try container.decode(Int.self, forKey: .forksCount)
    }

    /// 値を検証して `GitRepoRecord` にする。アバターの URL が http(s) でなければ nil
    func makeRecord() -> GitRepoRecord? {
        guard let avatarURL = Self._webURL(self.owner.avatarURL) else {
            return nil
        }
        return GitRepoRecord(
            id: GitRepoID(self.id),
            fullName: self.fullName,
            owner: GitRepoOwner(login: self.owner.login, avatarURL: avatarURL),
            description: self.description,
            language: self.language,
            topics: self.topics,
            forksCount: self.forksCount,
            serverStarCount: self.stargazersCount
        )
    }

    private static func _webURL(_ text: String) -> URL? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        return scheme == "https" || scheme == "http" ? url : nil
    }
}

/// リポジトリの持ち主
struct OwnerDTO: Decodable {
    let login: String
    let avatarURL: String

    private enum CodingKeys: String, CodingKey {
        case login
        case avatarURL = "avatar_url"
    }
}
