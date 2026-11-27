import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    var video: Video
    var startURL: String
    var startPosition: Double

    @EnvironmentObject var store: SubscriptionStore
    @Environment(\.dismiss) var dismiss

    @State private var player: AVPlayer?
    @State private var currentURL: String = ""
    @State private var isPlaying = false
    @State private var showControls = true
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var rate: Float = 1.0
    @State private var longPressSpeed = false
    @State private var brightness: CGFloat = UIScreen.main.brightness
    @State private var dragStartBrightness: CGFloat = 0
    @State private var dragStartVolume: Float = 0
    @State private var dragStartTime: Double = 0
    @State private var showSpeedMenu = false
    @State private var showQualityMenu = false
    @State private var timeObserver: Any? = nil
    @State private var hideTimer: Task<Void, Never>? = nil

    let speeds: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .allowsPictureInPicturePlayback(true)
                    .ignoresSafeArea()
                    .onTapGesture(count: 1) { toggleControls() }
                    .onTapGesture(count: 2) { location in
                        // 双击：左半屏 -10s，右半屏 +10s（用手势位置近似：以屏幕中心判断需配合 GeometryReader，
                        // 这里用双击默认 +10s，并在控制条提供 ±10s 按钮；左右区分见下方 overlay 的两个透明热区）
                    }
                    .gesture(
                        LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                            longPressSpeed = true; player.rate = 2.0
                        }
                    )
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in
                                // 竖直滑动：左半屏亮度，右半屏音量；水平滑动：快进/快退
                                if abs(value.translation.height) > abs(value.translation.width) {
                                    if dragStartBrightness == 0 { dragStartBrightness = UIScreen.main.brightness; dragStartVolume = AVAudioSession.sharedInstance().outputVolume }
                                    if value.startLocation.x < UIScreen.main.bounds.width / 2 {
                                        UIScreen.main.brightness = clamp(dragStartBrightness - value.translation.height / 300, 0.05, 1)
                                    } else {
                                        // 音量用 MPVolumeView 的系统音量较复杂，这里用 player.volume 近似
                                        player.volume = clamp(dragStartVolume - Float(value.translation.height / 300), 0, 1)
                                    }
                                }
                            }
                            .onEnded { value in
                                dragStartBrightness = 0
                                if abs(value.translation.width) > 60 && abs(value.translation.width) > abs(value.translation.height) {
                                    seek(by: value.translation.width > 0 ? 10 : -10)
                                }
                            }
                    )
                // 双击左右热区（透明，覆盖在 VideoPlayer 上方但不挡控制条）
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(count: 2) { seek(by: -10) }
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(count: 2) { seek(by: 10) }
                }.allowsHitTesting(showControls == false)
            } else {
                ProgressView("正在加载…").tint(.white)
            }

            if showControls {
                VStack {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "chevron.down").font(.title2).foregroundColor(.white).padding(8).background(Color.black.opacity(0.5)).clipShape(Circle()) }
                        Text(video.title).font(.headline).foregroundColor(.white).lineLimit(1)
                        Spacer()
                        Button { showQualityMenu = true } label: { Text(currentQualityLabel()).font(.caption).bold().padding(6).background(Color.white.opacity(0.2)).foregroundColor(.white).cornerRadius(6) }
                    }.padding()
                    Spacer()
                    // 中央播放/暂停 + ±10s
                    HStack(spacing: 40) {
                        Button { seek(by: -10) } label: { Image(systemName: "gobackward.10").font(.largeTitle).foregroundColor(.white) }
                        Button { togglePlay() } label: { Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 64)).foregroundColor(.white) }
                        Button { seek(by: 10) } label: { Image(systemName: "goforward.10").font(.largeTitle).foregroundColor(.white) }
                    }
                    Spacer()
                    VStack(spacing: 8) {
                        Slider(value: Binding(get: { currentTime }, set: { seek(to: $0) }), in: 0...(duration > 0 ? duration : 1))
                            .tint(.white)
                        HStack {
                            Text(formatTime(currentTime)).font(.caption).foregroundColor(.white)
                            Spacer()
                            Text(longPressSpeed ? "长按 2x 中" : "倍速 \(rate == 1 ? "1" : String(format: "%g", rate))x")
                                .font(.caption).foregroundColor(.white)
                            Button("倍速") { showSpeedMenu = true }.font(.caption).foregroundColor(.white)
                            Text(formatTime(duration)).font(.caption).foregroundColor(.white)
                        }
                        Text("点按显隐 · 双击左右 ±10s · 长按 2x · 上下滑左亮度/右音量 · 横滑快进退")
                            .font(.caption2).foregroundColor(.white.opacity(0.7))
                    }.padding()
                }
                .background(LinearGradient(colors: [.black.opacity(0.6), .clear, .clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
            }
            if longPressSpeed {
                Text("2x").font(.headline).foregroundColor(.white).padding(10).background(Color.black.opacity(0.6)).cornerRadius(8)
            }
        }
        .onAppear { setupPlayer(urlString: startURL, position: startPosition) }
        .onDisappear { saveProgress(); removeObserver() }
        .onChange(of: longPressSpeed) { _, v in if !v, let p = player { p.rate = isPlaying ? rate : 0 } }
        .gesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in }.onChanged { _ in })
        .onLongPressGesture(minimumDuration: 0.4, pressing: { pressing in
            if pressing { longPressSpeed = true; player?.rate = 2.0 } else { longPressSpeed = false }
        }, perform: {})
        .confirmationDialog("倍速", isPresented: $showSpeedMenu) {
            ForEach(speeds, id: \.self) { s in Button("\(s == 1 ? "1" : String(format: "%g", s))x") { rate = s; player?.rate = s; isPlaying = true } }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("清晰度", isPresented: $showQualityMenu) {
            ForEach(video.sources) { s in
                Button(s.label) { switchQuality(to: s) }
            }
            Button("取消", role: .cancel) {}
        }
    }

    func currentQualityLabel() -> String {
        video.sources.first { $0.url == currentURL }?.label ?? video.quality
    }
    func setupPlayer(urlString: String, position: Double) {
        guard let url = URL(string: urlString) else { return }
        currentURL = urlString
        removeObserver()
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        p.allowsExternalPlayback = true
        player = p
        currentTime = position
        // 记住进度：定位
        if position > 1 {
            Task { try? await p.seek(to: CMTime(seconds: position, preferredTimescale: 600)) }
        }
        p.play(); isPlaying = true; rate = 1
        timeObserver = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { t in
            currentTime = t.seconds
            if let d = p.currentItem?.duration.seconds, d.isFinite { duration = d }
            isPlaying = p.rate > 0
        }
        scheduleHide()
    }
    func switchQuality(to source: QualityOption) {
        let pos = currentTime
        setupPlayer(urlString: source.url, position: pos)
    }
    func togglePlay() {
        guard let p = player else { return }
        if p.rate > 0 { p.pause(); isPlaying = false } else { p.rate = rate; p.play(); isPlaying = true }
    }
    func toggleControls() { showControls.toggle(); if showControls { scheduleHide() } }
    func scheduleHide() {
        hideTimer?.cancel()
        hideTimer = Task { try? await Task.sleep(nanoseconds: 4_000_000_000); await MainActor.run { showControls = false } }
    }
    func seek(by delta: Double) { seek(to: max(0, currentTime + delta)) }
    func seek(to time: Double) {
        guard let p = player else { return }
        p.seek(to: CMTime(seconds: time, preferredTimescale: 600))
        currentTime = time
    }
    func saveProgress() {
        store.recordProgress(video: video, url: currentURL, position: currentTime, duration: duration)
    }
    func removeObserver() {
        if let o = timeObserver, let p = player { p.removeTimeObserver(o); timeObserver = nil }
    }
    func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(v, lo), hi) }
    func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float { min(max(v, lo), hi) }
    func formatTime(_ s: Double) -> String {
        guard s.isFinite else { return "0:00" }
        let m = Int(s) / 60, sec = Int(s) % 60
        return String(format: "%d:%02d", m, sec)
    }
}
