import Foundation
import SwiftUI

struct DownloadedItem: Codable, Hashable, Identifiable {
    var id: String { videoId }
    var videoId: String
    var title: String
    var quality: String
    var fileName: String
    var downloadedAt: Date
    var localURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads").appendingPathComponent(fileName)
    }
}

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    @Published var downloads: [DownloadedItem] = []
    @Published var activeProgress: [String: Double] = [:]
    @Published var activeTitles: [String: String] = [:]

    private var session: URLSession!
    private let listKey = "dabai.downloads"
    private var tasks: [String: URLSessionDownloadTask] = [:]

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: "com.dabai.player.downloads")
        config.sessionSendsLaunchEvents = true
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        if let d = UserDefaults.standard.data(forKey: listKey),
           let v = try? JSONDecoder().decode([DownloadedItem].self, from: d) {
            downloads = v.filter { FileManager.default.fileExists(atPath: $0.localURL.path) }
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(downloads) { UserDefaults.standard.set(d, forKey: listKey) }
    }

    private func downloadsDir() throws -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Downloads")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func isDownloaded(_ video: Video) -> Bool { downloads.contains { $0.videoId == video.id } }
    func isDownloading(_ video: Video) -> Bool { activeProgress[video.id] != nil }

    func download(video: Video, source: QualityOption) {
        guard let url = URL(string: source.url) else { return }
        guard !isDownloading(video), !isDownloaded(video) else { return }
        // HLS (.m3u8) 不适合整包下载：提示用户改选 MP4
        if source.isHLS { return }
        let task = session.downloadTask(with: url)
        tasks[video.id] = task
        activeTitles[video.id] = video.title
        activeProgress[video.id] = 0
        task.resume()
    }

    func cancel(videoId: String) {
        tasks[videoId]?.cancel()
        tasks[videoId] = nil
        activeProgress[videoId] = nil
    }

    func delete(_ item: DownloadedItem) {
        try? FileManager.default.removeItem(at: item.localURL)
        downloads.removeAll { $0.id == item.id }
        save()
    }

    func localVideo(for item: DownloadedItem) -> Video {
        Video(id: item.videoId, title: item.title, category: "", poster: nil, desc: "本地下载",
              year: nil, quality: item.quality,
              sources: [QualityOption(label: item.quality, url: item.localURL.absoluteString)])
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        // 找到对应的 videoId：用 task 的 originalRequest 无法直接映射，这里用 taskIdentifier 遍历
        Task { @MainActor in
            for (id, t) in self.tasks where t.taskIdentifier == downloadTask.taskIdentifier {
                self.activeProgress[id] = progress
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        Task { @MainActor in
            guard let (id, _) = self.tasks.first(where: { $0.value.taskIdentifier == downloadTask.taskIdentifier }) else { return }
            let title = self.activeTitles[id] ?? id
            do {
                let dir = try self.downloadsDir()
                let fileName = (downloadTask.originalRequest?.url?.lastPathComponent ?? "video.mp4")
                let dest = dir.appendingPathComponent("\(id)-\(fileName)")
                if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
                try FileManager.default.moveItem(at: location, to: dest)
                let item = DownloadedItem(videoId: id, title: title, quality: "MP4",
                                          fileName: dest.lastPathComponent, downloadedAt: Date())
                self.downloads.removeAll { $0.id == id }
                self.downloads.insert(item, at: 0)
                self.save()
            } catch { print("下载保存失败：\(error)") }
            self.activeProgress[id] = nil
            self.activeTitles[id] = nil
            self.tasks[id] = nil
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            Task { @MainActor in
                for (id, t) in self.tasks where t.taskIdentifier == task.taskIdentifier {
                    self.activeProgress[id] = nil; self.activeTitles[id] = nil; self.tasks[id] = nil
                    print("下载失败 \(id): \(error.localizedDescription)")
                }
            }
        }
    }
}
