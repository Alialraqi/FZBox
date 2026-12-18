import SwiftUI

struct DownloadsView: View {
    @ObservedObject private var manager = DownloadManager.shared
    @ObservedObject private var net = NetworkMonitor.shared
    @AppStorage("appLang") private var lang = "ar"

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(L.t("storage_used"))
                        Spacer()
                        Text(bytes(manager.storageUsed)).foregroundStyle(.secondary)
                    }
                }

                if !manager.pending.isEmpty {
                    Section(L.t("downloading")) {
                        ForEach(Array(manager.pending.values).sorted { $0.date > $1.date }) { item in
                            activeRow(item)
                        }
                    }
                }

                Section(L.t("downloaded_files")) {
                    ForEach(manager.items) { item in
                        NavigationLink {
                            PlayerView(id: item.videoId, title: item.title,
                                       poster: item.poster.flatMap { URL(string: $0) },
                                       localFile: manager.fileURL(for: item))
                        } label: {
                            doneRow(item)
                        }
                        .listRowBackground(Theme.card)
                    }
                    .onDelete { offsets in
                        for t in offsets.map({ manager.items[$0] }) { manager.delete(t) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(L.t("downloads"))
            .overlay {
                if manager.items.isEmpty && manager.pending.isEmpty {
                    Text(L.t("no_downloads")).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func activeRow(_ item: DownloadItem) -> some View {
        let isPaused = manager.paused.contains(item.id)
        let value = manager.progress[item.id] ?? 0
        return HStack(spacing: 12) {
            PosterView(url: item.poster.flatMap { URL(string: $0) }, title: item.title)
                .frame(width: 46)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.subheadline.bold()).foregroundStyle(.white).lineLimit(1)
                ProgressView(value: value).tint(Theme.accent)
                Text(isPaused ? L.t("paused") : "\(Int(value * 100))%")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                if isPaused { manager.resume(item.id) } else { manager.pause(item.id) }
            } label: {
                Image(systemName: isPaused ? "play.circle.fill" : "pause.circle.fill").font(.title2)
            }
            .buttonStyle(.plain)
            Button {
                manager.cancel(item.id)
            } label: {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .listRowBackground(Theme.card)
    }

    private func doneRow(_ item: DownloadItem) -> some View {
        HStack(spacing: 12) {
            PosterView(url: item.poster.flatMap { URL(string: $0) }, title: item.title)
                .frame(width: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.subheadline.bold()).foregroundStyle(.white).lineLimit(1)
                Text("\(item.quality) · \(bytes(DownloadStorage.size(of: item.fileName)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func bytes(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }
}
