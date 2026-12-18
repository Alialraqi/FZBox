import SwiftUI

typealias SectionLoader = (Int) async throws -> [Video]

enum SectionCatalog {

    static let fallback: [(id: String, title: String, loader: SectionLoader)] = [
        ("latest_movies", "latest_movies", { try await CinemanaAPI.latest(kind: 1, page: $0) }),
        ("latest_series", "latest_series", { try await CinemanaAPI.latest(kind: 2, page: $0) }),
        ("most_watched", "most_watched", { try await CinemanaAPI.popular(videoKind: nil, page: $0) }),
    ]

    static var loaders: [String: SectionLoader] = [:]

    static var firstPage: [String: Int] = [:]

    static func loader(for id: String) -> SectionLoader {
        if let l = loaders[id] { return l }
        return fallback.first { $0.id == id }?.loader ?? { _ in [] }
    }
}

struct SectionRoute: Hashable {
    let id: String
    let title: String
}

struct HomeSection: Identifiable {
    let id: String
    let title: String
    var items: [Video] = []
    var page = -1
    var loading = false
    var exhausted = false
    var failed = false
    let loader: SectionLoader
}

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var sections: [HomeSection] = []
    @Published var isLoading = false
    @Published var loadFailed = false

    var hero: [Video] {
        Array((sections.first?.items ?? []).prefix(6))
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        loadFailed = false
        let lang = AppLang.saved == .ar ? "ar" : "en"

        if let groups = try? await CinemanaAPI.groups(lang: lang), !groups.isEmpty {
            var built: [HomeSection] = []
            for g in groups {
                let gid = g.id
                let loader: SectionLoader = { page in try await CinemanaAPI.groupPage(gid, page: page) }
                SectionCatalog.loaders[gid] = loader
                SectionCatalog.firstPage[gid] = 1
                built.append(HomeSection(id: gid, title: g.displayTitle, items: g.items,
                                         page: 1, exhausted: !g.hasPagination, loader: loader))
            }
            sections = personalize(built)
            return
        }

        sections = SectionCatalog.fallback.map {
            HomeSection(id: $0.id, title: L.t($0.title), loader: $0.loader)
        }
        for i in sections.indices {
            await loadPage(i)
        }
        loadFailed = sections.allSatisfy { $0.items.isEmpty }
    }

    private func personalize(_ list: [HomeSection]) -> [HomeSection] {
        let top = TasteStore.topCategories()
        guard !top.isEmpty else { return list }
        func score(_ s: HomeSection) -> Int {
            s.items.filter { !Set($0.categories).isDisjoint(with: top) }.count
        }
        return list.enumerated()
            .sorted { a, b in
                let sa = score(a.element), sb = score(b.element)
                return sa != sb ? sa > sb : a.offset < b.offset
            }
            .map { $0.element }
    }

    func retry(sectionID: String) async {
        guard let idx = sections.firstIndex(where: { $0.id == sectionID }) else { return }
        await loadPage(idx)
    }

    func loadMoreIfNeeded(sectionID: String, item: Video) async {
        guard let idx = sections.firstIndex(where: { $0.id == sectionID }) else { return }
        if sections[idx].items.last?.id == item.id {
            await loadPage(idx)
        }
    }

    func loadPage(_ index: Int) async {
        guard sections.indices.contains(index),
              !sections[index].loading,
              !sections[index].exhausted else { return }
        sections[index].loading = true
        sections[index].failed = false
        let next = sections[index].page + 1
        let loader = sections[index].loader
        let result: [Video]?
        do {
            result = try await loader(next)
        } catch {
            result = nil
        }
        guard sections.indices.contains(index) else { return }
        sections[index].loading = false
        guard let fetched = result else {
            sections[index].failed = true
            return
        }
        sections[index].page = next
        let existing = Set(sections[index].items.map { $0.id })
        let fresh = fetched.filter { !existing.contains($0.id) }
        sections[index].items += fresh
        if fresh.isEmpty { sections[index].exhausted = true }
    }
}

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()
    @ObservedObject private var resume = ResumeStore.shared
    @AppStorage("appLang") private var lang = "ar"

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if !vm.hero.isEmpty {
                        HeroBanner(items: vm.hero)
                    }
                    if !resume.resumable.isEmpty {
                        continueSection
                    }
                    if vm.loadFailed {
                        Button {
                            Task { await vm.load() }
                        } label: {
                            Label(L.t("home_failed") + " — " + L.t("retry"), systemImage: "arrow.clockwise")
                                .foregroundStyle(.white)
                                .padding()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(vm.sections) { section in
                        sectionView(section)
                    }
                    if vm.isLoading {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                }
                .padding(.bottom)
            }
            .ignoresSafeArea(edges: .top)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("FZBox")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Video.self) { DetailView(video: $0) }
            .navigationDestination(for: SectionRoute.self) { SectionGridView(route: $0) }
            .task { if vm.sections.isEmpty { await vm.load() } }
            .refreshable { await vm.load() }
        }
    }

    private var continueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L.t("continue_watching"))
                .font(.title3.bold()).foregroundStyle(.white).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(resume.resumable) { entry in
                        NavigationLink {
                            PlayerView(id: entry.id, title: entry.title,
                                       poster: entry.posterURL.flatMap { URL(string: $0) },
                                       startAt: entry.position)
                        } label: {
                            ResumeCard(entry: entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private func sectionView(_ section: HomeSection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(section.title)
                    .font(.title3.bold()).foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                NavigationLink(value: SectionRoute(id: section.id, title: section.title)) {
                    Text(L.t("see_all")).font(.caption.bold()).foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal)

            if section.items.isEmpty {
                if section.loading {
                    ProgressView().frame(maxWidth: .infinity).frame(height: 150)
                } else {
                    Button {
                        Task { await vm.retry(sectionID: section.id) }
                    } label: {
                        Label(L.t("retry"), systemImage: "arrow.clockwise")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(section.items) { item in
                            NavigationLink(value: item) {
                                PosterCard(video: item, width: 135)
                            }
                            .buttonStyle(.plain)
                            .task { await vm.loadMoreIfNeeded(sectionID: section.id, item: item) }
                        }
                        if section.loading {
                            ProgressView().frame(width: 60, height: 100)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

struct HeroBanner: View {
    let items: [Video]
    @State private var index = 0

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, video in
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: video.poster ?? video.thumb, title: video.title)
                    LinearGradient(colors: [.clear, Theme.bg], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(video.title)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        HStack(spacing: 10) {
                            if let y = video.year { Text(y) }
                            Label(String(format: "%.1f", video.stars / 2), systemImage: "star.fill")
                                .foregroundStyle(.yellow)
                        }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                        NavigationLink(value: video) {
                            Label(L.t("play"), systemImage: "play.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Theme.accent)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(20)
                }
                .clipped()
                .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .frame(height: 460)
    }
}

struct ResumeCard: View {
    let entry: ResumeEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottom) {
                PosterView(url: entry.posterURL.flatMap { URL(string: $0) }, title: entry.title)
                    .frame(width: 150)
                ProgressView(value: entry.progress)
                    .tint(Theme.accent)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
            }
            Text(entry.title)
                .font(.caption.bold()).foregroundStyle(.white)
                .lineLimit(2).frame(width: 150, alignment: .leading)
            Text("\(L.t("resume_from")) \(fmtTime(entry.position))")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

@MainActor
final class SectionGridModel: ObservableObject {
    @Published var items: [Video] = []
    @Published var loading = false
    private var page: Int
    private var done = false
    private let loader: SectionLoader

    init(loader: @escaping SectionLoader, firstPage: Int) {
        self.loader = loader
        self.page = firstPage - 1
    }

    func loadNext() async {
        guard !loading, !done else { return }
        loading = true
        defer { loading = false }
        let next = page + 1
        guard let got = try? await loader(next) else { return }
        page = next
        let existing = Set(items.map { $0.id })
        let fresh = got.filter { !existing.contains($0.id) }
        items += fresh
        if fresh.isEmpty { done = true }
    }
}

struct SectionGridView: View {
    let route: SectionRoute
    @StateObject private var vm: SectionGridModel

    init(route: SectionRoute) {
        self.route = route
        _vm = StateObject(wrappedValue: SectionGridModel(loader: SectionCatalog.loader(for: route.id),
                                                         firstPage: SectionCatalog.firstPage[route.id] ?? 0))
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 14)], spacing: 18) {
                ForEach(vm.items) { video in
                    NavigationLink(value: video) {
                        PosterCard(video: video, width: 120)
                    }
                    .buttonStyle(.plain)
                    .task {
                        if video.id == vm.items.last?.id { await vm.loadNext() }
                    }
                }
            }
            .padding()
            if vm.loading {
                ProgressView().padding()
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if vm.items.isEmpty { await vm.loadNext() } }
    }
}
