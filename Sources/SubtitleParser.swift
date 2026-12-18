import Foundation

struct SubtitleCue {
    let start: Double
    let end: Double
    let text: String
}

enum SubtitleParser {
    static func load(url: URL) async -> [SubtitleCue] {
        guard let result = try? await URLSession.shared.data(from: url) else { return [] }
        let data = result.0
        let cp1256 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: cp1256)
            ?? ""
        return parse(text)
    }

    static func parse(_ raw: String) -> [SubtitleCue] {
        let lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if !lines.contains(where: { $0.contains("-->") }) {
            return parseMicroDVD(lines)
        }
        var cues: [SubtitleCue] = []
        var i = 0
        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            if line.contains("-->") {
                let parts = line.components(separatedBy: "-->")
                if parts.count >= 2, let s = seconds(parts[0]), let e = seconds(parts[1]) {
                    var textLines: [String] = []
                    i += 1
                    while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                        textLines.append(strip(lines[i]))
                        i += 1
                    }
                    let text = textLines.joined(separator: "\n")
                    if !text.isEmpty { cues.append(SubtitleCue(start: s, end: e, text: text)) }
                    continue
                }
            }
            i += 1
        }
        return cues
    }

    private static func parseMicroDVD(_ lines: [String]) -> [SubtitleCue] {
        guard let re = try? NSRegularExpression(pattern: "^\\{(\\d+)\\}\\{(\\d+)\\}(.*)$") else { return [] }
        var cues: [SubtitleCue] = []
        for raw in lines {
            let l = raw.trimmingCharacters(in: .whitespaces)
            let range = NSRange(l.startIndex..., in: l)
            guard let m = re.firstMatch(in: l, range: range) else { continue }
            func group(_ i: Int) -> String {
                Range(m.range(at: i), in: l).map { String(l[$0]) } ?? ""
            }
            if let a = Double(group(1)), let b = Double(group(2)) {
                let text = group(3).replacingOccurrences(of: "|", with: "\n")
                if !text.isEmpty { cues.append(SubtitleCue(start: a / 25, end: b / 25, text: text)) }
            }
        }
        return cues
    }

    private static func seconds(_ raw: String) -> Double? {
        let token = raw.trimmingCharacters(in: .whitespaces).components(separatedBy: " ").first ?? ""
        let normalized = token.replacingOccurrences(of: ",", with: ".")
        var total = 0.0
        for part in normalized.components(separatedBy: ":") {
            guard let v = Double(part) else { return nil }
            total = total * 60 + v
        }
        return total
    }

    private static func strip(_ line: String) -> String {
        line.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }
}
