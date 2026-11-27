import SwiftUI
import UniformTypeIdentifiers

struct SourcesView: View {
    @EnvironmentObject var store: SubscriptionStore
    @State private var urlText = ""
    @State private var jsonText = ""
    @State private var showImporter = false
    @State private var showJSONSheet = false
    @State private var showAlert = false
    @State private var alertMsg = ""

    var body: some View {
        NavigationStack {
            List {
                Section("当前订阅源") {
                    Text(store.sourceDescription).font(.subheadline)
                    if let cfg = store.config {
                        Text("站点 \(store.visibleSites.count) 个 · 直播 \(store.liveChannels.count) 个频道 · 影片 \(store.visibleVideos.count) 部")
                            .font(.caption).foregroundColor(.secondary)
                        if let u = cfg.lives?.first?.url { Text("直播源：\(u)").font(.caption).foregroundColor(.secondary) }
                    }
                    if let d = store.lastUpdated { Text("更新于 \(d.formatted())").font(.caption).foregroundColor(.secondary) }
                    if let e = store.lastError { Text(e).font(.caption).foregroundColor(.orange) }
                    Button("刷新") { Task { await store.refresh() } }
                    Button("恢复内置大白 4K") { store.loadBuiltIn() }
                }
                Section("导入订阅源") {
                    TextField("粘贴 TVBox JSON 链接（https://…json）或 M3U 链接", text: $urlText)
                        .textInputAutocapitalization(.never).disableAutocorrection(true)
                    Button("从链接导入") {
                        guard !urlText.isEmpty else { return }
                        Task { await store.importFromURLString(urlText) }
                    }.disabled(urlText.isEmpty)
                    Button("粘贴 JSON 文本导入") { showJSONSheet = true }
                    Button("从文件导入（.json / .m3u / .txt）") { showImporter = true }
                }
                Section("已导入站点") {
                    if !store.visibleSites.isEmpty {
                        ForEach(store.visibleSites) { s in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.name).font(.subheadline)
                                Text("\(s.key) · type \(s.type) · \(s.api)").font(.caption).foregroundColor(.secondary)
                                if let ext = s.ext { Text("ext: \(ext)").font(.caption).foregroundColor(.secondary) }
                            }
                        }
                    } else { Text("暂无站点").font(.caption).foregroundColor(.secondary) }
                }
                Section("收藏") {
                    if store.visibleFavorites.isEmpty { Text("暂无收藏").font(.caption).foregroundColor(.secondary) }
                    ForEach(store.visibleFavorites) { v in Text(v.title).font(.subheadline) }
                }
                Section("使用提示") {
                    Text("成人源（dabai-adult）默认隐藏，需在「设置」里开启成人 18+ 专区后才会在此显示。\n\nTVBox JSON 里 sites 的 type 0/1 是 Apple CMS（api 如 https://域名/api.php/provide/vod/），type 3 是自定义 catalog（ext 指向 catalog JSON 文件名或链接）。本 App 不内置任何采集站，只解析你自己导入的源。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            .navigationTitle("订阅源")
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let u = urls.first { store.importFromFile(url: u) }
            }
            .sheet(isPresented: $showJSONSheet) {
                NavigationStack {
                    VStack {
                        TextEditor(text: $jsonText).font(.system(.body, design: .monospaced)).padding()
                        Button("导入这段 JSON") {
                            store.importFromJSONString(jsonText); showJSONSheet = false
                        }.buttonStyle(.borderedProminent).padding()
                    }.navigationTitle("粘贴 JSON")
                }
            }
        }
    }
}
