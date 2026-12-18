import SwiftUI
import AVKit
import UIKit

struct PlayItem: Identifiable, Hashable {
    let id: String
    let title: String
}

@MainActor
final class PlayerViewModel: ObservableObject {
    @Published var streams: [Stream] = []
    @Published var selected: Stream?
    @Published var player: AVPlayer?
    @Published var error: String?
    @Published var tracks: [TranslationFile] = []
    @Published var activeTrack: TranslationFile?
    @Published var subtitleText = ""
    @Published var finished = false

    private var cues: [SubtitleCue] = []
    private var observer: Any?
    private var lastSaved: Double = -10
    private var meta: (id: String, title: String, poster: String?)?
    private var pendingStart: Double = 0
    private var forceStartAtZero = false

    func prepare(id: String, title: String, poster: String?, startAt: Double) {
        meta = (id, title, poster)
        pendingStart = startAt
    }

    func resetTimeOnNextAttach() {
        forceStartAtZero = true
    }

    func loadRemote(id: String) async {
        do {
            let all = try await CinemanaAPI.streams(id)
                .filter { $0.url != nil }
                .sorted { $0.height > $1.height }
            streams = all
            if let pick = pickStream(all) {
                select(pick)
            } else {
                error = L.t("no_streams")
            }
        } catch {
            self.error = L.t("load_error")
        }
        tracks = (try? await CinemanaAPI.translations(id)) ?? []
        if UserDefaults.standard.bool(forKey: "subtitlesEnabled"), let pref = preferredTrack() {
            await selectTrack(pref)
        }
    }

    private func pickStream(_ all: [Stream]) -> Stream? {
        let pref = UserDefaults.standard.string(forKey: "preferredQuality") ?? "auto"
        guard pref != "auto", let target = Int(pref) else { return all.first }
        return all.min { abs($0.height - target) < abs($1.height - target) }
    }

    private func preferredTrack() -> TranslationFile? {
        let keys = AppLang.saved == .ar ? ["arab", "ar", "عرب"] : ["engl", "en"]
        return tracks.first { t in keys.contains { t.name.lowercased().contains($0) } }
    }

    func playLocal(_ url: URL) {
        attach(AVPlayerItem(url: url), keepTime: false)
    }

    func select(_ stream: Stream) {
        guard let url = stream.url else { return }
        selected = stream
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": ["Referer": CinemanaAPI.referer]
        ])
        attach(AVPlayerItem(asset: asset), keepTime: player != nil)
    }

    func selectTrack(_ track: TranslationFile?) async {
        activeTrack = track
        subtitleText = ""
        cues = []
        guard let track = track, let url = track.url else { return }
        cues = await SubtitleParser.load(url: url)
    }

    func stop() {
        if let p = player {
            let t = p.currentTime().seconds
            if t.isFinite && t > 0 { saveProgress(t) }
            if let o = observer { p.removeTimeObserver(o) }
            p.pause()
        }
        observer = nil
        player = nil
        ResumeStore.shared.playingID = nil
    }

    private func attach(_ item: AVPlayerItem, keepTime: Bool) {
        let current = player?.currentTime().seconds ?? 0
        let resumeAt: Double
        if forceStartAtZero {
            resumeAt = 0
        } else if keepTime {
            resumeAt = current
        } else {
            resumeAt = pendingStart
        }
        forceStartAtZero = false
        pendingStart = 0
        finished = false

        NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                               object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.finished = true }
        }

        if let p = player {
            p.replaceCurrentItem(with: item)
            seekIfNeeded(p, resumeAt)
            p.play()
        } else {
            let p = AVPlayer(playerItem: item)
            player = p
            installObserver(p)
            seekIfNeeded(p, resumeAt)
            p.play()
        }
        ResumeStore.shared.playingID = meta?.id
    }

    private func seekIfNeeded(_ p: AVPlayer, _ t: Double) {
        guard t.isFinite, t > 1 else { return }
        p.seek(to: CMTime(seconds: t, preferredTimescale: 600),
               toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func installObserver(_ p: AVPlayer) {
        observer = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in self?.tick(time.seconds) }
        }
    }

    private func tick(_ t: Double) {
        guard t.isFinite else { return }
        let text = cues.first { t >= $0.start && t <= $0.end }?.text ?? ""
        if text != subtitleText { subtitleText = text }
        if t - lastSaved >= 5 {
            lastSaved = t
            saveProgress(t)
        }
    }

    private func saveProgress(_ t: Double) {
        guard let m = meta else { return }
        let d = player?.currentItem?.duration.seconds ?? 0
        ResumeStore.shared.update(id: m.id, title: m.title, posterURL: m.poster,
                                  position: t, duration: d.isFinite ? d : 0)
    }
}

final class PlayerHostController: UIViewController {
    let avc = AVPlayerViewController()
    private let vm: PlayerViewModel

    init(vm: PlayerViewModel) {
        self.vm = vm
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        addChild(avc)
        view.addSubview(avc.view)
        avc.view.frame = view.bounds
        avc.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        avc.didMove(toParent: self)

        avc.allowsPictureInPicturePlayback = true
        avc.canStartPictureInPictureAutomaticallyFromInline = true
        avc.videoGravity = .resizeAspect
        avc.delegate = self
        avc.player = vm.player

        avc.loadViewIfNeeded()
        if let overlay = avc.contentOverlayView {
            let host = UIHostingController(rootView: PlayerOverlay(vm: vm))
            host.view.backgroundColor = .clear
            avc.addChild(host)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            overlay.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: overlay.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: overlay.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: overlay.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: overlay.bottomAnchor),
            ])
            host.didMove(toParent: avc)
        }
    }

    func updatePlayer() {
        if avc.player !== vm.player { avc.player = vm.player }
    }
}

extension PlayerHostController: AVPlayerViewControllerDelegate {
    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willBeginFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
        applyFill(fullscreen: true)
    }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              willEndFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
        applyFill(fullscreen: false)
    }

    private func applyFill(fullscreen: Bool) {
        let fill = UserDefaults.standard.bool(forKey: "fullscreenFill")
        avc.videoGravity = (fullscreen && fill) ? .resizeAspectFill : .resizeAspect
    }
}

struct NativePlayer: UIViewControllerRepresentable {
    @ObservedObject var vm: PlayerViewModel

    func makeUIViewController(context: Context) -> PlayerHostController {
        PlayerHostController(vm: vm)
    }

    func updateUIViewController(_ controller: PlayerHostController, context: Context) {
        controller.updatePlayer()
    }
}

struct PlayerOverlay: View {
    @ObservedObject var vm: PlayerViewModel
    @AppStorage("subtitleSize") private var subtitleSize = 1

    private var fontSize: CGFloat {
        [16, 22, 30][min(max(subtitleSize, 0), 2)]
    }

    var body: some View {
        VStack {
            HStack(spacing: 8) {
                Spacer()
                if !vm.tracks.isEmpty { subtitleMenu }
                if vm.streams.count > 1 { qualityMenu }
            }
            .padding(12)

            Spacer()

            if !vm.subtitleText.isEmpty {
                Text(vm.subtitleText)
                    .font(.system(size: fontSize, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 3)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 64)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var qualityMenu: some View {
        Menu {
            ForEach(vm.streams) { s in
                Button {
                    vm.select(s)
                } label: {
                    if vm.selected == s {
                        Label(s.resolution.isEmpty ? "Default" : s.resolution, systemImage: "checkmark")
                    } else {
                        Text(s.resolution.isEmpty ? "Default" : s.resolution)
                    }
                }
            }
        } label: {
            pill("slider.horizontal.3", vm.selected?.resolution ?? L.t("quality"))
        }
    }

    private var subtitleMenu: some View {
        Menu {
            Button(L.t("subtitles_off")) {
                Task { await vm.selectTrack(nil) }
            }
            ForEach(vm.tracks) { track in
                Button(track.name) {
                    Task { await vm.selectTrack(track) }
                }
            }
        } label: {
            pill("captions.bubble", vm.activeTrack?.name ?? L.t("subtitles"))
        }
    }

    private func pill(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text).font(.caption.bold()).lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.black.opacity(0.6), in: Capsule())
    }
}

struct NextUpCard: View {
    let next: PlayItem
    let onPlay: () -> Void
    let onCancel: () -> Void
    @State private var seconds = 10
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("next_up")).font(.caption).foregroundStyle(.secondary)
            Text(next.title).font(.headline).foregroundStyle(.white)
            HStack(spacing: 12) {
                Button(L.t("play_now"), action: onPlay)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                Button(L.t("cancel"), action: onCancel)
                    .buttonStyle(.bordered)
                Spacer()
                Text("\(seconds)").font(.title2.bold()).foregroundStyle(.white)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .onReceive(timer) { _ in
            if seconds > 1 {
                seconds -= 1
            } else {
                onPlay()
            }
        }
    }
}

struct PlayerView: View {
    let id: String
    let title: String
    var poster: URL? = nil
    var startAt: Double = 0
    var localFile: URL? = nil
    var queue: [PlayItem] = []

    @StateObject private var vm = PlayerViewModel()
    @State private var currentID: String?
    @State private var currentTitle: String?

    private var activeID: String { currentID ?? id }
    private var activeTitle: String { currentTitle ?? title }

    private var nextItem: PlayItem? {
        guard let i = queue.firstIndex(where: { $0.id == activeID }), i + 1 < queue.count else { return nil }
        return queue[i + 1]
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if vm.player != nil {
                    NativePlayer(vm: vm)
                } else if let e = vm.error {
                    Text(e).foregroundStyle(.secondary)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background(Color.black)

            if vm.finished, let next = nextItem {
                NextUpCard(next: next,
                           onPlay: { playNext(next) },
                           onCancel: { vm.finished = false })
                    .padding()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(activeTitle).font(.headline).foregroundStyle(.white)
                if let s = vm.selected, !s.resolution.isEmpty {
                    Text("\(L.t("quality")): \(s.resolution)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()

            Spacer(minLength: 0)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(activeTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await setup() }
        .onDisappear { vm.stop() }
    }

    private func playNext(_ next: PlayItem) {
        guard localFile == nil else { return }
        currentID = next.id
        currentTitle = next.title
        vm.finished = false
        vm.prepare(id: next.id, title: next.title, poster: poster?.absoluteString, startAt: 0)
        vm.resetTimeOnNextAttach()
        Task { await vm.loadRemote(id: next.id) }
    }

    private func setup() async {
        vm.prepare(id: id, title: title, poster: poster?.absoluteString, startAt: startAt)
        if let file = localFile {
            vm.playLocal(file)
        } else {
            await vm.loadRemote(id: id)
        }
    }
}
