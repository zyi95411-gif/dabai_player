import SwiftUI

struct DetailView: View {
    var video: Video
    @EnvironmentObject var store: SubscriptionStore
    @EnvironmentObject var downloads: DownloadManager
    @State private var selectedSource: QualityOption?
    @State private var showPlayer = false
    @State private var detailVideo: Video? = nil
    @State private var isLoadingDetail = false

    var current: Video { detailVideo ?? video }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AsyncImage(url: video.posterURL) { img in img.resizable().scaledToFill() } placeholder: {
                    ZStack { Color(.secondarySystemBackground); Image(systemName: "film").font(.largeTitle).foregroundColor(.secondary) }
                }.frame(height: 260).clipped()
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(video.title).font(.title2).bold()
                        Spacer()
                        Text(video.quality).font(.caption).bold().padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Color.blue).foregroundColor(.white).cornerRadius(6)
                    }
                    if let y = video.year { Text(y).font(.subheadline).foregroundColor(.secondary) }
                    if let d = video.desc { Text(d).font(.body) }
                    if let rec = store.progress(for: video) {
                        Text("上次看到 \(Int(rec.progress * 100))% · \(formatTime(rec.position)) / \(formatTime(rec.duration))")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    if video.isAdultContent {
                        HStack(spacing: 8) {
                            Text("18+").font(.caption).bold().padding(.horizontal, 8).padding(.vertical, 4).background(Color.red).foregroundColor(.white).cornerRadius(6)
                            Text("成人 18+ 内容 · 未成年人禁用 · 播放记录不进“继续播放”").font(.caption).foregroundColor(.secondary)
                        }
                        .padding(10).background(Color.red.opacity(0.12)).cornerRadius(10)
                    }
                    if video.isAdultContent && !video.hasPlayableSource {
                        Text("占位示例：本条目暂无真实视频链接。请在合法合规、年满 18 岁的前提下，自行替换成人 CMS 源后再播放。").font(.footnote).foregroundColor(.orange)
                    }
                    // 画质选择
                    Text("清晰度").font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(current.playableSources) { s in
                                CategoryChip(title: s.label + (s.isHLS ? " · HLS" : ""), selected: selectedSource?.id == s.id) {
                                    selectedSource = s
                                }
                            }
                        }
                    }
                    // 选集（CMS 多集）
                    if let eps = current.episodes, !eps.isEmpty {
                        Text("选集（\(eps.count) 集）").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                            ForEach(eps) { ep in
                                Button { selectedSource = QualityOption(label: ep.title, url: ep.url) } label: {
                                    Text(ep.title).font(.caption).lineLimit(1).padding(8)
                                        .frame(maxWidth: .infinity)
                                        .background(selectedSource?.url == ep.url ? Color.blue : Color(.secondarySystemBackground))
                                        .foregroundColor(selectedSource?.url == ep.url ? .white : .primary)
                                        .cornerRadius(8)
                                }
                            }
                        }
                    }
                    // 操作按钮
                    HStack(spacing: 12) {
                        Button {
                            if selectedSource == nil { selectedSource = current.bestSource }
                            showPlayer = true
                        } label: {
                            Label(store.progress(for: video) != nil ? "继续播放" : "播放", systemImage: "play.fill")
                                .frame(maxWidth: .infinity).padding().background(Color.blue).foregroundColor(.white).cornerRadius(12)
                        }.disabled(!current.hasPlayableSource)
                        Button { store.toggleFavorite(video) } label: {
                            Label(store.isFavorite(video) ? "已收藏" : "收藏", systemImage: store.isFavorite(video) ? "heart.fill" : "heart")
                                .padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        }
                        if let src = selectedSource ?? current.bestSource, !src.isHLS {
                            Button {
                                downloads.download(video: video, source: src)
                            } label: {
                                Label(downloads.isDownloaded(video) ? "已下载" : downloads.isDownloading(video) ? "下载中…" : "下载",
                                      systemImage: "arrow.down.circle")
                                .padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                            }.disabled(downloads.isDownloaded(video) || downloads.isDownloading(video))
                        }
                    }
                    if let src = selectedSource ?? current.bestSource, src.isHLS {
                        Text("提示：HLS 直播流不支持整包下载，请选 MP4 清晰度再下载。").font(.footnote).foregroundColor(.secondary)
                    }
                    if isLoadingDetail { ProgressView("正在拉取详情…") }
                }.padding(.horizontal)
            }
        }
        .navigationTitle(video.title).navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedSource = video.bestSource
            // CMS 源且无选集时，拉取详情 (?ac=videolist&ids=)
            if video.sources.isEmpty || video.episodes == nil {
                if let site = store.config?.sites.first(where: { video.id.hasPrefix("cms-\($0.key)-") }) {
                    isLoadingDetail = true
                    Task {
                        if let full = await store.fetchCMSDetail(site: site, video: video) { detailVideo = full; selectedSource = full.bestSource }
                        isLoadingDetail = false
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let src = selectedSource ?? current.bestSource {
                PlayerView(video: current, startURL: src.url,
                           startPosition: store.progress(for: video)?.position ?? 0)
            }
        }
    }
    func formatTime(_ s: Double) -> String {
        let m = Int(s) / 60, sec = Int(s) % 60
        return String(format: "%d:%02d", m, sec)
    }
}
