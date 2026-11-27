import Foundation

enum M3UParser {
    /// 解析 M3U / TXT 直播列表
    /// 支持 #EXTINF:-1 group-title="分组" tvg-logo="..." ,频道名 \n http...
    /// 也支持 TXT 格式：分组,#genre# \n 频道名,http...
    static func parse(text: String) -> [LiveChannel] {
        var channels: [LiveChannel] = []
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var i = 0
        var currentGroup = "全部"
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("#EXTM3U") { i += 1; continue }
            if line.hasPrefix("#EXTINF") {
                let group = attribute(line, key: "group-title") ?? currentGroup
                let logo = attribute(line, key: "tvg-logo")
                let name = line.components(separatedBy: ",").last?.trimmingCharacters(in: .whitespaces) ?? "未知频道"
                if i + 1 < lines.count, lines[i + 1].hasPrefix("http") {
                    channels.append(LiveChannel(name: name, group: group, url: lines[i + 1], logo: logo))
                    i += 2; continue
                }
            } else if line.contains(",") && !line.hasPrefix("#") {
                // TXT: 频道名,url 或 分组,#genre#
                let parts = line.components(separatedBy: ",")
                if parts.count >= 2 {
                    if parts[1].trimmingCharacters(in: .whitespaces) == "#genre#" {
                        currentGroup = parts[0]
                    } else if parts[1].hasPrefix("http") {
                        channels.append(LiveChannel(name: parts[0], group: currentGroup, url: parts[1], logo: nil))
                    }
                }
            }
            i += 1
        }
        return channels
    }

    private static func attribute(_ line: String, key: String) -> String? {
        guard let r = line.range(of: key + "=\"") else { return nil }
        let rest = line[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }
}
