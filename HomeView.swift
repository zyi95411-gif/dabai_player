import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: SubscriptionStore
    @State private var selectedCategory: String? = nil
    @State private var selectedVideo: Video? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if store.isLoading { ProgressView("正在加载订阅源…").padding() }
                    if let err = store.lastError {
                        Text(err).font(.footnote).foregroundColor(.orange).padding(.horizontal)
                    }
                    // 继续观看
                    if !store.continueWatching.isEmpty {
                        sectionTitle("继续观看")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(store.continueWatching) { rec in
                                    ContinueCard(record: rec) {
                                        if let v = store.videos.first(where: { $0.id == rec.videoId }) { selectedVideo = v }
                                    }
                                }
                            }.padding(.horizontal)
                        }
                    }
                    // 4K 推荐
                    if !store.featured4K.isEmpty {
                        sectionTitle("4K 推荐 · 真 4K 只标 NASA 与 Sintel 2048")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(store.featured4K) { v in VideoCard(video: v) { selectedVideo = v } }
                            }.padding(.horizontal)
                        }
                    }
                    // 分类
                    if !store.visibleCategories.isEmpty {
                        sectionTitle("分类")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                CategoryChip(title: "全部", selected: selectedCategory == nil) { selectedCategory = nil }
                                ForEach(store.visibleCategories) { c in
                                    CategoryChip(title: c.title, selected: selectedCategory == c.id) { selectedCategory = c.id }
                                }
                            }.padding(.horizontal)
                        }
                    }
                    // 全部视频
                    sectionTitle(selectedCategory == nil ? "全部影片" : (store.visibleCategories.first { $0.id == selectedCategory }?.title ?? ""))
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        ForEach(filteredVideos) { v in VideoCard(video: v) { selectedVideo = v } }
                    }.padding(.horizontal)
                    if filteredVideos.isEmpty && !store.isLoading {
                        Text("暂无内容：请到「订阅源」导入，或点右上角刷新。").font(.footnote).foregroundColor(.secondary).padding()
                    }
                }.padding(.vertical)
            }
            .navigationTitle("大白影匣")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .navigationDestination(item: $selectedVideo) { v in DetailView(video: v) }
            .refreshable { await store.refresh() }
        }
    }

    var filteredVideos: [Video] {
        guard let c = selectedCategory else { return store.visibleVideos }
        return store.videos(in: c)
    }
    func sectionTitle(_ t: String) -> some View {
        Text(t).font(.headline).padding(.horizontal)
    }
}

struct CategoryChip: View {
    var title: String; var selected: Bool; var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline).padding(.horizontal, 14).padding(.vertical, 8)
                .background(selected ? Color.blue : Color(.secondarySystemBackground))
                .foregroundColor(selected ? .white : .primary)
                .clipShape(Capsule())
        }
    }
}

struct VideoCard: View {
    var video: Video; var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    AsyncImage(url: video.posterURL) { img in img.resizable().scaledToFill() } placeholder: {
                        ZStack { Color(.secondarySystemBackground); Image(systemName: "film").font(.largeTitle).foregroundColor(.secondary) }
                    }
                    .frame(height: 150).clipped().cornerRadius(12)
                    Text(video.quality).font(.caption2).bold().padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Color.black.opacity(0.7)).foregroundColor(.white).cornerRadius(6).padding(6)
                }
                Text(video.title).font(.subheadline).lineLimit(2)
                if let y = video.year { Text(y).font(.caption).foregroundColor(.secondary) }
            }
        }.buttonStyle(.plain)
    }
}

struct ContinueCard: View {
    var record: PlayRecord; var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                AsyncImage(url: record.poster.flatMap { URL(string: $0) }) { img in img.resizable().scaledToFill() } placeholder: {
                    ZStack { Color(.secondarySystemBackground); Image(systemName: "play.circle").font(.largeTitle).foregroundColor(.secondary) }
                }
                .frame(width: 160, height: 90).clipped().cornerRadius(10)
                ProgressView(value: record.progress).frame(width: 160)
                Text(record.title).font(.caption).lineLimit(1).frame(width: 160, alignment: .leading)
                Text("已看 \(Int(record.progress * 100))%").font(.caption2).foregroundColor(.secondary)
            }
        }.buttonStyle(.plain)
    }
}
