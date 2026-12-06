// 51吃瓜 - 映匣 / TVBox DRPY 规则 (js1)
// 站点: 51吃瓜网, 今日吃瓜爆料资讯平台
// 验证于 2026-12-06: 入口 efgoyfe.cc -> 线路一 beat.pcavbbogx.cc
//   -> 落地 https://hx4sz4.ieexmknd.cc/ (会跳转, 域名经常换)
// 已验证的规律:
//   首页列表: / , 翻页: /page/2/ , 共 3291 页
//   文章/视频详情: /archives/285592/
//   搜索: /search/杭州酒吧/ , 搜到 6 条
// 未验证: 播放直链. 详情页只显示“播放器加载中...”, 静态页面里
//   看不到 .m3u8 / .mp4, 播放地址是 JS 加载的. lazy 里先试正则抓
//   m3u8/mp4/video src, 抓不到就回落到让播放器嗅探详情页本身.
//   所以列表/搜索大概率能出, 播放能不能出要实测, 不保证.
// 域名换了就把下面 host 改成新落地域名, 重新上传即可.
// 18+ 专用, 不要放进公开的“大白 4K”源里, 只自己用.
var rule = {
    title: '51吃瓜',
    host: 'https://hx4sz4.ieexmknd.cc',
    homeUrl: '/',
    // 只有“最新”一个分类, 因为分类 slug 没在页面源码里确认,
    // 不编造分类地址. 想加分类, 先确认 /category/xxx/ 的真实地址再加.
    url: '/page/fypage/',
    detailUrl: '/archives/fyid/',
    searchUrl: '/search/**/page/fypage/',
    searchable: 2,
    quickSearch: 0,
    filterable: 0,
    class_name: '最新',
    class_url: 'latest',
    limit: 20,
    play_parse: true,
    // 首页推荐: 和一级一样, 抓 /archives/ 链接
    推荐: `js:
        var d = [];
        try {
            let html = request(input);
            let seen = {};
            let re = /href="(\\/archives\\/\\d+\\/)"[^>]*>([\\s\\S]{4,160}?)<\\/a>/g;
            let m;
            while ((m = re.exec(html)) !== null) {
                let id = m[1].replace(/\\D/g, '');
                if (seen[id]) continue;
                seen[id] = 1;
                let name = m[2].replace(/<[^>]+>/g, '').replace(/\\s+/g, ' ').trim();
                if (!name || name.length < 4) continue;
                d.push({ vod_id: id, vod_name: name, vod_pic: '', vod_remarks: '' });
                if (d.length >= 20) break;
            }
        } catch (e) {}
        setResult(d);
    `,
    // 一级: 列表页, 抓 /archives/ 链接 + 附近的图片
    一级: `js:
        var d = [];
        try {
            let html = request(input);
            let seen = {};
            let re = /href="(\\/archives\\/\\d+\\/)"[^>]*>([\\s\\S]{4,200}?)<\\/a>/g;
            let m;
            while ((m = re.exec(html)) !== null) {
                let id = m[1].replace(/\\D/g, '');
                if (seen[id]) continue;
                seen[id] = 1;
                let name = m[2].replace(/<[^>]+>/g, '').replace(/\\s+/g, ' ').trim();
                if (!name || name.length < 4) continue;
                // 在链接前后找一张图当封面, 找不到就留空
                let pic = '';
                let seg = html.slice(Math.max(0, m.index - 2000), m.index + 2000);
                let pm = seg.match(/https?:\\/\\/pic\\.ksfwni\\.cn\\/[^"'\\s]+\\.(?:jpe?g|png|gif|webp)/);
                if (pm) pic = pm[0];
                d.push({ vod_id: id, vod_name: name, vod_pic: pic, vod_remarks: '' });
                if (d.length >= 20) break;
            }
        } catch (e) {}
        setResult(d);
    `,
    // 二级: 详情页
    二级: `js:
        var VOD = { vod_id: input };
        try {
            let html = request(input);
            let tm = html.match(/<title>([\\s\\S]*?)\\s*\\|\\s*51吃瓜网<\\/title>/);
            if (tm) VOD.vod_name = tm[1].trim();
            let pm = html.match(/https?:\\/\\/pic\\.ksfwni\\.cn\\/[^"'\\s]+\\.(?:jpe?g|png|webp)/);
            if (pm) VOD.vod_pic = pm[0];
            let cm = html.match(/<meta[^>]+name=["']description["'][^>]+content=["']([^"']+)["']/);
            if (cm) VOD.vod_content = cm[1];
            VOD.vod_play_from = '51吃瓜';
            VOD.vod_play_url = '正片$' + input;
        } catch (e) {
            VOD.vod_name = '51吃瓜';
            VOD.vod_play_from = '51吃瓜';
            VOD.vod_play_url = '正片$' + input;
        }
        VOD = JSON.stringify(VOD);
    `,
    // 搜索: 和一级一样, 复用列表解析
    搜索: `js:
        var d = [];
        try {
            let html = request(input);
            let seen = {};
            let re = /href="(\\/archives\\/\\d+\\/)"[^>]*>([\\s\\S]{4,200}?)<\\/a>/g;
            let m;
            while ((m = re.exec(html)) !== null) {
                let id = m[1].replace(/\\D/g, '');
                if (seen[id]) continue;
                seen[id] = 1;
                let name = m[2].replace(/<[^>]+>/g, '').replace(/\\s+/g, ' ').trim();
                if (!name || name.length < 4) continue;
                d.push({ vod_id: id, vod_name: name, vod_pic: '', vod_remarks: '' });
                if (d.length >= 20) break;
            }
        } catch (e) {}
        setResult(d);
    `,
    // lazy: 播放. 先在详情页源码里找直链, 找不到就回落嗅探.
    lazy: `js:
        try {
            let html = request(input);
            let m = html.match(/https?:\\/\\/[^"'\\s\\\\]+\\.m3u8[^"'\\s\\\\]*/);
            if (m) { input = { parse: 0, url: m[0] }; }
            else {
                m = html.match(/https?:\\/\\/[^"'\\s\\\\]+\\.mp4[^"'\\s\\\\]*/);
                if (m) { input = { parse: 0, url: m[0] }; }
                else {
                    m = html.match(/<video[^>]+src=["']([^"']+)["']/);
                    if (m) { input = { parse: 0, url: m[1] }; }
                    else {
                        m = html.match(/source\\s+src=["']([^"']+)["']/);
                        if (m) { input = { parse: 0, url: m[1] }; }
                        else { input = { parse: 1, url: input }; }
                    }
                }
            }
        } catch (e) {
            input = { parse: 1, url: input };
        }
    `,
};
