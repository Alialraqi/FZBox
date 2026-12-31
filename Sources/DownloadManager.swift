import Foundation
import UIKit

struct DownloadItem: Codable, Identifiable, Equatable {
    let id: String
    let videoId: String
    let title: String
    let poster: String?
    let quality: String
    let fileName: String
    let sourceURL: String?
    let date: Date
}

enum DownloadStorage {
    static var folder: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func size(of name: String) -> Int64 {
        let url = folder.appendingPathComponent(name)
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var backgroundCompletion: (() -> Void)?

    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        AppDelegate.backgroundCompletion = completionHandler
    }
}

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()
    static let sessionID = "com.frezcode.fzbox.downloads"

    @Published private(set) var items: [DownloadItem] = []
    @Published private(set) var pending: [String: DownloadItem] = [:]
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var paused: Set<String> = []

    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var resumeData: [String: Data] = [:]
    private let storeKey = "download_items"
    private let pendingKey = "download_pending"

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.background(withIdentifier: DownloadManager.sessionID)
        cfg.isDiscretionary = false
        cfg.sessionSendsLaunchEvents = true
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    override init() {
        super.init()
        load()
        restore()
    }

    func start(videoId: String, title: String, poster: String?, stream: Stream) -> String? {
        guard let url = stream.url else { return L.t("no_streams") }
        if url.absoluteString.lowercased().contains(".m3u8") { return L.t("hls_unsupported") }

        let quality = stream.resolution.isEmpty ? "default" : stream.resolution
        let id = "\(videoId)-\(quality)"
        guard items.first(where: { $0.id == id }) == nil, pending[id] == nil else { return nil }

        let meta = DownloadItem(id: id, videoId: videoId, title: title, poster: poster, quality: quality,
                                fileName: id.replacingOccurrences(of: "/", with: "_") + ".mp4",
                                sourceURL: url.absoluteString, date: Date())
        pending[id] = meta
        persistPending()
        launch(meta, resume: nil)
        return nil
    }

    func pause(_ id: String) {
        guard let task = tasks[id] else { return }
        task.cancel(byProducingResumeData: { [weak self] data in
            Task { @MainActor in
                guard let self = self else { return }
                if let data = data { self.resumeData[id] = data }
                self.tasks[id] = nil
                self.paused.insert(id)
            }
        })
    }

    func resume(_ id: String) {
        guard let meta = pending[id] else { return }
        launch(meta, resume: resumeData[id])
        resumeData[id] = nil
    }

    func cancel(_ id: String) {
        tasks[id]?.cancel()
        tasks[id] = nil
        resumeData[id] = nil
        pending[id] = nil
        progress[id] = nil
        paused.remove(id)
        persistPending()
    }

    func delete(_ item: DownloadItem) {
        try? FileManager.default.removeItem(at: fileURL(for: item))
        items.removeAll { $0.id == item.id }
        persist()
    }

    func fileURL(for item: DownloadItem) -> URL {
        DownloadStorage.folder.appendingPathComponent(item.fileName)
    }

    var storageUsed: Int64 {
        items.reduce(0) { $0 + DownloadStorage.size(of: $1.fileName) }
    }

    private func launch(_ meta: DownloadItem, resume: Data?) {
        let task: URLSessionDownloadTask
        if let data = resume {
            task = session.downloadTask(withResumeData: data)
        } else {
            guard let source = meta.sourceURL, let url = URL(string: source) else { return }
            var req = URLRequest(url: url)
            req.setValue(CinemanaAPI.referer, forHTTPHeaderField: "Referer")
            task = session.downloadTask(with: req)
        }
        task.taskDescription = meta.id
        tasks[meta.id] = task
        paused.remove(meta.id)
        if progress[meta.id] == nil { progress[meta.id] = 0 }
        task.resume()
    }

    private func restore() {
        session.getAllTasks { [weak self] running in
            Task { @MainActor in
                guard let self = self else { return }
                for t in running {
                    guard let id = t.taskDescription, let dl = t as? URLSessionDownloadTask,
                          self.pending[id] != nil else { continue }
                    self.tasks[id] = dl
                }
                for id in self.pending.keys where self.tasks[id] == nil {
                    self.paused.insert(id)
                }
            }
        }
    }

    private func finish(id: String, ok: Bool) {
        guard let meta = pending.removeValue(forKey: id) else { return }
        tasks[id] = nil
        resumeData[id] = nil
        progress[id] = nil
        paused.remove(id)
        persistPending()
        if ok {
            items.insert(meta, at: 0)
            persist()
            Notify.send(title: L.t("downloaded"), body: meta.title, id: "dl-\(id)")
        } else {
            Notify.send(title: L.t("download_failed"), body: meta.title, id: "dlf-\(id)")
        }
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(d, forKey: storeKey)
        }
    }

    private func persistPending() {
        if let d = try? JSONEncoder().encode(Array(pending.values)) {
            UserDefaults.standard.set(d, forKey: pendingKey)
        }
    }

    private func load() {
        if let d = UserDefaults.standard.data(forKey: storeKey),
           let v = try? JSONDecoder().decode([DownloadItem].self, from: d) {
            items = v.filter { FileManager.default.fileExists(atPath: DownloadStorage.folder.appendingPathComponent($0.fileName).path) }
        }
        if let d = UserDefaults.standard.data(forKey: pendingKey),
           let v = try? JSONDecoder().decode([DownloadItem].self, from: d) {
            pending = Dictionary(uniqueKeysWithValues: v.map { ($0.id, $0) })
        }
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0, let id = downloadTask.taskDescription else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in DownloadManager.shared.progress[id] = p }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let dest = DownloadStorage.folder.appendingPathComponent(
            id.replacingOccurrences(of: "/", with: "_") + ".mp4")
        var ok = false
        if (200..<300).contains(status) {
            try? FileManager.default.removeItem(at: dest)
            ok = (try? FileManager.default.moveItem(at: location, to: dest)) != nil
        }
        let success = ok
        Task { @MainActor in DownloadManager.shared.finish(id: id, ok: success) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error, let id = task.taskDescription else { return }

        if (error as NSError).code == NSURLErrorCancelled { return }
        Task { @MainActor in DownloadManager.shared.finish(id: id, ok: false) }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            AppDelegate.backgroundCompletion?()
            AppDelegate.backgroundCompletion = nil
        }
    }
}
