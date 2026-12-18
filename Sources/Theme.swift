import SwiftUI

enum AccentChoice: String, CaseIterable, Identifiable {
    case purple, red, blue, green, orange
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .purple: return Color(red: 0.62, green: 0.25, blue: 1.0)
        case .red:    return Color(red: 0.92, green: 0.24, blue: 0.30)
        case .blue:   return Color(red: 0.20, green: 0.52, blue: 1.0)
        case .green:  return Color(red: 0.18, green: 0.75, blue: 0.45)
        case .orange: return Color(red: 1.0, green: 0.58, blue: 0.18)
        }
    }
}

enum BackgroundChoice: String, CaseIterable, Identifiable {
    case dark, amoled, midnight
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .dark:     return Color(red: 0.04, green: 0.04, blue: 0.06)
        case .amoled:   return Color.black
        case .midnight: return Color(red: 0.03, green: 0.05, blue: 0.14)
        }
    }
}

enum FontChoice: String, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    var id: String { rawValue }
    var design: Font.Design {
        switch self {
        case .standard: return .default
        case .rounded:  return .rounded
        case .serif:    return .serif
        case .mono:     return .monospaced
        }
    }
}

enum SizeChoice: String, CaseIterable, Identifiable {
    case normal, larger, largest
    var id: String { rawValue }
    var size: DynamicTypeSize {
        switch self {
        case .normal:  return .large
        case .larger:  return .xLarge
        case .largest: return .xxxLarge
        }
    }
}

enum Theme {
    static var accent: Color {
        AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accentTheme") ?? "purple")?.color
            ?? AccentChoice.purple.color
    }
    static var bg: Color {
        BackgroundChoice(rawValue: UserDefaults.standard.string(forKey: "bgTheme") ?? "dark")?.color
            ?? BackgroundChoice.dark.color
    }
    static let card = Color.white.opacity(0.08)
}

extension View {

    @ViewBuilder
    func appFontDesign(_ design: Font.Design) -> some View {
        if #available(iOS 16.1, *) {
            self.fontDesign(design)
        } else {
            self
        }
    }
}

func fmtTime(_ seconds: Double) -> String {
    let t = seconds.isFinite ? max(0, Int(seconds)) : 0
    let h = t / 3600, m = (t % 3600) / 60, s = t % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

struct PosterView: View {
    let url: URL?
    var title: String = ""

    var body: some View {
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay { RemoteImage(url: url, title: title) }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct PosterCard: View {
    let video: Video
    var width: CGFloat = 130

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PosterView(url: video.thumb ?? video.poster, title: video.title)
                .frame(width: width)
            Text(video.title)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .lineLimit(2)
                .frame(width: width, alignment: .leading)
            if let y = video.year {
                Text(y).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
