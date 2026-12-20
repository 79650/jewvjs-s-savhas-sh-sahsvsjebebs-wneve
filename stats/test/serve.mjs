// Local preview: the built Worker on a fake D1, filled with sample players. node --experimental-sqlite test/serve.mjs
import http from "node:http";
import { makeD1 } from "./d1.mjs";
const worker = (await import("../dist/worker.js")).default;
const env = { DB: makeD1(), STATS_PATH: "previewpathpreview1234", ACCESS_KEY: "preview-key", LOG_TOKEN: "preview-token-1234", LOG_PATH: "previewlogpath123456" };
const ctx = { waitUntil() {} };
const names = ["shadowninja_77", "blaze_rell", "mika_tsuki", "vortex_gg", "kenji_x", "aqua_void", "nova_kyuu", "rin_dev", "tempest_09", "sora_zz", "pixel_wolf", "luna_vex"];
const ccs = ["TR", "US", "BR", "DE", "GB", "JP"];
const feats = ["sa_enabled", "esp_throttle", "rank_on", "p_noclip", "sh_immortal", "mv_run"];
const rnd = (() => { let s = 7; return () => ((s = (s * 16807) % 2147483647) / 2147483647); })();
const post = (body, cc) => worker.fetch(Object.assign(new Request("http://x/previewlogpath123456", { method: "POST", body: JSON.stringify({ k: env.LOG_TOKEN, ...body }) }), { cf: { country: cc } }), env, ctx);
for (let i = 0; i < names.length; i++) {
    const uid = 1000 + i;
    for (let k = 0; k < 2 + Math.floor(rnd() * 20); k++) {
        const sid = `seed${uid}x${k}xxxx`;
        await post({ t: "start", uid, sid, name: names[i], plat: i % 3 ? "pc" : "mobile", prem: i % 4 === 0, age: 300 + i * 70, exec: ["Wave", "Solara", "Delta"][i % 3], game: i % 4 ? "shindo" : "minigames", ver: "v1.00", load: 1.5 + rnd() * 3, feats: feats.filter(() => rnd() > 0.5) }, ccs[i % 6]);
        const back = Math.floor(rnd() * 13 * 86400);
        env.DB.raw.exec(`UPDATE sessions SET ts = ts - ${back}, last = ts - ${back} + ${600 + Math.floor(rnd() * 3000)} WHERE sid = '${sid}'`);
    }
    env.DB.raw.exec(`UPDATE players SET first_seen = (SELECT MIN(ts) FROM sessions WHERE uid = ${uid}), last_seen = (SELECT MAX(last) FROM sessions WHERE uid = ${uid}) WHERE uid = ${uid}`);
}
await post({ t: "start", uid: 1000, sid: "liveliveliveA", name: names[0], plat: "pc", exec: "Wave", game: "shindo", ver: "v1.00", load: 2 });
env.DB.raw.exec("UPDATE sessions SET ts = ts - 30 WHERE sid = 'liveliveliveA'");
await post({ t: "error", uid: 1001, sid: "seed1001x0xxxx", msg: "attempt to index nil with 'Position'", w: "esp", ver: "v1.00" });
await post({ t: "error", uid: 1002, sid: "seed1002x0xxxx", msg: "<img src=x onerror=alert(1)>", w: "<b>x</b>", ver: "v1.00" });
http.createServer(async (req, res) => {
    const chunks = [];
    for await (const c of req) chunks.push(c);
    const r = Object.assign(new Request("http://127.0.0.1:8787" + req.url, { method: req.method, headers: req.headers, body: ["GET", "HEAD"].includes(req.method) ? undefined : Buffer.concat(chunks) }), { cf: { country: "TR" } });
    const out = await worker.fetch(r, env, ctx);
    const headers = Object.fromEntries(out.headers);
    const cookies = out.headers.getSetCookie ? out.headers.getSetCookie() : [];
    if (cookies.length) headers["set-cookie"] = cookies;
    res.writeHead(out.status, headers);
    res.end(Buffer.from(await out.arrayBuffer()));
}).listen(8787, () => console.log("ready"));
