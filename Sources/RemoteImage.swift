import SwiftUI
import UIKit

final class ImageLoader {
    static let shared = ImageLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.urlCache = URLCache.shared
        c.timeoutIntervalForRequest = 20
        c.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: c)
    }()

    func image(for url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        var req = URLRequest(url: url)
        req.setValue(CinemanaAPI.referer, forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        guard let result = try? await session.data(for: req),
              let http = result.1 as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let img = UIImage(data: result.0) else { return nil }
        cache.setObject(img, forKey: url as NSURL)
        return img
    }
}

struct RemoteImage: View {
    let url: URL?
    var title: String = ""

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Rectangle().fill(Theme.card)
            if let image = image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed || url == nil {
                Text(title)
                    .font(.caption.bold())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(8)
            } else {
                ProgressView()
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        guard let url = url else {
            failed = true
            return
        }
        failed = false
        image = nil
        if let img = await ImageLoader.shared.image(for: url) {
            image = img
        } else {
            failed = true
        }
    }
}
