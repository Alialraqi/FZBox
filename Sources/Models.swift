import Foundation

struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

extension KeyedDecodingContainer where K == AnyKey {

    func str(_ key: String) -> String? {
        let k = AnyKey(stringValue: key)
        if let v = try? decodeIfPresent(String.self, forKey: k) { return v }
        if let v = try? decodeIfPresent(Int.self, forKey: k) { return String(v) }
        if let v = try? decodeIfPresent(Double.self, forKey: k) { return String(v) }
        return nil
    }
    func obj<T: Decodable>(_ key: String) -> T? {
        try? decodeIfPresent(T.self, forKey: AnyKey(stringValue: key))
    }
}

struct Category: Decodable, Hashable {
    let name: String
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        name = c.str("en_title") ?? ""
    }
}

struct Actor: Decodable, Hashable {
    let name: String
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        name = c.str("name") ?? ""
    }
}

struct Video: Identifiable, Decodable, Hashable {
    let id: String
    let enTitle: String
    let arTitle: String
    let poster: URL?
    let kind: Int
    let year: String?
    let stars: Double
    let likes: Int
    let dislikes: Int
    let enPlot: String?
    let arPlot: String?

    var title: String {
        (AppLang.saved == .ar && !arTitle.isEmpty) ? arTitle : enTitle
    }

    var plot: String? {
        if AppLang.saved == .ar, let ar = arPlot, !ar.isEmpty { return ar }
        return enPlot
    }
    let categories: [String]
    let language: String?
    let actors: [String]
    let thumb: URL?
    let customArTitle: String
    let isHidden: Bool

    var isSeries: Bool { kind == 2 }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = c.str("nb") ?? ""
        enTitle = c.str("en_title") ?? "No Title"
        arTitle = c.str("ar_title") ?? ""
        poster = c.str("imgObjUrl").flatMap { URL(string: $0) }
        kind = Int(c.str("kind") ?? "") ?? 1
        year = c.str("year")
        stars = Double(c.str("stars") ?? "") ?? 0
        likes = Int(c.str("Likes") ?? "") ?? 0
        dislikes = Int(c.str("DisLikes") ?? "") ?? 0
        enPlot = c.str("en_content")
        arPlot = c.str("ar_content")
        let cats: [Category]? = c.obj("categories")
        categories = cats?.map { $0.name }.filter { !$0.isEmpty } ?? []
        let lang: Category? = c.obj("videoLanguages")
        language = lang?.name
        let acts: [Actor]? = c.obj("actorsInfo")
        actors = acts?.map { $0.name }.filter { !$0.isEmpty } ?? []
        thumb = (c.str("imgMediumThumbObjUrl") ?? c.str("imgObjUrl")).flatMap { URL(string: $0) }
        customArTitle = c.str("custom_ar_title") ?? ""
        isHidden = c.str("isDeleted") == "1"
    }
}

struct Episode: Identifiable, Decodable, Hashable {
    let id: String
    let season: Int
    let number: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = c.str("nb") ?? ""
        season = Int(c.str("season") ?? "") ?? 1
        number = Int(c.str("episodeNummer") ?? "") ?? 1
    }
}

struct Stream: Identifiable, Decodable, Hashable {
    let id: String
    let url: URL?
    let resolution: String

    var height: Int { Int(resolution.filter { $0.isNumber }) ?? 0 }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let raw = c.str("videoUrl") ?? ""
        url = URL(string: raw)
        resolution = c.str("resolution") ?? ""
        id = resolution + raw
    }
}
