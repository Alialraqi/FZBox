import Foundation
import SwiftUI
import UserNotifications
import Network
import BackgroundTasks

@MainActor
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()
    @Published var online = true
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { path in
            let ok = path.status == .satisfied
            Task { @MainActor in NetworkMonitor.shared.online = ok }
        }
        monitor.start(queue: DispatchQueue(label: "fzbox.network"))
    }
}

enum TasteStore {
    private static let key = "taste_counts"

    static func record(_ categories: [String]) {
        var d = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        for c in categories { d[c, default: 0] += 1 }
        UserDefaults.standard.set(d, forKey: key)
    }

    static func topCategories(_ n: Int = 5) -> Set<String> {
        let d = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        return Set(d.sorted { $0.value > $1.value }.prefix(n).map { $0.key })
    }
}

enum Notify {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func send(title: String, body: String, id: String = UUID().uuidString) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }
}

struct FollowedSeries: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let poster: String?
    var knownEpisodes: Int
}

@MainActor
final class FollowStore: ObservableObject {
    static let shared = FollowStore()
    @Published private(set) var items: [FollowedSeries] = []
    private let key = "followed_series"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode([FollowedSeries].self, from: d) {
            items = v
        }
    }

    func isFollowing(_ id: String) -> Bool {
        items.contains { $0.id == id }
    }

    func toggle(id: String, title: String, poster: String?, episodeCount: Int) {
        if let i = items.firstIndex(where: { $0.id == id }) {
            items.remove(at: i)
        } else {
            items.insert(FollowedSeries(id: id, title: title, poster: poster, knownEpisodes: episodeCount), at: 0)
        }
        persist()
    }

    func checkForNewEpisodes() async {
        var updated = items
        for i in updated.indices {
            guard let eps = try? await CinemanaAPI.episodes(updated[i].id) else { continue }
            if eps.count > updated[i].knownEpisodes {
                Notify.send(title: updated[i].title, body: L.t("new_episode_body"),
                            id: "new-\(updated[i].id)-\(eps.count)")
                updated[i].knownEpisodes = eps.count
            }
        }
        items = updated
        persist()
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }
}

enum BackgroundJobs {
    static let refreshID = "com.frezcode.fzbox.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshID, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            schedule()
            let work = Task { @MainActor in
                await FollowStore.shared.checkForNewEpisodes()
                refresh.setTaskCompleted(success: true)
            }
            refresh.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let req = BGAppRefreshTaskRequest(identifier: refreshID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(req)
    }
}
