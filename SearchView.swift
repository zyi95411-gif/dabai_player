import SwiftUI

struct SearchView: View {
    @EnvironmentObject var store: SubscriptionStore
    @State private var query = ""
    @State private var selectedVideo: Video? = nil
    @State private var searchTask: Task<Void, Never>? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SearchBar(text: $query, placeholder: "跨源搜索影片 / 频道")
                    .onChange(of: query) { _, newValue in
                        searchTask?.cancel()
                        searchTask = Task {
                            try? await Task.sleep(nanoseconds: 500_000_000)
                            guard !Task.isCancelled else { return }
                            await store.search(query: newValue)
                        }
                    }
                if store.isSearching { ProgressView("正在跨源搜索…").padding() }
                if query.isEmpty {
                    ContentUnavailableView("跨源搜索", systemImage: "magnifyingglass",
                        description: Text("输入关键词，一次搜遍所有已导入的片源（含 CMS 源的远程搜索）。"))
                } else if store.searchResults.isEmpty && !store.isSearching {
                    ContentUnavailableView("没有找到", systemImage: "magnifyingglass",
                        description: Text("换个关键词，或检查订阅源是否已导入。"))
                } else {
                    List(store.searchResults) { v in
                        Button { selectedVideo = v } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: v.posterURL) { img in img.resizable().scaledToFill() } placeholder: {
                                    Color(.secondarySystemBackground)
                                }.frame(width: 64, height: 88).clipped().cornerRadius(8)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(v.title).font(.subheadline).lineLimit(2)
                                    Text(v.quality).font(.caption).foregroundColor(.secondary)
                                    if let d = v.desc { Text(d).font(.caption2).foregroundColor(.secondary).lineLimit(2) }
                                }
                            }
                        }
                    }.listStyle(.plain)
                }
            }
            .navigationTitle("搜索")
            .navigationDestination(item: $selectedVideo) { v in DetailView(video: v) }
        }
    }
}
