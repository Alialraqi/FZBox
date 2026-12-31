import SwiftUI
import AVFoundation

@main
struct FZBoxApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 256 << 20)
        UserDefaults.standard.register(defaults: [
            "resumeEnabled": true,
            "subtitlesEnabled": true,
            "subtitleSize": 1,
            "fullscreenFill": true,
            "preferredQuality": "auto",
            "accentTheme": "purple",
            "bgTheme": "dark",
            "fontDesign": "standard",
            "fontSize": "normal",
        ])
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        BackgroundJobs.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @AppStorage("appLang") private var lang = "ar"
    @AppStorage("accentTheme") private var accentRaw = "purple"
    @AppStorage("bgTheme") private var bgRaw = "dark"
    @AppStorage("fontDesign") private var fontRaw = "standard"
    @AppStorage("fontSize") private var sizeRaw = "normal"
    @AppStorage("welcomeMessageShown") private var welcomeMessageShown = false
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var resume = ResumeStore.shared
    @ObservedObject private var net = NetworkMonitor.shared
    @State private var offer: ResumeEntry?
    @State private var resumeNow: ResumeEntry?
    @State private var wentToBackground = false
    @State private var showWelcomeMessage = false

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label(L.t("home"), systemImage: "house.fill") }
            SearchView()
                .tabItem { Label(L.t("search"), systemImage: "magnifyingglass") }
            DownloadsView()
                .tabItem { Label(L.t("downloads"), systemImage: "arrow.down.circle.fill") }
            SettingsView()
                .tabItem { Label(L.t("settings"), systemImage: "gearshape.fill") }
        }
        .safeAreaInset(edge: .top) {
            if !net.online {
                Label(L.t("offline"), systemImage: "wifi.slash")
                    .font(.caption.bold())
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(6)
                    .background(Color.orange)
            }
        }
        .environment(\.layoutDirection, (AppLang(rawValue: lang) ?? .ar).direction)
        .environment(\.locale, Locale(identifier: lang))
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .appFontDesign((FontChoice(rawValue: fontRaw) ?? .standard).design)
        .dynamicTypeSize((SizeChoice(rawValue: sizeRaw) ?? .normal).size)
        .id("\(lang)-\(accentRaw)-\(bgRaw)-\(fontRaw)-\(sizeRaw)")
        .onAppear {
            Notify.requestPermission()
            BackgroundJobs.schedule()
            if !welcomeMessageShown {
                showWelcomeMessage = true
            } else {
                offerResume()
            }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .background:
                wentToBackground = true
                BackgroundJobs.schedule()
            case .active:
                if wentToBackground {
                    wentToBackground = false
                    offerResume()
                }
                Task { await FollowStore.shared.checkForNewEpisodes() }
            default:
                break
            }
        }
        .alert(
            showWelcomeMessage ? "مرحبا بك في FZBox" : L.t("resume_title"),
            isPresented: Binding(
                get: { showWelcomeMessage || offer != nil },
                set: { isPresented in
                    if !isPresented {
                        if showWelcomeMessage {
                            dismissWelcomeMessage()
                        } else {
                            offer = nil
                        }
                    }
                }
            )
        ) {
            if showWelcomeMessage {
                Button("متابعة") { dismissWelcomeMessage() }
            } else if let entry = offer {
                Button(L.t("resume_yes")) { resumeNow = entry }
                Button(L.t("resume_no"), role: .cancel) {}
            }
        } message: {
            if showWelcomeMessage {
                Text("تم تطوير البرنامج لخدمة العراقيين بواسطة جعفر حسين عكاب. شكراً لتحميلك التطبيق الخاص بنا.")
            } else if let entry = offer {
                Text("\(entry.title)\n\(L.t("resume_from")) \(fmtTime(entry.position))")
            }
        }
        .fullScreenCover(item: $resumeNow) { entry in
            ResumeCover(entry: entry)
        }
    }

    private func dismissWelcomeMessage() {
        guard showWelcomeMessage else { return }
        showWelcomeMessage = false
        welcomeMessageShown = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            offerResume()
        }
    }

    private func offerResume() {
        guard !showWelcomeMessage, offer == nil, resumeNow == nil,
              let last = resume.mostRecent else { return }
        offer = last
    }
}

struct ResumeCover: View {
    let entry: ResumeEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlayerView(id: entry.id, title: entry.title,
                       poster: entry.posterURL.flatMap { URL(string: $0) },
                       startAt: entry.position)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(L.t("close")) { dismiss() }
                    }
                }
        }
    }
}
