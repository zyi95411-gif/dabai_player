import SwiftUI

struct LiveView: View {
    @EnvironmentObject var store: SubscriptionStore
    @State private var query = ""
    @State private var selectedGroup: String = "全部"
    @State private var playing: LiveChannel? = nil

    var groups: [String] {
        var g = ["全部"]; g.append(contentsOf: Array(Set(store.liveChannels.map { $0.group })).sorted()); return g
    }
    var filtered: [LiveChannel] {
        store.liveChannels.filter { ch in
            (selectedGroup == "全部" || ch.group == selectedGroup) &&
            (query.isEmpty || ch.name.localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SearchBar(text: $query, placeholder: "搜频道")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(groups, id: \.self) { g in
                            CategoryChip(title: g, selected: selectedGroup == g) { selectedGroup = g }
                        }
                    }.padding(.horizontal).padding(.vertical, 8)
                }
                if store.liveChannels.isEmpty {
                    ContentUnavailableView("暂无直播频道", systemImage: "tv.slash",
                        description: Text("请到「订阅源」导入含 lives 的 TVBox JSON，或导入 M3U 列表。"))
                } else {
                    List(filtered) { ch in
                        Button { playing = ch } label: {
                            HStack {
                                Image(systemName: "tv").foregroundColor(.blue)
                                VStack(alignment: .leading) {
                                    Text(ch.name).font(.subheadline)
                                    Text(ch.group).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle").foregroundColor(.secondary)
                            }
                        }
                    }.listStyle(.plain)
                }
            }
            .navigationTitle("直播")
            .fullScreenCover(item: $playing) { ch in
                LivePlayerSheet(channel: ch)
            }
        }
    }
}

struct LivePlayerSheet: View {
    var channel: LiveChannel
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let video = Video(id: "live-\(channel.name)", title: channel.name, category: channel.group,
                          poster: channel.logo, desc: "直播 · \(channel.group)", year: nil,
                          quality: "直播", sources: [QualityOption(label: "直播", url: channel.url)])
        PlayerView(video: video, startURL: channel.url, startPosition: 0)
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundColor(.white)
                        .shadow(radius: 4)
                }.padding()
            }
    }
}

struct SearchBar: View {
    @Binding var text: String; var placeholder: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(placeholder, text: $text).textInputAutocapitalization(.never).disableAutocorrection(true)
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) } }
        }.padding(10).background(Color(.secondarySystemBackground)).cornerRadius(10).padding(.horizontal)
    }
}
