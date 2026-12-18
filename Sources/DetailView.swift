import SwiftUI

struct DetailView: View {
    let video: Video

    @State private var info: Video?
    @State private var episodes: [Episode] = []
    @State private var streams: [Stream] = []
    @State private var loaded = false
    @State private var message: String?
    @ObservedObject private var resume = ResumeStore.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @ObservedObject private var follows = FollowStore.shared
    @AppStorage("appLang") private var lang = "ar"

    private var shown: Video { info ?? video }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if loaded && !episodes.isEmpty {
                    followButton
                }
                actions
                if let m = message {
                    Text(m).font(.caption).foregroundStyle(.red)
                }
                if let plot = shown.plot, !plot.isEmpty {
                    section(L.t("synopsis")) {
                        Text(plot).font(.body).foregroundStyle(.white.opacity(0.85))
                    }
                }
                if !shown.categories.isEmpty {
                    section(L.t("categories")) { chips(shown.categories) }
                }
                if !shown.actors.isEmpty {
                    section(L.t("cast")) { chips(shown.actors) }
                }
            }
            .padding()
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(shown.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PosterView(url: shown.poster, title: shown.title).frame(width: 140)
            VStack(alignment: .leading, spacing: 8) {
                Text(shown.title).font(.title3.bold()).foregroundStyle(.white)
                if let y = shown.year {
                    Text(y).foregroundStyle(.secondary)
                }
                Label(String(format: "%.1f / 5", shown.stars / 2), systemImage: "star.fill")
                    .foregroundStyle(.yellow)
                HStack(spacing: 12) {
                    Label("\(shown.likes)", systemImage: "hand.thumbsup.fill")
                    Label("\(shown.dislikes)", systemImage: "hand.thumbsdown.fill")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let language = shown.language, !language.isEmpty {
                    Text(language).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var followButton: some View {
        let on = follows.isFollowing(shown.id)
        return Button {
            follows.toggle(id: shown.id, title: shown.title,
                           poster: shown.poster?.absoluteString, episodeCount: episodes.count)
        } label: {
            Label(on ? L.t("following") : L.t("follow"), systemImage: on ? "bell.fill" : "bell")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(on ? Theme.accent : Theme.card)
                .clipShape(Capsule())
        }
    }

    @ViewBuilder
    private var actions: some View {
        if loaded {
            if episodes.isEmpty {
                movieActions
            } else {
                seasonsList
            }
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var movieActions: some View {
        if let saved = resume.entry(for: shown.id), saved.isResumable {
            NavigationLink {
                PlayerView(id: shown.id, title: shown.title, poster: shown.poster, startAt: saved.position)
            } label: {
                playLabel("\(L.t("resume_from")) \(fmtTime(saved.position))")
            }
            NavigationLink {
                PlayerView(id: shown.id, title: shown.title, poster: shown.poster, startAt: 0)
            } label: {
                playLabel(L.t("start_over"), secondary: true)
            }
        } else {
            NavigationLink {
                PlayerView(id: shown.id, title: shown.title, poster: shown.poster, startAt: 0)
            } label: {
                playLabel(L.t("play"))
            }
        }
        downloadMenu
    }

    @ViewBuilder
    private var downloadMenu: some View {
        if !streams.isEmpty {
            let busy = downloads.pending.values.contains { $0.videoId == shown.id }
            Menu {
                ForEach(streams) { s in
                    Button(s.resolution.isEmpty ? "Default" : s.resolution) {
                        message = downloads.start(videoId: shown.id, title: shown.title,
                                                  poster: shown.poster?.absoluteString, stream: s)
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.down.circle.fill")
                    Text(busy ? L.t("downloading") : L.t("download")).bold()
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption)
                }
                .foregroundStyle(.white)
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var seasonsList: some View {
        let seasons = Set(episodes.map { $0.season }).sorted()
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(seasons, id: \.self) { s in
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(L.t("season")) \(s)")
                        .font(.headline).foregroundStyle(.white)
                    ForEach(sortedEpisodes(of: s)) { ep in
                        HStack(spacing: 10) {
                            NavigationLink {
                                PlayerView(id: ep.id, title: label(ep), poster: shown.poster,
                                           startAt: resumePosition(ep.id), queue: playQueue)
                            } label: {
                                playLabel("\(L.t("episode")) \(ep.number)")
                            }
                            Button {
                                Task { await downloadEpisode(ep) }
                            } label: {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L.t("download_episode"))
                        }
                    }
                }
            }
        }
    }

    private func sortedEpisodes(of season: Int) -> [Episode] {
        episodes.filter { $0.season == season }.sorted { $0.number < $1.number }
    }

    private var playQueue: [PlayItem] {
        Set(episodes.map { $0.season }).sorted()
            .flatMap { sortedEpisodes(of: $0) }
            .map { PlayItem(id: $0.id, title: label($0)) }
    }

    private func label(_ ep: Episode) -> String {
        "\(L.t("season")) \(ep.season) - \(L.t("episode")) \(ep.number)"
    }

    private func resumePosition(_ id: String) -> Double {
        guard let e = resume.entry(for: id), e.isResumable else { return 0 }
        return e.position
    }

    private func downloadEpisode(_ ep: Episode) async {
        let all = ((try? await CinemanaAPI.streams(ep.id)) ?? [])
            .filter { $0.url != nil }
            .sorted { $0.height > $1.height }
        guard let best = all.first else {
            message = L.t("no_streams")
            return
        }
        message = downloads.start(videoId: ep.id, title: label(ep),
                                  poster: shown.poster?.absoluteString, stream: best)
    }

    private func playLabel(_ text: String, secondary: Bool = false) -> some View {
        HStack {
            Image(systemName: secondary ? "arrow.counterclockwise" : "play.fill")
            Text(text).bold()
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(secondary ? Theme.card : Theme.accent)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).foregroundStyle(.white)
            content()
        }
    }

    private func chips(_ items: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Text(item)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.card)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private func load() async {
        if let full = try? await CinemanaAPI.info(video.id) {
            info = full
            TasteStore.record(full.categories)
        }
        episodes = (try? await CinemanaAPI.episodes(video.id)) ?? []
        if episodes.isEmpty {
            let all = (try? await CinemanaAPI.streams(video.id)) ?? []
            streams = all.filter { $0.url != nil }.sorted { $0.height > $1.height }
        }
        loaded = true
    }
}
