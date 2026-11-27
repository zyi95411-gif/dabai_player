import Foundation
import SwiftUI

@MainActor
final class SubscriptionStore: ObservableObject {
    @Published var config: TVBoxConfig?
    @Published var videos: [Video] = []
    @Published var categories: [Category] = []
    @Published var liveChannels: [LiveChannel] = []
    @Published var isLoading = false
    @Published var lastError: String?
    @Published var lastUpdated: Date?
    @Published var sourceDescription = "内置 · 大白 4K"

    @Published var favorites: [Video] = []
    @Published var history: [PlayRecord] = []
    @Published var searchResults: [Video] = []
    @Published var isSearching = false

    // MARK: - 成人 18+ 开关（默认关闭）
    /// 默认 false。开启须经 Settings 里的“年满 18 岁确认 + Face ID / Touch ID 验证”。
    /// 开关本身只存本机，不上传。关闭时成人内容在所有入口均不可见。
    @Published var adultEnabled = false
    private let adultKey = "dabai.adult.enabled"

    /// 对外统一入口：首页 / 搜索 / 收藏 / 分类都只用可见集合，不直接用 videos / categories
    var visibleVideos: [Video] { adultEnabled ? videos : videos.filter { !$0.isAdultContent } }
    var visibleCategories: [Category] { adultEnabled ? categories : categories.filter { $0.isAdult != true } }
    var visibleSites: [SourceSite] { adultEnabled ? (config?.sites ?? []) : (config?.sites ?? []).filter { $0.isAdult != true } }
    var visibleFavorites: [Video] { adultEnabled ? favorites : favorites.filter { !$0.isAdultContent } }
    var visibleHistory: [PlayRecord] { adultEnabled ? history : history.filter { $0.isAdult != true } }
    func setAdultEnabled(_ enabled: Bool) {
        adultEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: adultKey)
        if !enabled { searchResults = searchResults.filter { !$0.isAdultContent } }
    }

    private let favKey = "dabai.favorites"
    private let histKey = "dabai.history"
    private let configKey = "dabai.tvbox.json"

    init() { loadLocal() }

    // MARK: - 本地持久化
    private func loadLocal() {
        adultEnabled = UserDefaults.standard.bool(forKey: adultKey)
        if let d = UserDefaults.standard.data(forKey: favKey),
           let v = try? JSONDecoder().decode([Video].self, from: d) { favorites = v }
        if let d = UserDefaults.standard.data(forKey: histKey),
           let v = try? JSONDecoder().decode([PlayRecord].self, from: d) { history = v.sorted { $0.updatedAt > $1.updatedAt } }
    }
    private func saveLocal() {
        if let d = try? JSONEncoder().encode(favorites) { UserDefaults.standard.set(d, forKey: favKey) }
        if let d = try? JSONEncoder().encode(history) { UserDefaults.standard.set(d, forKey: histKey) }
    }

    // MARK: - 内置源
    func loadBuiltInIfNeeded() {
        if config != nil { return }
        loadBuiltIn()
    }
    func loadBuiltIn() {
        guard let url = Bundle.main.url(forResource: "dabai-4k-tvbox", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            lastError = "内置订阅源缺失：请检查 DabaiPlayer/Resources/dabai-4k-tvbox.json 是否已加入 Target"
            return
        }
        applyTVBoxData(data, description: "内置 · 大白 4K")
    }

    // MARK: - 导入订阅源
    func importFromURLString(_ string: String) async {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            lastError = "链接无效"; return
        }
        isLoading = true; lastError = nil; defer { isLoading = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            // 远程文件可能是 TVBox JSON，也可能是 M3U
            if url.pathExtension.lowercased() == "m3u" || url.pathExtension.lowercased() == "txt" {
                let text = String(data: data, encoding: .utf8) ?? ""
                liveChannels = M3UParser.parse(text: text)
                sourceDescription = "直播列表 · \(url.lastPathComponent)"
                lastUpdated = Date()
            } else {
                applyTVBoxData(data, description: "远程 · \(url.host ?? url.absoluteString)")
                UserDefaults.standard.set(data, forKey: configKey)
            }
        } catch { lastError = "下载订阅源失败：\(error.localizedDescription)" }
    }

    func importFromJSONString(_ json: String) {
        guard let data = json.data(using: .utf8) else { lastError = "JSON 文本无效"; return }
        applyTVBoxData(data, description: "粘贴导入")
        UserDefaults.standard.set(data, forKey: configKey)
    }

    func importFromFile(url: URL) {
        guard url.startAccessingSecurityScopedResource() else { lastError = "无法访问该文件"; return }
        defer { url.stopAccessingSecurityScopedResource() }
        do {
            let data = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == "m3u" || url.pathExtension.lowercased() == "txt" {
                liveChannels = M3UParser.parse(text: String(data: data, encoding: .utf8) ?? "")
                sourceDescription = "直播列表 · \(url.lastPathComponent)"
            } else {
                applyTVBoxData(data, description: "文件 · \(url.lastPathComponent)")
                UserDefaults.standard.set(data, forKey: configKey)
            }
            lastUpdated = Date()
        } catch { lastError = "读取文件失败：\(error.localizedDescription)" }
    }

    /// 解析 TVBox JSON，失败时保留上次可用内容
    func applyTVBoxData(_ data: Data, description: String) {
        do {
            let cfg = try CatalogParser.parseTVBox(data: data)
            config = cfg
            sourceDescription = description
            lastError = nil
            lastUpdated = Date()
            Task { await loadAllSources(cfg: cfg) }
        } catch {
            // 容错：保留旧 config / videos，不清空
            lastError = "订阅源解析失败，已保留上次可用内容：\(error.localizedDescription)"
        }
    }

    // MARK: - 加载各源内容
    func loadAllSources(cfg: TVBoxConfig) async {
        isLoading = true; defer { isLoading = false }
        var allVideos: [Video] = []
        var allCats: [Category] = []
        var allLive: [LiveChannel] = liveChannels

        // 直播：lives 里的 url 可能是本地文件名（dabai-live.m3u）或远程 m3u
        for live in cfg.lives ?? [] {
            if let text = await fetchLiveText(urlString: live.url) {
                allLive.append(contentsOf: M3UParser.parse(text: text))
            }
        }
        // 去重直播
        var seenLive = Set<String>()
        allLive = allLive.filter { seenLive.insert($0.url).inserted }

        for site in cfg.sites {
            // 成人源关闭时不加载、不请求（占位 api 为 example.com，本来也不会返回内容）
            if site.isAdult == true && !adultEnabled { continue }
            switch site.type {
            case 3:
                // 自定义 catalog：ext 是文件名或 URL
                if let cat = await fetchCatalog(site: site) {
                    allCats.append(contentsOf: cat.categories)
                    allVideos.append(contentsOf: cat.videos)
                }
            case 0, 1:
                // Apple CMS：?ac=videolist
                if let list = await fetchCMSList(site: site) {
                    allVideos.append(contentsOf: list)
                }
            default:
                continue
            }
        }
        // 分类去重
        var seenCat = Set<String>()
        categories = allCats.filter { seenCat.insert($0.id).inserted }
        if categories.isEmpty {
            categories = Array(Set(allVideos.map { $0.category })).filter { !$0.isEmpty }.map { Category(id: $0, title: $0) }.sorted { $0.title < $1.title }
        }
        videos = allVideos
        liveChannels = allLive
    }

    func refresh() async {
        if let data = UserDefaults.standard.data(forKey: configKey) {
            applyTVBoxData(data, description: sourceDescription)
        } else { loadBuiltIn() }
    }

    private func fetchLiveText(urlString: String) async -> String? {
        if let url = URL(string: urlString), url.scheme != nil {
            do { let (d, _) = try await URLSession.shared.data(from: url); return String(data: d, encoding: .utf8) }
            catch { return nil }
        }
        // 本地 Bundle 文件名
        let name = (urlString as NSString).deletingPathExtension
        let ext = (urlString as NSString).pathExtension
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let d = try? Data(contentsOf: url) { return String(data: d, encoding: .utf8) }
        return nil
    }

    private func fetchCatalog(site: SourceSite) async -> DabaiCatalog? {
        guard let ext = site.ext else { return nil }
        if let url = URL(string: ext), ext.hasPrefix("http") {
            do { let (d, _) = try await URLSession.shared.data(from: url); return try CatalogParser.parseDabaiCatalog(data: d) }
            catch { lastError = "加载 \(site.name) 失败：\(error.localizedDescription)"; return nil }
        }
        let name = (ext as NSString).deletingPathExtension
        let ext2 = (ext as NSString).pathExtension
        if let url = Bundle.main.url(forResource: name, withExtension: ext2.isEmpty ? "json" : ext2),
           let d = try? Data(contentsOf: url) { return try? CatalogParser.parseDabaiCatalog(data: d) }
        return nil
    }

    private func fetchCMSList(site: SourceSite) async -> [Video]? {
        // api 可能是 "https://xxx/api.php/provide/vod/" 或带 ?ac= 的完整地址
        var base = site.api
        if base.hasSuffix("/") == false && !base.contains("?") { base += "/" }
        let urlString: String
        if base.contains("?ac=") { urlString = base }
        else if base.contains("?") { urlString = base + "&ac=videolist" }
        else { urlString = base + "?ac=videolist" }
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (d, _) = try await URLSession.shared.data(from: url)
            return try CatalogParser.parseCMSList(data: d, site: site)
        } catch { return nil }
    }

    /// CMS 详情：取某条视频的完整选集
    func fetchCMSDetail(site: SourceSite, video: Video) async -> Video? {
        let cmsId = video.id.replacingOccurrences(of: "cms-\(site.key)-", with: "")
        var base = site.api
        if !base.contains("?") { base += "?ac=videolist&ids=\(cmsId)" }
        else { base += "&ac=videolist&ids=\(cmsId)" }
        guard let url = URL(string: base) else { return nil }
        do {
            let (d, _) = try await URLSession.shared.data(from: url)
            return try CatalogParser.parseCMSDetail(data: d, site: site, videoId: cmsId)
        } catch { return nil }
    }

    // MARK: - 跨源搜索
    func search(query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { searchResults = []; return }
        isSearching = true; defer { isSearching = false }
        // 先搜本地已加载的（只搜可见内容）
        var results = visibleVideos.filter { $0.title.localizedCaseInsensitiveContains(q) }
        // 再对每个可搜索的 CMS 源远程搜 ?ac=videolist&wd=（成人源关闭时跳过）
        for site in visibleSites where site.type == 0 || site.type == 1 {
            guard site.searchable == 1 else { continue }
            var base = site.api
            let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
            if base.contains("?ac=") { base += "&wd=\(encoded)" }
            else if base.contains("?") { base += "&ac=videolist&wd=\(encoded)" }
            else { base += "?ac=videolist&wd=\(encoded)" }
            guard let url = URL(string: base) else { continue }
            if let (d, _) = try? await URLSession.shared.data(from: url),
               let list = try? CatalogParser.parseCMSList(data: d, site: site) {
                results.append(contentsOf: list)
            }
        }
        var seen = Set<String>()
        searchResults = results.filter { seen.insert($0.id).inserted }.filter { adultEnabled || !$0.isAdultContent }
    }

    // MARK: - 收藏 / 历史
    func isFavorite(_ video: Video) -> Bool { favorites.contains { $0.id == video.id } }
    func toggleFavorite(_ video: Video) {
        if let i = favorites.firstIndex(where: { $0.id == video.id }) { favorites.remove(at: i) }
        else { favorites.append(video) }
        saveLocal()
    }
    func recordProgress(video: Video, url: String, position: Double, duration: Double) {
        // 成人内容：播放记录不进历史 / 不进“继续播放”（隐私保护，即使开关已开也如此）
        guard !video.isAdultContent else { return }
        guard duration > 0, position > 0 else { return }
        let rec = PlayRecord(videoId: video.id, title: video.title, poster: video.poster,
                             quality: video.quality, lastURL: url, position: position,
                             duration: duration, updatedAt: Date(), isAdult: false)
        history.removeAll { $0.videoId == video.id }
        history.insert(rec, at: 0)
        history = Array(history.prefix(50))
        saveLocal()
    }
    func progress(for video: Video) -> PlayRecord? { history.first { $0.videoId == video.id } }
    func clearHistory() { history = []; saveLocal() }
    func clearFavorites() { favorites = []; saveLocal() }

    var continueWatching: [PlayRecord] { history.filter { $0.progress > 0.02 && $0.progress < 0.98 && $0.isAdult != true } }
    func videos(in categoryId: String) -> [Video] {
        // 成人分类关闭时返回空
        if categoryId == "adult-18" && !adultEnabled { return [] }
        return visibleVideos.filter { $0.category == categoryId }
    }
    var featured4K: [Video] { visibleVideos.filter { $0.quality.contains("2160") || $0.quality.contains("2048") } }
}
