import SwiftUI

struct SettingsView: View {
    @AppStorage("appLang") private var lang = "ar"
    @AppStorage("accentTheme") private var accentRaw = "purple"
    @AppStorage("bgTheme") private var bgRaw = "dark"
    @AppStorage("fontDesign") private var fontRaw = "standard"
    @AppStorage("fontSize") private var sizeRaw = "normal"
    @AppStorage("resumeEnabled") private var resumeEnabled = true
    @AppStorage("preferredQuality") private var quality = "auto"
    @AppStorage("subtitlesEnabled") private var subsEnabled = true
    @AppStorage("subtitleSize") private var subSize = 1
    @AppStorage("fullscreenFill") private var fillFullscreen = true
    @ObservedObject private var resume = ResumeStore.shared
    @ObservedObject private var follows = FollowStore.shared
    @State private var confirmClear = false

    private var qualityOptions: [(value: String, label: String)] {
        [("auto", L.t("auto_quality")), ("1080", "1080p"), ("720", "720p"),
         ("480", "480p"), ("360", "360p")]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L.t("appearance")) {
                    HStack {
                        Text(L.t("accent_color"))
                        Spacer()
                        ForEach(AccentChoice.allCases) { c in
                            Button {
                                accentRaw = c.rawValue
                            } label: {
                                Circle()
                                    .fill(c.color)
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        if accentRaw == c.rawValue {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Picker(L.t("bg_color"), selection: $bgRaw) {
                        Text(L.t("bg_dark")).tag("dark")
                        Text(L.t("bg_amoled")).tag("amoled")
                        Text(L.t("bg_midnight")).tag("midnight")
                    }
                    Picker(L.t("font_design"), selection: $fontRaw) {
                        Text(L.t("font_standard")).tag("standard")
                        Text(L.t("font_rounded")).tag("rounded")
                        Text(L.t("font_serif")).tag("serif")
                        Text(L.t("font_mono")).tag("mono")
                    }
                    Picker(L.t("font_size"), selection: $sizeRaw) {
                        Text(L.t("size_normal")).tag("normal")
                        Text(L.t("size_larger")).tag("larger")
                        Text(L.t("size_largest")).tag("largest")
                    }
                }

                Section(L.t("playback")) {
                    Toggle(L.t("resume_toggle"), isOn: $resumeEnabled)
                    Picker(L.t("quality_pref"), selection: $quality) {
                        ForEach(qualityOptions, id: \.value) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                    Toggle(L.t("subs_auto"), isOn: $subsEnabled)
                    Picker(L.t("subs_size"), selection: $subSize) {
                        Text(L.t("size_small")).tag(0)
                        Text(L.t("size_medium")).tag(1)
                        Text(L.t("size_large")).tag(2)
                    }
                    Toggle(L.t("fill_fullscreen"), isOn: $fillFullscreen)
                }

                Section(L.t("followed_list")) {
                    if follows.items.isEmpty {
                        Text(L.t("no_follows")).foregroundStyle(.secondary)
                    } else {
                        ForEach(follows.items) { s in
                            HStack {
                                Text(s.title).lineLimit(1)
                                Spacer()
                                Button(L.t("unfollow"), role: .destructive) {
                                    follows.toggle(id: s.id, title: s.title, poster: s.poster,
                                                   episodeCount: s.knownEpisodes)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }

                Section(L.t("language")) {
                    Picker(L.t("language"), selection: $lang) {
                        ForEach(AppLang.allCases) { option in
                            Text(option.name).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section(L.t("about")) {
                    HStack {
                        Text("FZBox").bold()
                        Spacer()
                        Text("\(L.t("version")) 1.0").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(L.t("developer"))
                        Spacer()
                        Text("Jafar Hussien Akab").foregroundStyle(.secondary)
                    }
                    Link(destination: URL(string: "https://www.tiktok.com/@frezcode")!) {
                        HStack {
                            Image(systemName: "play.rectangle.fill").foregroundStyle(.pink)
                            Text(L.t("follow_tiktok"))
                            Spacer()
                            Text("Frezon").foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Button(L.t("clear_history"), role: .destructive) {
                        confirmClear = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(L.t("settings"))
            .alert(L.t("confirm_clear"), isPresented: $confirmClear) {
                Button(L.t("delete"), role: .destructive) { resume.clear() }
                Button(L.t("cancel"), role: .cancel) {}
            }
        }
    }
}
