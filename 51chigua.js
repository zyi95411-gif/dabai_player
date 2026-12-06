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
        const res = globalThis.req(url, { headers: { 'User-Agent': UA, Referer: host + '/', Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' }, timeout: 15000 });
        return String((res && res.content) || '');
    } catch (e) {
        return '';
    }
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
    // 抓 /archives/123456/ 链接, 链接里的文字当标题
    const re = /href="(\/archives\/(\d+)\/)"[^>]*>([\s\S]{4,200}?)<\/a>/g;
    let m;
    while ((m = re.exec(html)) !== null) {
        const id = m[2];
        if (seen[id]) continue;
        seen[id] = 1;
        const name = stripTags(m[3]);
        if (!name || name.length < 4) continue;
        // 在链接前后找一张图当封面
        let pic = '';
        const seg = html.slice(Math.max(0, m.index - 2000), m.index + 2000);
        const pm = seg.match(/https?:\/\/pic\.ksfwni\.cn\/[^"'\s]+?\.(?:jpe?g|png|gif|webp)/);
        if (pm) pic = pm[0];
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
        return { class: [{ type_id: 'latest', type_name: '最新' }], filters: {} };
    },

    homeVod() {
        const html = fetchText(host + '/');
        return { list: parseList(html) };
    },

    category(tid, pg) {
        const page = parseInt(pg, 10) || 1;
        const html = fetchText(page <= 1 ? host + '/' : host + '/page/' + page + '/');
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
