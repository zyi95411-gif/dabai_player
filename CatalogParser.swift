import Foundation

enum CatalogParser {
    /// 解析大白自定义 catalog (type 3, ext 指向的 JSON)
    static func parseDabaiCatalog(data: Data) throws -> DabaiCatalog {
        try JSONDecoder().decode(DabaiCatalog.self, from: data)
    }

    /// 解析 TVBox 订阅源 JSON
    static func parseTVBox(data: Data) throws -> TVBoxConfig {
        try JSONDecoder().decode(TVBoxConfig.self, from: data)
    }

    /// 解析 Apple CMS 列表 (?ac=videolist)
    /// 把 CMS 视频转成 Video；vod_play_url 格式常为 "线路$第1集$http...#第2集$http..."
    static func parseCMSList(data: Data, site: SourceSite) throws -> [Video] {
        let resp = try JSONDecoder().decode(CMSListResponse.self, from: data)
        return (resp.list ?? []).compactMap { cms -> Video? in
            guard let name = cms.vod_name, !name.isEmpty else { return nil }
            let id = cms.vod_id?.stringValue ?? UUID().uuidString
            var sources: [QualityOption] = []
            var episodes: [Episode] = []
            if let playURL = cms.vod_play_url, !playURL.isEmpty {
                // 按 # 分集，按 $ 分字段：名称$地址，或 地址
                for chunk in playURL.components(separatedBy: "#") {
                    let parts = chunk.components(separatedBy: "$")
                    let url = parts.last ?? ""
                    guard !url.isEmpty, url.hasPrefix("http") else { continue }
                    let epTitle = parts.count >= 2 ? parts[parts.count - 2] : "正片"
                    episodes.append(Episode(title: epTitle, url: url, quality: nil))
                }
                if let first = episodes.first {
                    sources = [QualityOption(label: "默认", url: first.url)]
                }
            }
            // 无播放地址时也保留条目（详情页再取 ids= 拉取）
            return Video(id: "cms-\(site.key)-\(id)", title: name, category: "",
                         poster: cms.vod_pic, desc: cms.vod_blurb ?? cms.vod_content,
                         year: cms.vod_year, quality: "1080p",
                         sources: sources, episodes: episodes.isEmpty ? nil : episodes)
        }
    }

    /// CMS 详情 (?ac=videolist&ids=xxx) 返回的 list[0] 带完整 vod_play_url
    static func parseCMSDetail(data: Data, site: SourceSite, videoId: String) throws -> Video? {
        let videos = try parseCMSList(data: data, site: site)
        return videos.first
    }

    /// 从 CMS play_url 文本提取所有直链
    static func extractURLs(from playURL: String) -> [String] {
        playURL.components(separatedBy: "#").compactMap { chunk in
            let url = chunk.components(separatedBy: "$").last ?? ""
            return url.hasPrefix("http") ? url : nil
        }
    }
}
