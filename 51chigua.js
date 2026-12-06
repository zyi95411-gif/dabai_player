// 51吃瓜 - 映匣 (Yingxia / jo32/tvbox-silicon) JS spider
// 格式说明: 映匣的 JS 外挂不是 DRPY 的 var rule, 而是 export default { init, home, homeVod, category, detail, search, play }
// 之前那版用 var rule, 映匣报 "The script exports no spider" 就是因为没导出 spider.
// 本版按映匣内置蜘蛛的写法改写: 用 globalThis.req 同步取页面, 正则解析, 不依赖 ./_lite.js.
// 站点: 51吃瓜网, 今日吃瓜爆料资讯平台
// 验证于 2026-12-06: 入口 efgoyfe.cc -> 线路一 beat.pcavbbogx.cc -> 落地 https://hx4sz4.ieexmknd.cc/ (域名经常换)
// 已验证的规律:
//   首页列表: / , 翻页: /page/2/ , 共 3291 页
//   文章/视频详情: /archives/285592/
//   搜索: /search/杭州酒吧/ , 搜到 6 条
// 未验证: 播放直链. 详情页只显示“播放器加载中...”, 静态页面里看不到 .m3u8 / .mp4, 播放地址是 JS 加载的.
//   play() 里先试正则抓 m3u8/mp4/video src, 抓不到就回落 parse:1, 让映匣嗅探详情页本身.
//   所以列表/搜索大概率能出, 播放能不能出要实测, 不保证.
// 域名换了就把下面 host 改成新落地域名, 重新上传即可.
// 18+ 专用, 不要放进公开的“大白 4K”源里, 只自己用.

const UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';

let host = 'https://hx4sz4.ieexmknd.cc';

function cleanHost(value) {
    let text = String(value || '').trim();
    if (!text) return '';
    if (text.startsWith('//')) text = 'https:' + text;
    if (!/^https?:\/\//.test(text)) text = 'https://' + text;
    return text.replace(/\/+$/, '');
}

function fetchText(url) {
    try {
        let address = url;
        for (let hop = 0; hop < 6; hop++) {
            const res = globalThis.req(address, { headers: { 'User-Agent': UA, Referer: host + '/', Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' }, timeout: 15000, redirect: false });
            if (!res) return '';
            const code = res.code || 0;
            const headers = res.headers || {};
            const loc = headers.location || headers.Location;
            if (code >= 300 && code < 400 && loc) {
                const next = String(Array.isArray(loc) ? loc[0] : loc);
                address = /^https?:\/\//.test(next) ? next : (next.startsWith('//') ? 'https:' + next : host + (next.startsWith('/') ? next : '/' + next));
                continue;
            }
            return String(res.content || '');
        }
        return '';
    } catch (e) {
        return '';
    }
}

// 从 WordPress feed (/feed/) 解析最新文章. 原因: 首页静态 HTML 里主列表是 JS 渲染的,
// 直接抓只能抓到顶部导航“官方活动”下拉里的两条: /archives/187826/ 原创招募、/archives/144493/ 百万现金扶持,
// 主列表文章根本不在静态 HTML 里. feed 是 WordPress 6.9 的标准 RSS, 有 10 条, 标题/link/图都在里面.
// 图不在 img src 里, 在 z-image-loader-url="https://pic.ksfwni.cn/..." 里, 只找 src 会一张都抓不到.
function parseFeed(xml) {
    const list = [];
    const seen = {};
    const items = String(xml || '').match(/<item>([\s\S]*?)<\/item>/g) || [];
    for (const item of items) {
        const lm = item.match(/<link>\s*(?:<!\[CDATA\[)?\s*(https?:\/\/[^<\s]+\/archives\/(\d+)\/)[^<]*?(?:\]\]>)?\s*<\/link>/);
        if (!lm) continue;
        const id = lm[2];
        if (seen[id]) continue;
        let name = '';
        const tm = item.match(/<title>\s*(?:<!\[CDATA\[)?([\s\S]*?)(?:\]\]>)?\s*<\/title>/);
        if (tm) name = stripTags(tm[1]).replace(/<!\[CDATA\[/g, '').replace(/\]\]>/g, '').trim();
        if (!name || name.length < 8) continue;
        seen[id] = 1;
        let pic = '';
        const pm = item.match(/z-image-loader-url=["'](https?:\/\/pic\.ksfwni\.cn\/[^"']+?\.(?:jpe?g|png|webp))["']/);
        if (pm) pic = pm[1];
        else {
            const pm2 = item.match(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s<>]+?\.(?:jpe?g|png|webp)/);
            if (pm2) pic = pm2[0];
        }
        list.push({ vod_id: id, vod_name: name, vod_pic: pic, vod_remarks: '' });
        if (list.length >= 10) break;
    }
    return list;
}

function latestList() {
    const feed = parseFeed(fetchText(host + '/feed/'));
    if (feed.length) return feed;
    return parseList(fetchText(host + '/'));
}

function absUrl(path) {
    if (!path) return '';
    if (/^https?:\/\//.test(path)) return path;
    if (path.startsWith('//')) return 'https:' + path;
    return host + (path.startsWith('/') ? path : '/' + path);
}

function stripTags(s) {
    return String(s || '').replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/\s+/g, ' ').trim();
}

function parseList(html) {
    const list = [];
    const seen = {};
    // 旧版只认 <a> 里 200 字以内的标题, 真实卡片里有图+标题+作者日期, 远超 200 字, 全漏了,
    // 只剩“原创招募”“百万现金扶持”这种短链接. 新版: 按 <a> 逐个抓, 内文放宽到 2000 字,
    // 标题优先取里面的 h2/h3, 再取 a 的 title 属性; 图只在 a 本身或附近 800 字里找, 不跨文章.
    const re = /<a\b([^>]*)>([\s\S]*?)<\/a>/g;
    let m;
    while ((m = re.exec(html)) !== null) {
        const attrs = m[1] || '', inner = m[2] || '';
        const hm = attrs.match(/href=["']\/archives\/(\d+)\/["']/);
        if (!hm) continue;
        const id = hm[1];
        if (seen[id]) continue;
        let name = '';
        const h = inner.match(/<h[123][^>]*>([\s\S]*?)<\/h[123]>/);
        if (h) name = stripTags(h[1]);
        if (!name) {
            const ta = attrs.match(/title=["']([^"']+)["']/);
            if (ta) name = ta[1].trim();
        }
        if (!name) name = stripTags(inner).slice(0, 60);
        // 短标题多半是导航/招募横幅, 不是正文; 没标题的纯图片链接也跳过, 等后面标题链接再抓同一 id
        if (!name || name.length < 8) continue;
        seen[id] = 1;
        let pic = '';
        const pm = inner.match(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s]+?\.(?:jpe?g|png|webp)/);
        if (pm) pic = pm[0];
        else {
            // 封面一般在标题链接前面那个图片链接里, 取链接前面 800 字里最后一个图, 不要取更早的上一篇文章的图
            const before = html.slice(Math.max(0, m.index - 800), m.index);
            const all = [...before.matchAll(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s]+?\.(?:jpe?g|png|webp)/g)];
            if (all.length) pic = all[all.length - 1][0];
            else {
                const after = html.slice(m.index, Math.min(html.length, m.index + 800));
                const pm2 = after.match(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s]+?\.(?:jpe?g|png|webp)/);
                if (pm2) pic = pm2[0];
            }
        }
        list.push({ vod_id: id, vod_name: name, vod_pic: pic, vod_remarks: '' });
        if (list.length >= 20) break;
    }
    return list;
}

export default {
    init(ext) {
        let value = String(ext || '').trim();
        if (!value) return;
        if (value.startsWith('{')) {
            try {
                const c = JSON.parse(value);
                value = c.site || c.host || c.url || c.api || '';
            } catch (e) { value = ''; }
        }
        const h = cleanHost(value);
        if (h) host = h;
    },

    home() {
        return { class: [{ type_id: 'latest', type_name: '最新' }], filters: {}, list: latestList() };
    },

    homeVod() {
        return { list: latestList() };
    },

    category(tid, pg) {
        const page = parseInt(pg, 10) || 1;
        if (page <= 1) {
            const list = latestList();
            return { page: page, pagecount: 3291, limit: list.length, total: 3291, list: list };
        }
        const html = fetchText(host + '/page/' + page + '/');
        const list = parseList(html);
        return { page: page, pagecount: 3291, limit: list.length, total: list.length * 3291, list: list };
    },

    detail(id) {
        const url = absUrl('/archives/' + String(id).replace(/\D/g, '') + '/');
        const html = fetchText(url);
        let name = '';
        const tm = html.match(/<title>([\s\S]*?)\s*\|\s*51吃瓜网<\/title>/);
        if (tm) name = stripTags(tm[1]);
        if (!name) {
            const h1 = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
            if (h1) name = stripTags(h1[1]);
        }
        let pic = '';
        const pm = html.match(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s]+?\.(?:jpe?g|png|webp)/);
        if (pm) pic = pm[0];
        let content = '';
        const cm = html.match(/<meta[^>]+name=["']description["'][^>]+content=["']([^"']+)["']/);
        if (cm) content = cm[1];
        return { list: [{
            vod_id: String(id).replace(/\D/g, ''),
            vod_name: name || '51吃瓜',
            vod_pic: pic,
            vod_content: content,
            vod_play_from: '51吃瓜',
            vod_play_url: '正片$' + url
        }] };
    },

    search(wd, quick, pg) {
        const page = parseInt(pg, 10) || 1;
        const q = encodeURIComponent(String(wd || ''));
        const url = page <= 1 ? host + '/search/' + q + '/' : host + '/search/' + q + '/page/' + page + '/';
        const html = fetchText(url);
        return { page: page, list: parseList(html) };
    },

    play(flag, id) {
        const url = /^https?:\/\//.test(String(id || '')) ? String(id) : absUrl('/archives/' + String(id || '').replace(/\D/g, '') + '/');
        const html = fetchText(url);
        let m = html.match(/https?:\/\/[^"'\s\\]+\.m3u8[^"'\s\\]*/);
        if (m) return { parse: 0, url: m[0], header: { 'User-Agent': UA, Referer: url } };
        m = html.match(/https?:\/\/[^"'\s\\]+\.mp4[^"'\s\\]*/);
        if (m) return { parse: 0, url: m[0], header: { 'User-Agent': UA, Referer: url } };
        m = html.match(/<video[^>]+src=["']([^"']+)["']/);
        if (m) return { parse: 0, url: absUrl(m[1]), header: { 'User-Agent': UA, Referer: url } };
        m = html.match(/<source[^>]+src=["']([^"']+)["']/);
        if (m) return { parse: 0, url: absUrl(m[1]), header: { 'User-Agent': UA, Referer: url } };
        // 抓不到直链, 回落让映匣嗅探详情页
        return { parse: 1, url: url };
    }
};
