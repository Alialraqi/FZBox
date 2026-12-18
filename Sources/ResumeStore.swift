import Foundation

struct ResumeEntry: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let posterURL: String?
    var position: Double
    var duration: Double
    var updated: Date

    var progress: Double { duration > 0 ? min(position / duration, 1) : 0 }
    var isResumable: Bool { position > 10 && progress < 0.95 }
}

@MainActor
final class ResumeStore: ObservableObject {
    static let shared = ResumeStore()

    @Published private(set) var entries: [ResumeEntry] = []

    var playingID: String?

    private let key = "resume_entries"

    init() { load() }

    static var enabled: Bool { UserDefaults.standard.bool(forKey: "resumeEnabled") }

    var resumable: [ResumeEntry] {
        guard ResumeStore.enabled else { return [] }
        return entries.filter { $0.isResumable }.sorted { $0.updated > $1.updated }
    }

    var mostRecent: ResumeEntry? {
        resumable.first { $0.id != playingID }
    }

    func entry(for id: String) -> ResumeEntry? {
        guard ResumeStore.enabled else { return nil }
        return entries.first { $0.id == id }
    }

    func update(id: String, title: String, posterURL: String?, position: Double, duration: Double) {
        guard ResumeStore.enabled else { return }
        entries.removeAll { $0.id == id }
        entries.insert(ResumeEntry(id: id, title: title, posterURL: posterURL,
                                   position: position, duration: duration, updated: Date()), at: 0)
        if entries.count > 100 { entries = Array(entries.prefix(100)) }
        persist()
    }

    func clear() {
        entries = []
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([ResumeEntry].self, from: data) {
            entries = decoded
        }
    }
}
