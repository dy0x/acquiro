import ImageIO
import ImageSearchKit
import SwiftUI
import UIKit

/// Loads pictures from the web for the Images section. One ephemeral session: no cookies, no
/// disk cache and no stored credentials, so a picture's site cannot follow the reader between
/// visits, as for the searches themselves. Fetched bytes stay in a small memory cache, so the
/// viewer reuses a thumbnail's download when it is the same address. Every picture is decoded
/// at the size it is drawn, never at full resolution: a Bing result can be a 6,000-pixel photo.
actor RemoteImageLoader {
    static let shared = RemoteImageLoader()

    /// A picture larger than this is not loaded.
    static let byteLimit = 25 * 1024 * 1024

    private let session: URLSession
    private var decoded: [Key: UIImage] = [:]
    private var order: [Key] = []
    private var decodedBytes = 0
    private static let decodedByteLimit = 32 * 1024 * 1024

    private struct Key: Hashable {
        let url: URL
        let maxPixel: Int
    }

    enum Failure: Error { case unreadable }

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 0)
        configuration.timeoutIntervalForRequest = 15
        configuration.httpAdditionalHeaders = ["User-Agent": URLSessionImageTransport.userAgent]
        session = URLSession(configuration: configuration)
    }

    /// The picture at `url`, scaled down so its longer side is at most `maxPixel` pixels.
    func image(at url: URL, maxPixel: Int) async throws -> UIImage {
        let key = Key(url: url, maxPixel: maxPixel)
        if let image = decoded[key] { return image }
        let (bytes, response) = try await session.bytes(for: URLRequest(url: url))
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              response.expectedContentLength <= Int64(Self.byteLimit) else { throw Failure.unreadable }
        var data = Data()
        for try await byte in bytes {
            guard data.count < Self.byteLimit else { throw Failure.unreadable }
            data.append(byte)
        }
        try Task.checkCancellation()
        guard let image = Self.downsample(data, maxPixel: maxPixel) else { throw Failure.unreadable }
        // A suspended download may have been completed by another caller for the same key.
        if let existing = decoded[key] { return existing }
        let cost = Self.cost(of: image)
        if cost <= Self.decodedByteLimit {
            while decodedBytes + cost > Self.decodedByteLimit, !order.isEmpty {
                if let removed = decoded.removeValue(forKey: order.removeFirst()) {
                    decodedBytes -= Self.cost(of: removed)
                }
            }
            decoded[key] = image
            order.append(key)
            decodedBytes += cost
        }
        return image
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return decodedByteLimit + 1 }
        return cgImage.bytesPerRow * cgImage.height
    }

    private static func downsample(_ data: Data, maxPixel: Int) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbnail = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail) else { return nil }
        return UIImage(cgImage: image)
    }
}

enum RemoteImagePhase {
    case loading
    case loaded(UIImage)
    case failed
}

/// A web picture with its loading and failed states drawn by the caller.
struct RemoteImage<Content: View>: View {
    typealias Phase = RemoteImagePhase

    let url: URL
    let maxPixel: Int
    let content: (Phase) -> Content
    @State private var phase = Phase.loading

    init(url: URL, maxPixel: Int, @ViewBuilder content: @escaping (Phase) -> Content) {
        self.url = url
        self.maxPixel = maxPixel
        self.content = content
    }
    /// Retry reloads by changing the task's id.
    @State private var attempt = 0

    var body: some View {
        content(phase)
            .task(id: TaskID(url: url, attempt: attempt)) {
                phase = .loading
                do {
                    phase = .loaded(try await RemoteImageLoader.shared.image(at: url, maxPixel: maxPixel))
                } catch {
                    if !Task.isCancelled { phase = .failed }
                }
            }
            .environment(\.retryRemoteImage, RetryAction { attempt += 1 })
    }

    private struct TaskID: Equatable {
        let url: URL
        let attempt: Int
    }
}

struct RetryAction {
    let action: () -> Void
    func callAsFunction() { action() }
}

extension EnvironmentValues {
    /// Reloads the nearest `RemoteImage`, for a Retry button drawn inside it.
    @Entry var retryRemoteImage = RetryAction {}
}

/// A picture that zooms with a pinch or a double tap, and pans when zoomed: a `UIScrollView`,
/// as Photos uses, rather than gestures rebuilt in SwiftUI.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let label: String

    func makeUIView(context: Context) -> ZoomingScrollView {
        let view = ZoomingScrollView()
        view.imageView.image = image
        view.imageView.accessibilityLabel = label
        return view
    }

    func updateUIView(_ view: ZoomingScrollView, context: Context) {
        if view.imageView.image !== image {
            view.imageView.image = image
            view.setZoomScale(1, animated: false)
        }
        view.imageView.accessibilityLabel = label
    }
}

final class ZoomingScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        addSubview(imageView)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Unzoomed, the picture fills the view and fits inside it; the frame follows rotation.
        if zoomScale == minimumZoomScale, imageView.frame.size != bounds.size {
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
