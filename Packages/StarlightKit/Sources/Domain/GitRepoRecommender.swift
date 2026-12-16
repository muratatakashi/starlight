/// 似ているリポジトリの選定。入力が同じなら結果は常に同じ（決定的）（ADR 0007）
///
/// 1. 対象のリポジトリを除いたものを候補にする
/// 2. トピックの重なり（Jaccard 係数 = 共通のトピック数 ÷ どちらかにあるトピック数）の大きい順。
///    両方ともトピックがなければ 0
/// 3. 同じなら、対象と言語が同じものを先にする（言語が分からないもの同士は同じとみなさない）
/// 4. なお同じなら、スター数の多い順、最後に id の小さい順
/// 5. 先頭から `resultCount` 件を返す。候補が足りなければ、あるだけ返す
nonisolated public struct GitRepoRecommender: Sendable {
    public var resultCount: Int

    public init(resultCount: Int = 2) {
        self.resultCount = resultCount
    }

    public func recommend(for target: GitRepo, in all: [GitRepo]) -> [GitRepo] {
        let targetTopics = Set(target.topics)
        return
            all
            .filter { $0.id != target.id }
            .map { Candidate(gitRepo: $0, target: target, targetTopics: targetTopics) }
            .sorted(by: Candidate.isRankedHigher)
            .prefix(max(0, self.resultCount))
            .map(\.gitRepo)
    }
}

/// 選定の途中で使う、対象のリポジトリから見た候補の値
nonisolated private struct Candidate {
    let gitRepo: GitRepo
    let overlap: TopicOverlap
    let isSameLanguage: Bool

    init(gitRepo: GitRepo, target: GitRepo, targetTopics: Set<String>) {
        self.gitRepo = gitRepo
        self.overlap = TopicOverlap(targetTopics, Set(gitRepo.topics))
        if let language = target.language {
            self.isSameLanguage = language == gitRepo.language
        } else {
            self.isSameLanguage = false
        }
    }

    /// 選定の順序。「多い順」「先にする」は右辺と左辺を入れ替えて `<` で比べる
    static func isRankedHigher(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        if lhs.overlap != rhs.overlap {
            return rhs.overlap < lhs.overlap
        }
        if lhs.isSameLanguage != rhs.isSameLanguage {
            return lhs.isSameLanguage
        }
        if lhs.gitRepo.starCount != rhs.gitRepo.starCount {
            return rhs.gitRepo.starCount < lhs.gitRepo.starCount
        }
        return lhs.gitRepo.id < rhs.gitRepo.id
    }
}

/// トピックの重なり（Jaccard 係数）。小数の誤差で並びが変わらないよう、分子と分母の整数のまま比べる
nonisolated private struct TopicOverlap: Comparable {
    /// 共通のトピック数
    let shared: Int
    /// どちらかにあるトピック数。両方ともトピックがなければ 0
    let union: Int

    init(_ lhs: Set<String>, _ rhs: Set<String>) {
        self.shared = lhs.intersection(rhs).count
        self.union = lhs.union(rhs).count
    }

    /// 係数が 0 のときは分母によらず同じ値として扱う
    static func == (lhs: TopicOverlap, rhs: TopicOverlap) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }

    /// a/b < c/d を a*d < c*b で比べる。分母が 0（両方ともトピックなし）なら係数は 0
    static func < (lhs: TopicOverlap, rhs: TopicOverlap) -> Bool {
        let lhsDenominator = max(1, lhs.union)
        let rhsDenominator = max(1, rhs.union)
        return lhs.shared * rhsDenominator < rhs.shared * lhsDenominator
    }
}
