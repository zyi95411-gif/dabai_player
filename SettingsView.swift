import SwiftUI
import LocalAuthentication

struct SettingsView: View {
    @EnvironmentObject var store: SubscriptionStore
    @EnvironmentObject var downloads: DownloadManager
    @State private var showClearConfirm = false
    // 成人 18+ 开关流程状态
    @State private var adultToggle = false
    @State private var showAgeConfirm = false
    @State private var showBiometricError = false
    @State private var biometricErrorMsg = ""

    var body: some View {
        NavigationStack {
            List {
                Section("关于") {
                    HStack { Text("大白影匣"); Spacer(); Text("1.0.0").foregroundColor(.secondary) }
                    Text("像映匣一样的聚合播放器：SwiftUI + AVKit，iPhone 专用，iOS 17+。无账号、无追踪，收藏与历史只存本机。")
                        .font(.caption).foregroundColor(.secondary)
                    Text("片源说明：内置「大白 4K」只含 Blender 开源短片（CC-BY）与 NASA 公共领域 4K 素材，不含任何盗版采集站。画质按原始文件诚实标注。")
                        .font(.caption).foregroundColor(.secondary)
                }
                // MARK: - 成人 18+ 专区（默认关闭）
                Section("成人 18+ 专区") {
                    Toggle("成人 18+ 专区", isOn: $adultToggle)
                        .onChange(of: adultToggle) { _, newValue in
                            if newValue && !store.adultEnabled {
                                // 未验证前不真正打开：先弹年满 18 岁确认，确认后才走 Face ID / Touch ID
                                adultToggle = false
                                showAgeConfirm = true
                            } else if !newValue {
                                store.setAdultEnabled(false)
                            }
                            // newValue == true 且 store.adultEnabled 已为 true：验证刚通过，不再重复弹窗
                        }
                    Text(store.adultEnabled ? "已开启：成人分类与成人源可见，详情页显示 18+ 标识；成人播放记录不进“继续播放”。" : "默认关闭：成人分类、成人视频、成人源不出现在首页、搜索、历史、继续播放与订阅源列表里。")
                        .font(.caption).foregroundColor(.secondary)
                    Text("未成年人禁用。开启后请勿将手机交给未成年人使用；关闭开关可立即隐藏全部成人内容。")
                        .font(.caption).foregroundColor(.secondary)
                }
                Section("离线下载") {
                    if downloads.downloads.isEmpty { Text("暂无下载").font(.caption).foregroundColor(.secondary) }
                    ForEach(downloads.downloads) { item in
                        HStack {
                            VStack(alignment: .leading) { Text(item.title).font(.subheadline); Text(item.quality + " · " + item.downloadedAt.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundColor(.secondary) }
                            Spacer()
                            Button(role: .destructive) { downloads.delete(item) } label: { Image(systemName: "trash") }
                        }
                    }
                    ForEach(Array(downloads.activeProgress.keys), id: \.self) { id in
                        VStack(alignment: .leading) {
                            Text(downloads.activeTitles[id] ?? id).font(.caption)
                            ProgressView(value: downloads.activeProgress[id] ?? 0)
                        }
                    }
                    Text("仅 MP4 可下载；HLS（.m3u8）请改选 MP4 清晰度。").font(.caption).foregroundColor(.secondary)
                }
                Section("数据") {
                    Button("清除观看历史") { store.clearHistory() }
                    Button("清除全部收藏") { store.clearFavorites() }
                    Button("恢复内置大白 4K 订阅源") { store.loadBuiltIn() }
                }
                Section("已知限制") {
                    Text("· 未在真机实测，以 Xcode 真机运行结果为准。\n· iOS 只支持 HLS / MP4，不支持 WebM 直播与部分冷门编码。\n· 4K 播放建议 Wi-Fi，流量下注意用量。\n· 部分 CMS 源需要你自己填 api 地址，本 App 不提供采集站。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.navigationTitle("设置")
            .onAppear { adultToggle = store.adultEnabled }
            .alert("你已年满 18 岁吗？", isPresented: $showAgeConfirm) {
                Button("取消", role: .cancel) { adultToggle = false }
                Button("我已年满 18 岁，继续验证") { verifyBiometrics() }
            } message: {
                Text("成人 18+ 专区仅限年满 18 岁的成年人使用。下一步将用面容 ID / 触控 ID 验证一次，确认是本人在操作。未成年人请勿开启。")
            }
            .alert("验证失败", isPresented: $showBiometricError) {
                Button("好", role: .cancel) { adultToggle = false }
            } message: { Text(biometricErrorMsg) }
        }
    }

    /// Face ID / Touch ID 验证一次，通过才真正开启
    private func verifyBiometrics() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            biometricErrorMsg = "本机未开启面容 ID / 触控 ID（或未录入生物信息）。请先在系统「设置 → 面容 ID 与密码 / 触控 ID 与密码」里开启后再试。"
            showBiometricError = true
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "开启成人 18+ 专区需要验证你是本人") { success, err in
            Task { @MainActor in
                if success {
                    store.setAdultEnabled(true)
                    adultToggle = true
                } else {
                    biometricErrorMsg = err?.localizedDescription ?? "验证未通过，成人专区未开启。"
                    showBiometricError = true
                    adultToggle = false
                }
            }
        }
    }
}
