import assert from "node:assert/strict";
import { makeD1 } from "./d1.mjs";

const mod = await import("../dist/worker.js");
const worker = mod.default;
const env = { DB: makeD1(), STATS_PATH: "a".repeat(8) + "secretpath1234", ACCESS_KEY: "correct-horse-battery", LOG_TOKEN: "tok-123456789", LOG_PATH: "logpath-0123456789abc", DISCORD_WEBHOOK: "https://discord.test/hook" };
const sent = [];
globalThis.fetch = async (url, init) => (sent.push({ url, body: JSON.parse(init.body) }), new Response("", { status: 204 }));
const pending = [];
const ctx = { waitUntil: (p) => pending.push(p) };
const base = "/" + env.STATS_PATH;
let pass = 0;
const ok = (c, m) => (assert.ok(c, m), pass++);

async function call(path, init = {}, country = "TR") {
    const req = new Request("https://qustah.xyz" + path, init);
    Object.defineProperty(req, "cf", { value: { country } });
    const res = await worker.fetch(req, env, ctx);
    await Promise.all(pending.splice(0));
    return res;
}
const log = (body, country) => call("/logpath-0123456789abc", { method: "POST", body: JSON.stringify({ k: env.LOG_TOKEN, ...body }) }, country);

// --- ingest auth
ok((await call("/logpath-0123456789abc", { method: "POST", body: JSON.stringify({ k: "bad", t: "start", uid: 1, sid: "abcdef" }) })).status === 401, "bad token rejected");
ok((await call("/logpath-0123456789abc", { method: "POST", body: "{nope" })).status === 400, "bad json rejected");
ok((await call("/logpath-0123456789abc", { method: "GET" })).status === 404, "GET on the log path is a 404");
ok((await call("/api/log", { method: "POST", body: "{}" })).status === 404, "the old /api/log path is gone");

// --- start / ping / error
let r = await log({ t: "start", uid: 111, sid: "sess-111-a", name: "alpha", plat: "pc", prem: true, age: 800, exec: "Wave", game: "shindo", ver: "v1.00", load: 2.4, feats: ["esp", "sa"] });
ok(r.status === 200, "start ok");
r = await log({ t: "start", uid: 222, sid: "sess-222-a", name: "beta", plat: "mobile", exec: "Delta", game: "minigames", ver: "v1.00", load: 3.6, feats: ["farm"] }, "US");
r = await log({ t: "ping", uid: 111, sid: "sess-111-a", feats: ["esp", "sa", "farm"] });
ok((await env.DB.prepare("SELECT COUNT(*) AS c FROM feats WHERE sid = 'sess-111-a'").first()).c === 3, "ping adds features");
const p1 = await env.DB.prepare("SELECT * FROM players WHERE uid = 111").first();
ok(p1.runs === 1 && p1.cc === "TR" && p1.prem === 1, "player row stored with country only");
ok(!Object.keys(p1).some((k) => /^(ip|lat|lon|lng|city|zip|isp|asn)/i.test(k)), "no location columns");
// same player, new session after the dedupe window
env.DB.raw.exec("UPDATE sessions SET ts = ts - 60 WHERE uid = 111");
await log({ t: "start", uid: 111, sid: "sess-111-b", name: "alpha", plat: "pc", exec: "Wave", game: "shindo", ver: "v1.00" });
ok((await env.DB.prepare("SELECT runs FROM players WHERE uid = 111").first()).runs === 2, "returning player is not new");
ok((await env.DB.prepare("SELECT COUNT(*) AS c FROM players").first()).c === 2, "two players total");
// duplicate start inside 10s window is ignored
r = await (await log({ t: "start", uid: 111, sid: "sess-111-c", name: "alpha" })).json();
ok(r.skipped === true, "rapid duplicate start skipped");

sent.length = 0;
await log({ t: "error", uid: 111, sid: "sess-111-b", msg: "attempt to index nil with 'Position' 123456789", w: "esp", ver: "v1.00" });
ok(sent.length === 1 && /New error/.test(sent[0].body.content), "first error alerts Discord");
await log({ t: "error", uid: 222, sid: "sess-222-a", msg: "attempt to index nil with 'Position' 987654321", w: "esp", ver: "v1.00" });
ok(sent.length === 1, "repeat error does not alert again");
ok(!/\d{6,}/.test((await env.DB.prepare("SELECT msg FROM errors LIMIT 1").first()).msg), "long numbers masked");

// --- panel gating
const pathless = await call("/admin");
ok(pathless.status === 404 && /Page not found/.test(await pathless.text()), "random path is 404");
ok((await call(base + "/api/stats")).status === 404, "API without cookie is 404");
ok((await call(base)).status === 308, "bare path redirects to the trailing slash");
const lock = await call(base + "/");
ok(lock.status === 200 && /Access key/.test(await lock.text()), "panel shows lock without cookie");
let bad = await call(base + "/login", { method: "POST", body: new URLSearchParams({ key: "nope" }) });
ok(bad.status === 401 && /not right/.test(await bad.text()), "wrong key refused");
let good = await call(base + "/login", { method: "POST", body: new URLSearchParams({ key: env.ACCESS_KEY }) });
ok(good.status === 303, "right key redirects");
const setc = good.headers.get("set-cookie");
ok(/HttpOnly/.test(setc) && /Secure/.test(setc) && /SameSite=Strict/.test(setc), "cookie flags set");
ok(!setc.includes(env.ACCESS_KEY), "cookie does not contain the key");
const cookie = setc.split(";")[0];
const h = { headers: { cookie } };
const panel = await call(base + "/", h);
ok(/Stats/.test(await panel.text()), "panel served with cookie");

// --- API
const st = await (await call(base + "/api/stats?r=14", h)).json();
ok(st.ex.length === 14 && sum(st.ex) === 3, "stats: 3 executions in range " + sum(st.ex));
ok(st.uniq === 2 && st.active === 2, "stats: unique/active");
ok(sum(st.nw) === 2, "stats: 2 new players");
ok(st.bk.game.length === 2 && st.bk.cc.length === 2, "stats: breakdowns");
ok(st.feats[0].k && st.feats.length >= 2, "stats: features");
ok(st.errors.length === 1 && st.errors[0].c === 2 && st.errors[0].status === "New", "stats: grouped errors");
ok(st.load.some((v) => v != null), "stats: load series");
const st1 = await (await call(base + "/api/stats?r=1", h)).json();
ok(st1.ex.length === 24 && sum(st1.ex) === 3, "stats: 24h hourly");
const pl = await (await call(base + "/api/players?lim=8&sort=runs", h)).json();
ok(pl.total === 2 && pl.rows[0].name === "alpha" && pl.rows[0].spark.length === 14, "players list");
ok(pl.rows[0].fav, "favorite feature present");
ok((await (await call(base + "/api/players?f=mobile", h)).json()).rows.length === 1, "mobile filter");
ok((await (await call(base + "/api/players?q=bet", h)).json()).rows[0].name === "beta", "search");
ok((await (await call(base + "/api/players?q=%25", h)).json()).total === 2, "wildcard characters neutralised");
const one = await (await call(base + "/api/player?id=111", h)).json();
ok(one.sessions === 2 && one.feats.length >= 2 && one.recent.length === 2, "player detail");
ok((await call(base + "/api/player?id=999", h)).status === 404, "unknown player 404");
ok((await (await call(base + "/api/alerts", { method: "POST", ...h, body: JSON.stringify({ key: "alert_slow", on: true }) })).json()).alert_slow === 1, "alert toggle saved");

// --- scheduled
sent.length = 0;
await worker.scheduled({ scheduledTime: Date.UTC(2026, 11, 20, 6, 0) }, env);
ok(sent.length === 1 && /Daily summary: 3 executions, 2 new players/.test(sent[0].body.content), "daily summary: " + (sent[0] && sent[0].body.content));

// --- logout clears cookie
const out = await call(base + "/logout", h);
ok(/Max-Age=0/.test(out.headers.get("set-cookie")), "logout clears cookie");

console.log(pass + " checks passed");
function sum(a) { return a.reduce((x, y) => x + y, 0); }
