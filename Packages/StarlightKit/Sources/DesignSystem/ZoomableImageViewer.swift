import SwiftUI

/// 画像の全画面ビューア。URL だけを受け取る汎用部品
///
/// - 開くときは、画像が元の位置（`sourceFrame`）から全画面の大きさまで広がり、背景の黒がフェードインする（Hero のような動き）。閉じるときは逆の動きで元の位置へ戻る
///   - 「視差効果を減らす」がオンのときは、画像を動かさない。元の位置の画像と全画面の位置の画像をクロスフェードで切り替える
///   - 呼び出し側は、アニメーションなしの透明な全画面（`fullScreenCover` + `.presentationBackground(.clear)`）で出す
///   - `onClose` が呼ばれたら、アニメーションなしで閉じる
/// - 先に読み込み済みの縮小画像（`previewURL`）を出し、元の大きさの画像（`fullURL`）の読み込みが終わったら差し替える
/// - ピンチ・ダブルタップで拡大縮小し、拡大中は指で移動できる（`ZoomableScrollView`）
/// - 左上の閉じるボタンか、等倍のときの縦方向のドラッグで閉じる。拡大したまま閉じるときは、今の見え方の位置と大きさから元の位置へ縮む。ドラッグ中は画像が指について縮み、背景が薄くなる
/// - 背景は黒で、ステータスバーを隠す
/// - VoiceOver では最初に閉じるボタンへフォーカスを当てる。拡大・縮小はカスタムアクションでも操作できる
public struct ZoomableImageViewer: View {
    private let _previewURL: URL?
    private let _previewTargetSize: CGSize
    private let _fullURL: URL?
    private let _sourceFrame: CGRect
    private let _sourceCornerRadius: CGFloat
    private let _initialImageAspectRatio: CGFloat?
    private let _accessibilityLabel: Text
    private let _onClose: () -> Void

    /// 開く・閉じるアニメーションの途中か、全画面で表示中か
    private enum _Phase {
        case opening
        case presented
        case closing
    }

    @State private var _phase = _Phase.opening
    /// アニメーションする画像が全画面の位置にあるか（`false` なら元の位置）
    @State private var _isExpanded = false
    @State private var _isZoomed = false
    /// 閉じるためのドラッグの移動量
    @State private var _dragTranslation = CGSize.zero
    /// 読み込んだ画像の縦横比（幅 / 高さ）。拡大中に画像の外の黒い帯まで動かさないために使う
    @State private var _imageAspectRatio: CGFloat?
    /// 拡大中の画像の、画面の上での位置と大きさ（`.global` の座標）。スクロールのたびに書き換えるので、画面を描き直さない入れ物に置く
    @State private var _zoomedFrame = _FrameBox()
    /// 閉じる動きを始める位置（`.global` の座標）。拡大したまま閉じるときだけ値を持つ
    @State private var _closingStartFrame: CGRect?
    @AccessibilityFocusState private var _isCloseButtonFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var _reduceMotion

    /// - Parameters:
    ///   - previewURL: 先に出す縮小画像
    ///   - previewTargetSize: 縮小画像の大きさ（pt）。呼び出し元で表示したときと同じにすると、キャッシュからすぐに出せる
    ///   - fullURL: 元の大きさの画像
    ///   - sourceFrame: 元の画像の位置と大きさ（`.global` の座標）。開くときはここから広がり、閉じるときはここへ戻る
    ///   - sourceCornerRadius: 元の画像の角丸
    ///   - imageAspectRatio: 呼び出し元で読み込み済みなら、その画像の縦横比（幅 / 高さ）。開く動きの行き先を最初から正しい大きさにする
    ///   - accessibilityLabel: 画像の読み上げのラベル
    ///   - onClose: 閉じるアニメーションが終わったとき
    public init(
        previewURL: URL?,
        previewTargetSize: CGSize,
        fullURL: URL?,
        sourceFrame: CGRect,
        sourceCornerRadius: CGFloat = 0,
        imageAspectRatio: CGFloat? = nil,
        accessibilityLabel: Text,
        onClose: @escaping () -> Void
    ) {
        self._previewURL = previewURL
        self._previewTargetSize = previewTargetSize
        self._fullURL = fullURL
        self._sourceFrame = sourceFrame
        self._sourceCornerRadius = sourceCornerRadius
        self._initialImageAspectRatio = imageAspectRatio
        self._accessibilityLabel = accessibilityLabel
        self._onClose = onClose
    }

    public var body: some View {
        GeometryReader { proxy in
            let containerFrame = proxy.frame(in: .global)
            let source = self._sourceFrame.offsetBy(dx: -containerFrame.minX, dy: -containerFrame.minY)
            let target = Self._fittedRect(ratio: self._aspectRatio, in: proxy.size)
            ZStack {
                Color.black
                    .opacity(self._backgroundOpacity(containerHeight: proxy.size.height))
                if self._phase == .presented {
                    self._zoomableImage(containerHeight: proxy.size.height)
                } else {
                    let expanded = self._expandedRect(
                        target,
                        containerFrame: containerFrame,
                        containerHeight: proxy.size.height
                    )
                    if self._reduceMotion {
                        // 動かさずに、元の位置の画像と全画面の位置の画像を入れ替える。
                        // 元の位置にも画像を出しておくと、詳細画面の画像が隠れている間も、その場所が空かない
                        self._movingImage(rect: source, cornerRadius: self._sourceCornerRadius)
                            .opacity(self._isExpanded ? 0 : 1)
                        self._movingImage(rect: expanded, cornerRadius: 0)
                            .opacity(self._isExpanded ? 1 : 0)
                    } else {
                        self._movingImage(
                            rect: self._isExpanded ? expanded : source,
                            cornerRadius: self._isExpanded ? 0 : self._sourceCornerRadius
                        )
                    }
                }
            }
        }
        // 位置の計算は画面全体で行う。元の画像の位置（`.global`）と、全画面で表示中の画像の位置を揃えるため
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            self._closeButton
                .opacity(self._phase == .presented && self._dragTranslation == .zero ? 1 : 0)
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .onAppear {
            self._open()
        }
    }

    /// 全画面で表示中の画像。ピンチ・ダブルタップで拡大でき、等倍のときは縦のドラッグで閉じられる
    private func _zoomableImage(containerHeight: CGFloat) -> some View {
        ZoomableScrollView(
            // 開く動きの行き先と同じ縦横比にして、全画面に切り替わったときに大きさが変わらないようにする
            contentAspectRatio: self._aspectRatio,
            isZoomed: self.$_isZoomed,
            onDismissDrag: { drag in
                self._handleDismissDrag(drag)
            },
            onContentFrameChange: { [zoomedFrame = self._zoomedFrame] frame in
                zoomedFrame.rect = frame
            },
            content: {
                // 中身の枠は画像の縦横比に合わせてあるので、枠いっぱいに出す。
                // 読み込みに失敗したときの灰色の四角も、開く動きの行き先と同じ大きさになる
                Color.clear
                    .overlay {
                        RemoteImage(
                            url: self._fullURL,
                            targetSize: nil,
                            contentMode: .fill,
                            previewURL: self._previewURL,
                            previewTargetSize: self._previewTargetSize
                        ) { size in
                            if 0 < size.height {
                                self._imageAspectRatio = size.width / size.height
                            }
                        }
                    }
                    .clipped()
            }
        )
        .scaleEffect(self._dragScale(containerHeight: containerHeight))
        .offset(self._dragTranslation)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(self._accessibilityLabel)
        .accessibilityAddTraits(.isImage)
        .accessibilityAction(named: Text("viewer.zoomIn", bundle: .module)) {
            self._isZoomed = true
        }
        .accessibilityAction(named: Text("viewer.zoomOut", bundle: .module)) {
            self._isZoomed = false
        }
    }

    /// 開く・閉じるアニメーション中の画像。元の画像と同じく枠いっぱいに敷き詰め、`rect` の位置と大きさで出す
    private func _movingImage(rect: CGRect, cornerRadius: CGFloat) -> some View {
        RemoteImage(url: self._previewURL, targetSize: self._previewTargetSize)
            .frame(width: rect.width, height: rect.height)
            .clipShape(.rect(cornerRadius: cornerRadius))
            .position(x: rect.midX, y: rect.midY)
            .accessibilityHidden(true)
    }

    private var _closeButton: some View {
        Button {
            self._close()
        } label: {
            Label {
                Text("viewer.close", bundle: .module)
            } icon: {
                Image(systemName: "xmark")
            }
            .labelStyle(.iconOnly)
            .font(.title3.weight(.semibold))
            .padding(4)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityIdentifier("viewer.close")
        .accessibilityFocused(self.$_isCloseButtonFocused)
        .padding()
    }

    // MARK: - 開く・閉じる

    private func _open() {
        withAnimation(self._transitionAnimation) {
            self._isExpanded = true
        } completion: {
            self._phase = .presented
            self._isCloseButtonFocused = true
        }
    }

    /// 今の位置（ドラッグ中ならその位置）から、元の位置へ戻してから閉じる
    private func _close() {
        guard self._phase == .presented else {
            return
        }
        // 拡大したまま閉じるときは、今の見え方の位置と大きさから縮み始める
        if self._isZoomed {
            self._closingStartFrame = self._zoomedFrame.rect
        }
        self._phase = .closing
        withAnimation(self._transitionAnimation) {
            self._isExpanded = false
            // 「視差効果を減らす」がオンのときは、ドラッグした位置のまま消す
            if !self._reduceMotion {
                self._dragTranslation = .zero
            }
        } completion: {
            self._onClose()
        }
    }

    private func _handleDismissDrag(_ drag: ZoomableDismissDrag) {
        switch drag {
        case .changed(let translation):
            self._dragTranslation = translation
        case .ended(let translation, let velocity):
            // 指を離したあとも同じ速さで 0.2 秒動いたと見なした位置で、閉じるかどうかを決める
            let projected = abs(translation.height + velocity.height * 0.2)
            if Self._dismissDistance < projected {
                self._close()
            } else {
                withAnimation(Self._animation) {
                    self._dragTranslation = .zero
                }
            }
        }
    }

    // MARK: - 位置と見た目の計算

    /// 開く・閉じるアニメーション。ドラッグをやめて元の位置に戻すときにも使う
    private static let _animation = Animation.spring(duration: 0.4, bounce: 0.12)
    /// 「視差効果を減らす」がオンのときの、開く・閉じるクロスフェード
    private static let _crossFadeAnimation = Animation.easeInOut(duration: 0.3)
    /// これより大きく縦に動かしたら閉じる（pt）
    private static let _dismissDistance: CGFloat = 120

    private var _transitionAnimation: Animation {
        self._reduceMotion ? Self._crossFadeAnimation : Self._animation
    }

    /// 画像の縦横比。ここで読み込んだ画像、呼び出し元から渡された値、元の画像の枠の縦横比の順に使う
    private var _aspectRatio: CGFloat? {
        if let ratio = self._imageAspectRatio ?? self._initialImageAspectRatio {
            return ratio
        }
        guard 0 < self._sourceFrame.height else {
            return nil
        }
        return self._sourceFrame.width / self._sourceFrame.height
    }

    /// 背景の黒の濃さ。開く前・閉じたあとは透明、ドラッグで離れるほど薄くする
    private func _backgroundOpacity(containerHeight: CGFloat) -> Double {
        guard self._isExpanded, 0 < containerHeight else {
            return 0
        }
        let progress = min(1, abs(self._dragTranslation.height) / (containerHeight / 2))
        return 1 - progress * 0.7
    }

    /// ドラッグで離れるほど画像を小さくする（最小 0.6 倍）
    private func _dragScale(containerHeight: CGFloat) -> CGFloat {
        guard 0 < containerHeight else {
            return 1
        }
        let progress = min(1, abs(self._dragTranslation.height) / containerHeight)
        return 1 - progress * 0.4
    }

    /// 全画面に広がっているときの画像の位置。拡大したまま閉じ始めたときはその位置、それ以外はドラッグを反映した位置
    private func _expandedRect(_ target: CGRect, containerFrame: CGRect, containerHeight: CGFloat) -> CGRect {
        if let start = self._closingStartFrame {
            return start.offsetBy(dx: -containerFrame.minX, dy: -containerFrame.minY)
        }
        return self._draggedRect(target, containerHeight: containerHeight)
    }

    /// ドラッグの移動量と縮小を反映した、全画面での画像の位置
    private func _draggedRect(_ rect: CGRect, containerHeight: CGFloat) -> CGRect {
        let scale = self._dragScale(containerHeight: containerHeight)
        let size = CGSize(width: rect.width * scale, height: rect.height * scale)
        return CGRect(
            x: rect.midX - size.width / 2 + self._dragTranslation.width,
            y: rect.midY - size.height / 2 + self._dragTranslation.height,
            width: size.width,
            height: size.height
        )
    }

    /// 縦横比を保って `size` に収まり、中央に置いた位置。縦横比が分からなければ `size` いっぱい
    private static func _fittedRect(ratio: CGFloat?, in size: CGSize) -> CGRect {
        guard let ratio, 0 < ratio, 0 < size.height else {
            return CGRect(origin: .zero, size: size)
        }
        let fitted =
            ratio < size.width / size.height
            ? CGSize(width: size.height * ratio, height: size.height)
            : CGSize(width: size.width, height: size.width / ratio)
        return CGRect(
            x: (size.width - fitted.width) / 2,
            y: (size.height - fitted.height) / 2,
            width: fitted.width,
            height: fitted.height
        )
    }
}

/// 値を書き換えても画面を描き直さない入れ物。スクロールのたびに変わる値を、必要になるまで持っておく
private final class _FrameBox {
    var rect: CGRect?
}
