import Foundation

// MARK: - 画质选项
struct QualityOption: Codable, Hashable, Identifiable {
    var id: String { label + "|" + url }
    var label: String
    var url: String
    var isHLS: Bool { url.lowercased().contains(".m3u8") }
}

// MARK: - 视频
struct Video: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var category: String
    var poster: String?
    var desc: String?
    var year: String?
    var quality: String
    var sources: [QualityOption]
    var episodes: [Episode]? = nil

    var posterURL: URL? {
        guard let poster, let u = URL(string: poster) else { return nil }
        return u
    }
    var bestSource: QualityOption? { sources.first { !$0.url.isEmpty } }
    var playableSources: [QualityOption] { sources.filter { !$0.url.isEmpty } }
    var hasPlayableSource: Bool { playableSources.isEmpty == false }
    var displayQuality: String { quality }
    /// 成人内容判定：分类为 adult-18 即成人
    var isAdultContent: Bool { category == "adult-18" }
}

struct Episode: Codable, Hashable, Identifiable {
    var id: String { title + "|" + url }
    var title: String
    var url: String
    var quality: String?
}

struct Category: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var isAdult: Bool? = nil
}

// MARK: - 订阅源站点 (TVBox sites)
struct SourceSite: Codable, Hashable, Identifiable {
    var id: String { key }
    var key: String
    var name: String
    var type: Int
    var api: String
    var searchable: Int?
    var quickSearch: Int?
    var filterable: Int?
    var ext: String?
    var isAdult: Bool? = nil
}

struct LiveEntry: Codable, Hashable {
    var name: String
    var type: Int?
    var url: String
    var epg: String?
}

struct TVBoxConfig: Codable {
    var spider: String?
    var sites: [SourceSite]
    var lives: [LiveEntry]?
    var parses: [String]?
    var flags: [String]?
}

// MARK: - 直播频道
struct LiveChannel: Codable, Hashable, Identifiable {
    var id: String { name + "|" + url }
    var name: String
    var group: String
    var url: String
    var logo: String?
}

// MARK: - 自定义 catalog (type 3, 大白 4K)
struct DabaiCatalog: Codable {
    var name: String
    var version: String?
    var categories: [Category]
    var videos: [Video]
}

// MARK: - Apple CMS (type 0/1) 最小解析模型
// 响应示例: {"code":1,"msg":"...","page":1,"pagecount":10,"limit":20,"total":100,
//   "list":[{"vod_id":123,"vod_name":"...","vod_pic":"...","vod_blurb":"...","vod_year":"2024",
//             "vod_play_url":"...","vod_play_from":"..."}]}
struct CMSListResponse: Codable {
    var code: Int?
    var list: [CMSVideo]?
}
struct CMSVideo: Codable {
    var vod_id: CMSID?
    var vod_name: String?
    var vod_pic: String?
    var vod_blurb: String?
    var vod_content: String?
    var vod_year: String?
    var vod_play_url: String?
    var vod_play_from: String?
    // 详情接口 vod_play_url 可能在 list[0]，或单独字段
    var vod_play_note: String?
}
enum CMSID: Codable, Hashable {
    case int(Int), string(String)
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { self = .int(i); return }
        self = .string(try c.decode(String.self))
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self { case .int(let i): try c.encode(i); case .string(let s): try c.encode(s) }
    }
    var stringValue: String {
        switch self { case .int(let i): return String(i); case .string(let s): return s }
    }
}

// MARK: - 历史 / 继续播放
struct PlayRecord: Codable, Hashable, Identifiable {
    var id: String { videoId }
    var videoId: String
    var title: String
    var poster: String?
    var quality: String
    var lastURL: String
    var position: Double
    var duration: Double
    var updatedAt: Date
    var isAdult: Bool? = nil
    var progress: Double { duration > 0 ? min(1, position / duration) : 0 }
}
