import SwiftUI
import UIKit

/// 等倍のときの縦方向のドラッグ
public enum ZoomableDismissDrag: Equatable {
    /// 指が動いた。`translation` は指を置いた位置からの移動量（pt）
    case changed(translation: CGSize)
    /// 指を離した（取り消された場合は移動量も速さも 0）
    case ended(translation: CGSize, velocity: CGSize)
}

/// 中身をピンチで拡大縮小し、拡大中は指で移動できるようにする View
///
/// `UIScrollView` を包む。跳ね返りや移動範囲の制限を OS 標準の手触りにするため、SwiftUI のジェスチャーで作らない
/// - 中身は `contentAspectRatio`（幅 / 高さ）の縦横比で、枠に収まる大きさにして中央に置く。拡大中に動かせるのは中身の範囲だけになる
///   - 縦横比が分からない間（`nil`）は、枠いっぱいの大きさで置く。画像なら中身の側で `.fit` にする
/// - 等倍のときは縦にも横にも動かない。等倍のときの縦方向のドラッグは `onDismissDrag` で外に伝える（下スワイプで閉じる操作用）
/// - ダブルタップで、その位置を中心に拡大する。拡大中なら等倍に戻す
/// - 拡大しているかどうかを `isZoomed` で外に伝える。外から `isZoomed` を変えると、画面の中央を中心に拡大・縮小する（VoiceOver の操作用）
/// - 拡大・移動したときに、中身の今の位置と大きさ（ウインドウの座標）を `onContentFrameChange` で外に伝える（拡大したまま閉じる動きの始まりに使う）
public struct ZoomableScrollView<Content: View>: UIViewRepresentable {
    private let _maximumZoomScale: CGFloat
    private let _contentAspectRatio: CGFloat?
    @Binding private var _isZoomed: Bool
    private let _onDismissDrag: ((ZoomableDismissDrag) -> Void)?
    private let _onContentFrameChange: ((CGRect) -> Void)?
    private let _content: Content

    public init(
        maximumZoomScale: CGFloat = 4,
        contentAspectRatio: CGFloat? = nil,
        isZoomed: Binding<Bool>,
        onDismissDrag: ((ZoomableDismissDrag) -> Void)? = nil,
        onContentFrameChange: ((CGRect) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self._maximumZoomScale = maximumZoomScale
        self._contentAspectRatio = contentAspectRatio
        self.__isZoomed = isZoomed
        self._onDismissDrag = onDismissDrag
        self._onContentFrameChange = onContentFrameChange
        self._content = content()
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(hostingController: UIHostingController(rootView: self._content), isZoomed: self.$_isZoomed)
    }

    public func makeUIView(context: Context) -> UIScrollView {
        let scrollView = _ContainerScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = self._maximumZoomScale
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear

        let hostingController = context.coordinator.hostingController
        // 中身の配置は枠で決める。安全領域の余白は中身に足さない
        hostingController.safeAreaRegions = []
        hostingController.view.backgroundColor = .clear
        scrollView.addSubview(hostingController.view)
        scrollView.hostedView = hostingController.view

        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        // 等倍のときだけ始まる縦のドラッグ。拡大中は始まらず、スクロールビューの移動に譲る
        let dismissPan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDismissPan(_:))
        )
        dismissPan.delegate = context.coordinator
        scrollView.addGestureRecognizer(dismissPan)
        scrollView.panGestureRecognizer.require(toFail: dismissPan)
        return scrollView
    }

    public func updateUIView(_ scrollView: UIScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.hostingController.rootView = self._content
        coordinator.isZoomed = self.$_isZoomed
        coordinator.onDismissDrag = self._onDismissDrag
        coordinator.onContentFrameChange = self._onContentFrameChange
        scrollView.maximumZoomScale = self._maximumZoomScale
        (scrollView as? _ContainerScrollView)?.contentAspectRatio = self._contentAspectRatio

        // 最後に伝えた値と違うなら、外から変えられた
        if self._isZoomed != coordinator.reportedIsZoomed {
            coordinator.reportedIsZoomed = self._isZoomed
            if self._isZoomed {
                let bounds = coordinator.hostingController.view.bounds
                coordinator.zoom(scrollView, at: CGPoint(x: bounds.midX, y: bounds.midY))
            } else {
                scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
            }
        }
    }

    public final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        let hostingController: UIHostingController<Content>
        var isZoomed: Binding<Bool>
        var onDismissDrag: ((ZoomableDismissDrag) -> Void)?
        var onContentFrameChange: ((CGRect) -> Void)?
        /// 最後に `isZoomed` へ伝えた値。外から変えられたかどうかの判定に使う
        var reportedIsZoomed = false

        init(hostingController: UIHostingController<Content>, isZoomed: Binding<Bool>) {
            self.hostingController = hostingController
            self.isZoomed = isZoomed
        }

        public func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            self.hostingController.view
        }

        public func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? _ContainerScrollView)?.centerContent()
            let isZoomed = scrollView.minimumZoomScale < scrollView.zoomScale
            self.reportedIsZoomed = isZoomed
            if self.isZoomed.wrappedValue != isZoomed {
                self.isZoomed.wrappedValue = isZoomed
            }
            self._reportContentFrame()
        }

        public func scrollViewDidScroll(_ scrollView: UIScrollView) {
            self._reportContentFrame()
        }

        /// 中身の今の位置と大きさを、ウインドウの座標で伝える
        private func _reportContentFrame() {
            guard let onContentFrameChange = self.onContentFrameChange, let view = self.hostingController.view else {
                return
            }
            onContentFrameChange(view.convert(view.bounds, to: nil))
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView = recognizer.view as? UIScrollView else {
                return
            }
            if scrollView.minimumZoomScale < scrollView.zoomScale {
                scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
            } else {
                self.zoom(scrollView, at: recognizer.location(in: self.hostingController.view))
            }
        }

        @objc func handleDismissPan(_ recognizer: UIPanGestureRecognizer) {
            let translation = recognizer.translation(in: recognizer.view?.window)
            let velocity = recognizer.velocity(in: recognizer.view?.window)
            switch recognizer.state {
            case .changed:
                self.onDismissDrag?(.changed(translation: CGSize(width: translation.x, height: translation.y)))
            case .ended:
                self.onDismissDrag?(
                    .ended(
                        translation: CGSize(width: translation.x, height: translation.y),
                        velocity: CGSize(width: velocity.x, height: velocity.y)
                    )
                )
            case .cancelled, .failed:
                self.onDismissDrag?(.ended(translation: .zero, velocity: .zero))
            default:
                break
            }
        }

        /// 閉じるためのドラッグは、等倍で、縦方向に動かし始めたときだけ始める
        public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
                let scrollView = pan.view as? UIScrollView
            else {
                return true
            }
            guard self.onDismissDrag != nil, scrollView.zoomScale <= scrollView.minimumZoomScale else {
                return false
            }
            let velocity = pan.velocity(in: scrollView)
            return abs(velocity.x) < abs(velocity.y)
        }

        /// `point`（中身の座標）を中心に、ダブルタップの倍率まで拡大する
        func zoom(_ scrollView: UIScrollView, at point: CGPoint) {
            let scale = min(scrollView.maximumZoomScale, _doubleTapZoomScale)
            let size = CGSize(width: scrollView.bounds.width / scale, height: scrollView.bounds.height / scale)
            let rect = CGRect(
                x: point.x - size.width / 2,
                y: point.y - size.height / 2,
                width: size.width,
                height: size.height
            )
            scrollView.zoom(to: rect, animated: true)
        }
    }
}

/// ダブルタップや VoiceOver の操作で拡大するときの倍率
private let _doubleTapZoomScale: CGFloat = 2.5

/// 中身の大きさを枠と縦横比に合わせ、枠より小さい間は中央に置く `UIScrollView`
///
/// 枠の大きさか縦横比が変わったら（回転、iPad の画面分割、画像の読み込み）、等倍に戻してから中身の大きさを決め直す
private final class _ContainerScrollView: UIScrollView {
    weak var hostedView: UIView?
    var contentAspectRatio: CGFloat? {
        didSet {
            if oldValue != self.contentAspectRatio {
                self.setNeedsLayout()
            }
        }
    }
    private var _lastBoundsSize: CGSize = .zero
    private var _lastAspectRatio: CGFloat?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let hostedView = self.hostedView,
            self.bounds.size != self._lastBoundsSize || self.contentAspectRatio != self._lastAspectRatio
        else {
            return
        }
        self._lastBoundsSize = self.bounds.size
        self._lastAspectRatio = self.contentAspectRatio
        self.setZoomScale(self.minimumZoomScale, animated: false)
        let size = self._fittedSize
        hostedView.frame = CGRect(origin: .zero, size: size)
        self.contentSize = size
        self.centerContent()
        self.contentOffset = CGPoint(x: -self.contentInset.left, y: -self.contentInset.top)
    }

    /// 中身が枠より小さい向きは、余白を上下（左右）に等しく取って中央に置く
    func centerContent() {
        let horizontal = max(0, (self.bounds.width - self.contentSize.width) / 2)
        let vertical = max(0, (self.bounds.height - self.contentSize.height) / 2)
        let inset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if self.contentInset != inset {
            self.contentInset = inset
        }
    }

    /// 縦横比を保って枠に収まる大きさ。縦横比が分からなければ枠の大きさ
    private var _fittedSize: CGSize {
        let bounds = self.bounds.size
        guard let ratio = self.contentAspectRatio, 0 < ratio, 0 < bounds.height else {
            return bounds
        }
        if ratio < bounds.width / bounds.height {
            return CGSize(width: bounds.height * ratio, height: bounds.height)
        }
        return CGSize(width: bounds.width, height: bounds.width / ratio)
    }
}
