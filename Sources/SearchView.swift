import SwiftUI

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var results: [Video] = []
    @Published var isLoading = false
    @Published var failed = false

    private var task: Task<Void, Never>?

    func queryChanged() {
        task?.cancel()
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await self?.run(q)
        }
    }

    private func run(_ q: String) async {
        guard !q.isEmpty else {
            results = []
            return
        }
        isLoading = true
        failed = false
        defer { isLoading = false }
        do {
            async let movies = CinemanaAPI.search(q, series: false, page: 0)
            async let series = CinemanaAPI.search(q, series: true, page: 0)
            let m = try await movies
            let s = try await series
            if Task.isCancelled { return }
            results = m + s
        } catch {
            results = []
            failed = true
        }
    }
}

struct SearchView: View {
    @StateObject private var vm = SearchViewModel()
    @AppStorage("appLang") private var lang = "ar"

    private let columns = [GridItem(.adaptive(minimum: 125), spacing: 14)]

    var body: some View {
        NavigationStack {
            Group {
                if vm.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    emptyState(icon: "magnifyingglass", text: L.t("search_empty"))
                } else if vm.isLoading && vm.results.isEmpty {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.failed {
                    emptyState(icon: "exclamationmark.triangle", text: L.t("search_error"))
                } else if vm.results.isEmpty {
                    emptyState(icon: "film", text: L.t("no_results"))
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(vm.results) { video in
                                NavigationLink(value: video) {
                                    PosterCard(video: video)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(L.t("search"))
            .searchable(text: $vm.query, prompt: L.t("search_hint"))
            .onChange(of: vm.query) { _ in vm.queryChanged() }
            .navigationDestination(for: Video.self) { DetailView(video: $0) }
        }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 48)).foregroundStyle(.secondary)
            Text(text).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
