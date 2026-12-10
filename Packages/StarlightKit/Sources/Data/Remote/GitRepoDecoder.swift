import Domain
import Foundation
import os

/// 検索の応答を `GitRepoRecord` に変換する。
/// ネットワークとキャッシュの両方でこれを通し、解釈をそろえる
enum GitRepoDecoder {
    private static let _logger = Logger(subsystem: "StarlightKit", category: "GitRepoDecoder")

    /// 壊れた要素は飛ばしてログに残す。
    /// 検索の結果が 0 件なのは正しい応答なので空の配列を返す。要素があるのに 1 件も読めなければ `.decoding` を投げる
    static func decode(_ data: Data) throws(AppError) -> [GitRepoRecord] {
        let response: SearchResponseDTO
        do {
            response = try JSONDecoder().decode(SearchResponseDTO.self, from: data)
        } catch {
            Self._logger.error("検索の応答を読めませんでした: \(String(describing: error), privacy: .public)")
            throw .decoding
        }

        var records: [GitRepoRecord] = []
        for (index, item) in response.items.enumerated() {
            switch item.result {
            case .success(let dto):
                if let record = dto.makeRecord() {
                    records.append(record)
                } else {
                    Self._logger.error("リポジトリの要素 \(index)（id: \(dto.id)）の値が不正なため飛ばしました")
                }
            case .failure(let error):
                Self._logger.error(
                    "リポジトリの要素 \(index) を読めないため飛ばしました: \(String(describing: error), privacy: .public)"
                )
            }
        }

        if records.isEmpty && !response.items.isEmpty {
            throw .decoding
        }
        return records
    }
}
