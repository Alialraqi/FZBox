import Foundation

enum CinemanaError: Error {
    case badURL
    case badStatus(Int)
}

struct TranslationFile: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let ext: String
    let url: URL?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let raw = c.str("file") ?? ""
        id = raw
        name = c.str("name") ?? "Subtitle"
        ext = (c.str("extention") ?? "").lowercased()
        url = URL(string: raw)
    }
}

private struct TranslationResponse: Decodable {
    let translations: [TranslationFile]
}

enum CinemanaAPI {
    static let referer = "https://cinemana.shabakaty.com"

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    static let hosts = [
        "https://cinemana.shabakaty.com/api/android",
        "https://cinemana.shabakaty.cc/api/android",
    ]

    private static func fetch<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var lastError: Error = CinemanaError.badURL
        for host in hosts {
            do {
                return try await fetchFrom(host + path, query: query)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private static func fetchFrom<T: Decodable>(_ full: String, query: [URLQueryItem]) async throws -> T {
        guard var comps = URLComponents(string: full) else { throw CinemanaError.badURL }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw CinemanaError.badURL }
        var req = URLRequest(url: url)
        req.setValue(referer, forHTTPHeaderField: "Referer")
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw CinemanaError.badStatus(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func latest(kind: Int, page: Int) async throws -> [Video] {
        let path = kind == 2 ? "/latestSeries" : "/latestMovies"
        return try await fetch("\(path)/level/0/itemsPerPage/24/page/\(page)")
    }

    static func popular(videoKind: Int?, page: Int) async throws -> [Video] {
        let kindPart = videoKind.map { "videoKind/\($0)/" } ?? ""
        return try await fetch("/video/V/2/itemsPerPage/30/level/0/\(kindPart)sortParam/desc/pageNumber/\(page)")
    }

    static func search(_ text: String, series: Bool, page: Int) async throws -> [Video] {
        let year = "1900,\(Calendar.current.component(.year, from: Date()))"
        var q = [
            URLQueryItem(name: "level", value: "0"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "year", value: year),
            URLQueryItem(name: "type", value: series ? "series" : "movies"),
        ]
        if !text.isEmpty { q.append(URLQueryItem(name: "videoTitle", value: text)) }
        return try await fetch("/AdvancedSearch", query: q)
    }

    static func info(_ id: String) async throws -> Video {
        try await fetch("/allVideoInfo/id/\(id)")
    }

    static func episodes(_ id: String) async throws -> [Episode] {
        try await fetch("/videoSeason/id/\(id)")
    }

    static func streams(_ id: String) async throws -> [Stream] {
        try await fetch("/transcoddedFiles/id/\(id)")
    }

    static func translations(_ id: String) async throws -> [TranslationFile] {
        let r: TranslationResponse = try await fetch("/translationFiles/id/\(id)")

        return r.translations.filter { $0.url != nil }
    }
}

struct VideoGroup: Decodable, Identifiable {
    let id: String
    let title: String
    let arTitle: String
    let hasPagination: Bool
    let items: [Video]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = c.str("groupsID") ?? UUID().uuidString
        title = c.str("title") ?? ""
        let all: [Video]? = c.obj("content")
        let list = all ?? []
        items = list.filter { !$0.isHidden }
        arTitle = list.first?.customArTitle ?? ""
        hasPagination = (c.str("hasPagination") ?? "0") != "0"
    }

    var displayTitle: String {
        (AppLang.saved == .ar && !arTitle.isEmpty) ? arTitle : title
    }
}

private struct GroupsResponse: Decodable {
    let groups: [VideoGroup]
}

extension CinemanaAPI {
    static func groups(lang: String) async throws -> [VideoGroup] {
        let r: GroupsResponse = try await fetch("/videoGroups/lang/\(lang)")
        return r.groups.filter { !$0.items.isEmpty }
    }

    static func groupPage(_ id: String, page: Int) async throws -> [Video] {
        try await fetch("/videoListPagination/groupID/\(id)/level/0/itemsPerPage/30/page/\(page)")
    }
}
