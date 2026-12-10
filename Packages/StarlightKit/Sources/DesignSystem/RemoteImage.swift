import Kingfisher
import SwiftUI

/// ネットワーク上の画像を表示する部品。Kingfisher を import するのはこのファイルだけにする
///
/// - 表示サイズ（`targetSize`、pt）に合わせて縮小してから表示・キャッシュする。元画像を丸ごとデコードしないので、一覧のメモリを抑えられる。`nil` なら縮小しない（全画面表示で拡大するとき）
/// - 読み込み中は塗りつぶしのプレースホルダ、失敗したら SF Symbols の `photo` を出す
/// - `previewURL` を渡すと、読み込み中と失敗時にはその画像（読み込み済みの縮小画像など）を代わりに出す
/// - 画像を読み込めたら、その大きさを `onLoad` で伝える（全画面表示で縦横比を使う）
/// - 既定では枠いっぱいに敷き詰める（`.fill`）。はみ出した部分は呼び出し側で `clipped()` する。全画面表示では `.fit` で全体を見せる
/// - プレースホルダは装飾なので読み上げない。画像のラベルは呼び出し側で付ける
public struct RemoteImage: View {
    private let _url: URL?
    private let _targetSize: CGSize?
    private let _contentMode: SwiftUI.ContentMode
    private let _previewURL: URL?
    private let _previewTargetSize: CGSize?
    private let _onLoad: ((CGSize) -> Void)?

    @Environment(\.displayScale) private var _displayScale

    /// - Parameters:
    ///   - targetSize: 縮小する大きさ（pt）。`nil` なら元の大きさのまま表示する
    ///   - previewURL: 読み込み中と失敗時に代わりに出す画像
    ///   - previewTargetSize: `previewURL` の縮小の大きさ。読み込み済みの画像と同じ大きさにすると、キャッシュからすぐに出せる
    ///   - onLoad: 画像（`previewURL` の画像を含む）を読み込めたときに、その大きさ（pt）を受け取る
    public init(
        url: URL?,
        targetSize: CGSize?,
        contentMode: SwiftUI.ContentMode = .fill,
        previewURL: URL? = nil,
        previewTargetSize: CGSize? = nil,
        onLoad: ((CGSize) -> Void)? = nil
    ) {
        self._url = url
        self._targetSize = targetSize
        self._contentMode = contentMode
        self._previewURL = previewURL
        self._previewTargetSize = previewTargetSize
        self._onLoad = onLoad
    }

    public var body: some View {
        KFImage(self._url)
            .setProcessor(self._processor)
            .scaleFactor(self._displayScale)
            .placeholder {
                self._placeholder(isFailed: false)
            }
            .onFailureView {
                self._placeholder(isFailed: true)
            }
            .onSuccess { [onLoad = self._onLoad] result in
                onLoad?(result.image.size)
            }
            .fade(duration: 0.2)
            .resizable()
            .aspectRatio(contentMode: self._contentMode)
    }

    private var _processor: any ImageProcessor {
        guard let targetSize = self._targetSize else {
            return DefaultImageProcessor.default
        }
        return DownsamplingImageProcessor(size: targetSize)
    }

    /// 読み込み中と失敗時の表示。代わりの画像があればそれを出す
    @ViewBuilder
    private func _placeholder(isFailed: Bool) -> some View {
        if let previewURL = self._previewURL {
            RemoteImage(
                url: previewURL,
                targetSize: self._previewTargetSize,
                contentMode: self._contentMode,
                onLoad: self._onLoad
            )
        } else if isFailed {
            Self._background
                .overlay {
                    Image(systemName: "photo")
                        .font(.title)
                        .foregroundStyle(.secondary)
                }
        } else {
            Self._background
        }
    }

    /// 読み込み中と失敗時に敷く背景
    private static var _background: some View {
        Rectangle()
            .fill(Color(.secondarySystemFill))
            .accessibilityHidden(true)
    }
}

#Preview("読み込み成功・存在しない URL・URL なし") {
    VStack(spacing: 12) {
        ForEach(
            [
                URL(string: "https://picsum.photos/seed/starlight/800/600"),
                URL(string: "https://example.invalid/not-found.jpg"),
                nil,
            ],
            id: \.self
        ) { url in
            RemoteImage(url: url, targetSize: CGSize(width: 160, height: 120))
                .frame(width: 160, height: 120)
                .clipShape(.rect(cornerRadius: 8))
        }
    }
    .padding()
}
