import SwiftUI

/// 詳細に出すオーナーのアバター（円形）。タップすると、アバターが元の位置から広がって全画面表示になる（`ZoomableImageViewer`）
///
/// 全画面表示の状態（開いているか、元の位置、縦横比）はこの部品の中だけで使うので、ViewModel には持たせず、ここに閉じる
public struct OwnerAvatarButton: View {
    private let _url: URL?
    private let _login: String

    /// 全画面表示を出しているか
    @State private var _isShowingViewer = false
    /// アバターの位置と大きさ（`.global` の座標）。全画面表示はここから広がり、ここへ戻る
    @State private var _frame = CGRect.zero
    /// 読み込んだアバターの縦横比（幅 / 高さ）。読み込めた画像だけが値を持つので、全画面表示を開けるかどうかの判定にも使う
    @State private var _aspectRatio: CGFloat?
    /// アバターの直径。タップして開くので、押しやすい 44pt を下限にし、Dynamic Type に合わせて大きくする
    @ScaledMetric(relativeTo: .headline) private var _diameter: CGFloat = 44

    public init(url: URL?, login: String) {
        self._url = url
        self._login = login
    }

    public var body: some View {
        // 読み込み中と読み込みに失敗したときは、全画面表示を開かない（拡大して見るものがない）。
        // ボタンを付け外しすると画像が作り直されて読み込み直すので、ボタンは残したまま、タップと読み上げだけを切り替える
        let canOpenViewer = self._aspectRatio != nil
        Button {
            guard canOpenViewer else {
                return
            }
            self._setShowingViewer(true)
        } label: {
            RemoteImage(url: self._url, targetSize: self._targetSize) { size in
                if 0 < size.height {
                    self._aspectRatio = size.width / size.height
                }
            }
            .frame(width: self._diameter, height: self._diameter)
            .clipShape(.circle)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                self._frame = frame
            }
            // 全画面表示の間は、広がった画像と重ならないよう元の画像を隠す
            .opacity(self._isShowingViewer ? 0 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(canOpenViewer)
        .accessibilityIdentifier("detail.avatar")
        .accessibilityAddTraits(.isImage)
        .accessibilityRemoveTraits(canOpenViewer ? [] : .isButton)
        .accessibilityLabel(self._accessibilityLabel)
        .accessibilityHint(
            canOpenViewer ? Text("detail.avatar.accessibilityHint", bundle: .module) : Text(verbatim: "")
        )
        .fullScreenCover(isPresented: self.$_isShowingViewer) {
            ZoomableImageViewer(
                previewURL: self._url,
                previewTargetSize: self._targetSize,
                fullURL: self._url,
                sourceFrame: self._frame,
                sourceCornerRadius: self._diameter / 2,
                imageAspectRatio: self._aspectRatio,
                accessibilityLabel: self._accessibilityLabel
            ) {
                self._setShowingViewer(false)
            }
            // 開く・閉じる動きはビューアが自分で描くので、全画面は透明にしてアニメーションなしで出し入れする
            .presentationBackground(.clear)
        }
    }

    private var _accessibilityLabel: Text {
        Text("detail.avatar.accessibilityLabel \(self._login)", bundle: .module)
    }

    /// アバターを縮小する大きさ。全画面ビューアにも同じ大きさを渡し、読み込み済みの画像をキャッシュから先に出す
    private var _targetSize: CGSize {
        CGSize(width: self._diameter, height: self._diameter)
    }

    /// 全画面表示をアニメーションなしで出し入れする。動きは `ZoomableImageViewer` が描く
    private func _setShowingViewer(_ isShowing: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self._isShowingViewer = isShowing
        }
    }
}
