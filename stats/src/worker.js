// Qustah stats Worker: receives the scripts' log events, stores them in D1 and serves the private stats panel.
//
// Routes (set in Cloudflare):
//   qustah.xyz/<LOG_PATH>       the scripts POST their events here (needs LOG_TOKEN)
//   qustah.xyz/<STATS_PATH>*    the panel (needs the ACCESS_KEY, kept in a cookie after login)
// Bindings: DB (D1). Variables: STATS_PATH, LOG_PATH. Secrets: ACCESS_KEY, LOG_TOKEN, optional DISCORD_WEBHOOK.
// No IP address is read or stored. The only location data is the country code Cloudflare puts on the request.

const DAY = 86400;
const TZ = 10800; // panel day/hour boundaries use UTC+3
const COOKIE = "qs";
const ONLINE = 600; // seconds since the last ping that still count as "online"
const POWER = 60; // runs that make a "power player"

const SCHEMA = [
    "CREATE TABLE IF NOT EXISTS players(uid INTEGER PRIMARY KEY, name TEXT, cc TEXT, plat TEXT, prem INTEGER, age INTEGER, first_seen INTEGER, last_seen INTEGER, runs INTEGER DEFAULT 0, game TEXT, exec TEXT, ver TEXT)",
    "CREATE TABLE IF NOT EXISTS sessions(sid TEXT PRIMARY KEY, uid INTEGER, ts INTEGER, last INTEGER, game TEXT, exec TEXT, ver TEXT, plat TEXT, cc TEXT, load REAL)",
    "CREATE INDEX IF NOT EXISTS sessions_ts ON sessions(ts)",
    "CREATE INDEX IF NOT EXISTS sessions_uid ON sessions(uid, ts)",
    "CREATE TABLE IF NOT EXISTS feats(sid TEXT, feat TEXT, PRIMARY KEY(sid, feat)) WITHOUT ROWID",
    "CREATE TABLE IF NOT EXISTS errors(id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER, h TEXT, msg TEXT, w TEXT, ver TEXT, uid INTEGER)",
    "CREATE INDEX IF NOT EXISTS errors_ts ON errors(ts)",
    "CREATE INDEX IF NOT EXISTS errors_h ON errors(h, ts)",
    "CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY, v TEXT)",
];
const ALERTS = { alert_error: 1, alert_spike: 1, alert_slow: 0, alert_daily: 1 };

let ready = null;
function ensureSchema(env) {
    if (!ready) ready = env.DB.batch(SCHEMA.map((sql) => env.DB.prepare(sql))).catch((e) => ((ready = null), Promise.reject(e)));
    return ready;
}

const now = () => Math.floor(Date.now() / 1000);
const clean = (value, max) => String(value == null ? "" : value).replace(/[\u0000-\u001f]/g, " ").slice(0, max);
const tag = (value) => clean(value, 40).toLowerCase().replace(/[^a-z0-9 _.\-]/g, "");
const json = (data, status = 200) =>
    new Response(JSON.stringify(data), {
        status,
        headers: { "content-type": "application/json", "cache-control": "no-store", "x-robots-tag": "noindex" },
    });
const html = (body, status = 200, headers = {}) =>
    new Response(body, {
        status,
        headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "x-robots-tag": "noindex", ...headers },
    });
const notFound = () => html(PAGE_404, 404);

// ---------------------------------------------------------------- auth

const enc = new TextEncoder();
async function hmac(secret, text) {
    const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(text)));
    return btoa(String.fromCharCode(...sig)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function same(a, b) {
    a = String(a);
    b = String(b);
    let diff = a.length ^ b.length;
    for (let i = 0; i < Math.max(a.length, b.length); i++) diff |= (a.charCodeAt(i) || 0) ^ (b.charCodeAt(i) || 0);
    return diff === 0;
}
const cookieOf = (request) => (request.headers.get("cookie") || "").split(/;\s*/).find((c) => c.startsWith(COOKIE + "="));
async function authed(request, env) {
    const c = cookieOf(request);
    if (!c || !env.ACCESS_KEY) return false;
    return same(c.slice(COOKIE.length + 1), await hmac(env.ACCESS_KEY, "qustah-stats-v1"));
}

// ---------------------------------------------------------------- Discord alerts

async function settingsOf(env) {
    const rows = (await env.DB.prepare("SELECT k, v FROM settings").all()).results || [];
    const out = { ...ALERTS };
    for (const r of rows) if (r.k in out) out[r.k] = Number(r.v) ? 1 : 0;
    return out;
}
async function alertOwner(env, text) {
    if (!env.DISCORD_WEBHOOK) return;
    await fetch(env.DISCORD_WEBHOOK, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ username: "Qustah stats", content: text.slice(0, 1800) }),
    }).catch(() => {});
}

// ---------------------------------------------------------------- ingest

async function ingest(request, env, ctx) {
    if (!env.LOG_TOKEN) return json({ ok: false }, 503);
    let body;
    try {
        const text = await request.text();
        if (text.length > 4096) return json({ ok: false }, 413);
        body = JSON.parse(text);
    } catch (e) {
        return json({ ok: false }, 400);
    }
    if (!body || typeof body !== "object" || !same(body.k || "", env.LOG_TOKEN)) return json({ ok: false }, 401);
    await ensureSchema(env);

    const t = now();
    const uid = Math.floor(Number(body.uid));
    const sid = clean(body.sid, 40).replace(/[^A-Za-z0-9_-]/g, "");
    if (!(uid > 0 && uid < 1e13) || sid.length < 6) return json({ ok: false }, 400);
    const cc = clean(request.cf && request.cf.country, 2).toUpperCase() || "XX";
    const ver = clean(body.ver, 16);

    if (body.t === "start") {
        const game = tag(body.game) || "unknown";
        const recent = await env.DB.prepare("SELECT MAX(ts) AS m FROM sessions WHERE uid = ?").bind(uid).first();
        if (recent && recent.m && t - recent.m < 10) return json({ ok: true, skipped: true });
        const plat = ["pc", "mobile", "console"].includes(tag(body.plat)) ? tag(body.plat) : "pc";
        const load = Math.min(120, Math.max(0, Number(body.load) || 0)) || null;
        const exec = clean(body.exec, 24) || "Unknown";
        const made = await env.DB.prepare("INSERT OR IGNORE INTO sessions(sid, uid, ts, last, game, exec, ver, plat, cc, load) VALUES(?,?,?,?,?,?,?,?,?,?)")
            .bind(sid, uid, t, t, game, exec, ver, plat, cc, load)
            .run();
        if (made.meta && made.meta.changes) {
            await env.DB.prepare(
                "INSERT INTO players(uid, name, cc, plat, prem, age, first_seen, last_seen, runs, game, exec, ver) VALUES(?,?,?,?,?,?,?,?,1,?,?,?) " +
                    "ON CONFLICT(uid) DO UPDATE SET name=excluded.name, cc=excluded.cc, plat=excluded.plat, prem=excluded.prem, age=excluded.age, " +
                    "last_seen=excluded.last_seen, runs=runs+1, game=excluded.game, exec=excluded.exec, ver=excluded.ver"
            )
                .bind(uid, clean(body.name, 32), cc, plat, body.prem ? 1 : 0, Math.min(99999, Math.max(0, Math.floor(Number(body.age) || 0))), t, t, game, exec, ver)
                .run();
        }
        await addFeats(env, sid, body.feats);
        return json({ ok: true });
    }

    if (body.t === "ping") {
        await env.DB.batch([
            env.DB.prepare("UPDATE sessions SET last = ? WHERE sid = ? AND uid = ?").bind(t, sid, uid),
            env.DB.prepare("UPDATE players SET last_seen = ? WHERE uid = ?").bind(t, uid),
        ]);
        await addFeats(env, sid, body.feats);
        return json({ ok: true });
    }

    if (body.t === "error") {
        const msg = clean(body.msg, 240).replace(/\d{6,}/g, "#");
        if (!msg) return json({ ok: false }, 400);
        const where = clean(body.w, 40);
        const h = await hmac("e", msg + "|" + where);
        const known = await env.DB.prepare("SELECT COUNT(*) AS c FROM errors WHERE h = ?").bind(h.slice(0, 16)).first();
        await env.DB.prepare("INSERT INTO errors(ts, h, msg, w, ver, uid) VALUES(?,?,?,?,?,?)").bind(t, h.slice(0, 16), msg, where, ver, uid).run();
        ctx.waitUntil(errorAlerts(env, h.slice(0, 16), msg, where, ver, known ? known.c : 0));
        return json({ ok: true });
    }
    return json({ ok: false }, 400);
}

async function addFeats(env, sid, feats) {
    if (!Array.isArray(feats) || !feats.length) return;
    const names = [...new Set(feats.map(tag).filter(Boolean))].slice(0, 24);
    if (names.length) await env.DB.batch(names.map((f) => env.DB.prepare("INSERT OR IGNORE INTO feats(sid, feat) VALUES(?,?)").bind(sid, f)));
}

async function errorAlerts(env, h, msg, where, ver, before) {
    const set = await settingsOf(env);
    if (before === 0 && set.alert_error) await alertOwner(env, `New error: \`${msg}\` (${where || "?"}, ${ver || "?"})`);
    if (set.alert_spike) {
        const hour = await env.DB.prepare("SELECT COUNT(*) AS c FROM errors WHERE h = ? AND ts >= ?").bind(h, now() - 3600).first();
        if (hour && hour.c === 25) await alertOwner(env, `Error spike: \`${msg}\` happened 25 times in the last hour.`);
    }
}

// ---------------------------------------------------------------- panel API

// Bucket index of a timestamp column. The numbers are inlined so SQLite does integer (not float) division.
const B = (col, off, step) => `CAST((${col} + ${Number(off) | 0}) / ${Number(step) | 0} AS INTEGER)`;
const buckets = (r) => (r === 1 ? { step: 3600, n: 24, off: 0 } : { step: DAY, n: r, off: TZ });
function series(rows, bnow, n) {
    const out = new Array(n).fill(0);
    for (const row of rows) {
        const i = n - 1 - (bnow - row.b);
        if (i >= 0 && i < n) out[i] = row.c;
    }
    return out;
}

async function stats(env, url) {
    const r = [1, 7, 14, 30].includes(Number(url.searchParams.get("r"))) ? Number(url.searchParams.get("r")) : 14;
    const t = now();
    const { step, n, off } = buckets(r);
    const bnow = Math.floor((t + off) / step);
    const from = (bnow - 2 * n + 1) * step - off; // two windows: previous then current
    const mid = (bnow - n + 1) * step - off;
    const db = env.DB;
    const q = (sql, ...a) => db.prepare(sql).bind(...a);
    const [ex, nw, uq, act, game, plat, exec, cc, ver, prem, feats, hours, errs, load] = await db.batch([
        q(`SELECT ${B('ts', off, step)} AS b, COUNT(*) AS c FROM sessions WHERE ts >= ? GROUP BY b`, from),
        q(`SELECT ${B('first_seen', off, step)} AS b, COUNT(*) AS c FROM players WHERE first_seen >= ? GROUP BY b`, from),
        q(`SELECT SUM(ts >= ?) AS cur, COUNT(DISTINCT CASE WHEN ts < ? THEN uid END) AS prev, COUNT(DISTINCT CASE WHEN ts >= ? THEN uid END) AS cur2 FROM sessions WHERE ts >= ?`, mid, mid, mid, from),
        q(`SELECT COUNT(*) AS c FROM players WHERE last_seen >= ?`, t - ONLINE),
        ...["game", "plat", "exec", "cc", "ver"].map((col) => q(`SELECT ${col} AS k, COUNT(*) AS c FROM sessions WHERE ts >= ? GROUP BY ${col} ORDER BY c DESC LIMIT 8`, mid)),
        q(`SELECT p.prem AS k, COUNT(DISTINCT s.uid) AS c FROM sessions s JOIN players p ON p.uid = s.uid WHERE s.ts >= ? GROUP BY p.prem`, mid),
        q(`SELECT f.feat AS k, COUNT(*) AS c FROM feats f JOIN sessions s ON s.sid = f.sid WHERE s.ts >= ? GROUP BY f.feat ORDER BY c DESC LIMIT 8`, mid),
        q(`SELECT ${B('ts', TZ, 3600)} % 24 AS h, COUNT(*) AS c FROM sessions WHERE ts >= ? GROUP BY h`, t - Math.max(r, 7) * DAY),
        q(
            `SELECT e.msg, e.w, e.ver, COUNT(*) AS c, MAX(e.ts) AS last, (SELECT MIN(x.ts) FROM errors x WHERE x.h = e.h) AS first FROM errors e WHERE e.ts >= ? GROUP BY e.h ORDER BY last DESC LIMIT 20`,
            mid
        ),
        q(`SELECT ${B('ts', off, step)} AS b, AVG(load) AS v FROM sessions WHERE ts >= ? AND load > 0 GROUP BY b`, mid),
    ]);
    const rows = (x) => x.results || [];
    const split = (rowsIn, bn) => {
        const all = series(rowsIn, bnow, 2 * n);
        return [all.slice(n), all.slice(0, n)];
    };
    const [exCur, exPrev] = split(rows(ex));
    const [nwCur, nwPrev] = split(rows(nw));
    const u = rows(uq)[0] || {};
    // retention: players old enough to have had a chance to come back, and the share that did
    const ret = [];
    for (const d of [1, 7, 30]) {
        const row = await db
            .prepare(
                `SELECT COUNT(*) AS total, SUM(EXISTS(SELECT 1 FROM sessions s WHERE s.uid = p.uid AND s.ts >= p.first_seen + ?)) AS back FROM players p WHERE p.first_seen <= ? AND p.first_seen >= ?`
            )
            .bind(d * DAY, t - d * DAY, t - 90 * DAY)
            .first();
        ret.push(row && row.total >= 5 ? Math.round(((row.back || 0) / row.total) * 100) : null);
    }
    const hrs = new Array(24).fill(0);
    for (const h of rows(hours)) hrs[h.h] = h.c;
    const loadSeries = new Array(n).fill(null);
    for (const l of rows(load)) {
        const i = n - 1 - (bnow - l.b);
        if (i >= 0 && i < n) loadSeries[i] = Math.round(l.v * 10) / 10;
    }
    return {
        now: t, r, step, off, n, bnow,
        ex: exCur, pex: exPrev, nw: nwCur, pnw: nwPrev,
        uniq: u.cur2 || 0, puniq: u.prev || 0,
        active: (rows(act)[0] || {}).c || 0,
        bk: { game: rows(game), plat: rows(plat), exec: rows(exec), cc: rows(cc), ver: rows(ver) },
        prem: rows(prem),
        feats: rows(feats),
        hours: hrs,
        ret,
        errors: rows(errs).map((e) => ({ msg: e.msg, w: e.w, ver: e.ver, c: e.c, last: e.last, status: t - e.first < DAY ? "New" : t - e.last < DAY ? "Watching" : "Quiet" })),
        load: loadSeries,
    };
}

const SORTS = { seen: "last_seen DESC", runs: "runs DESC, last_seen DESC", new: "first_seen DESC" };
async function players(env, url) {
    const t = now();
    const p = url.searchParams;
    const where = [];
    const args = [];
    const q = clean(p.get("q"), 32).toLowerCase();
    if (q) (where.push("LOWER(name) LIKE ?"), args.push("%" + q.replace(/[%_]/g, "") + "%"));
    const f = p.get("f");
    if (f === "online") (where.push("last_seen >= ?"), args.push(t - ONLINE));
    if (f === "new") (where.push("first_seen >= ?"), args.push(t - DAY));
    if (f === "prem") where.push("prem = 1");
    if (f === "mobile") where.push("plat = 'mobile'");
    const lim = Math.min(50, Math.max(1, Number(p.get("lim")) || 8));
    const off = Math.max(0, Number(p.get("off")) || 0);
    const order = SORTS[p.get("sort")] || SORTS.seen;
    const clause = where.length ? "WHERE " + where.join(" AND ") : "";
    const db = env.DB;
    const [list, count, totals] = await db.batch([
        db.prepare(`SELECT uid, name, cc, plat, prem, first_seen, last_seen, runs, game, exec, ver FROM players ${clause} ORDER BY ${order} LIMIT ? OFFSET ?`).bind(...args, lim + 1, off),
        db.prepare(`SELECT COUNT(*) AS c FROM players ${clause}`).bind(...args),
        db.prepare(`SELECT COUNT(*) AS total, SUM(last_seen >= ?) AS online, SUM(first_seen >= ?) AS fresh, SUM(runs >= ?) AS power, SUM(prem) AS prem FROM players`).bind(t - ONLINE, t - DAY, POWER),
    ]);
    const all = list.results || [];
    const rowsOut = all.slice(0, lim);
    const ids = rowsOut.map((r) => r.uid);
    let fav = {};
    let spark = {};
    if (ids.length) {
        const marks = ids.map(() => "?").join(",");
        const bnow = Math.floor((t + TZ) / DAY);
        const [fv, sp] = await db.batch([
            db.prepare(`SELECT s.uid, f.feat, COUNT(*) AS c FROM feats f JOIN sessions s ON s.sid = f.sid WHERE s.uid IN (${marks}) GROUP BY s.uid, f.feat`).bind(...ids),
            db.prepare(`SELECT uid, ${B('ts', TZ, DAY)} AS b, COUNT(*) AS c FROM sessions WHERE uid IN (${marks}) AND ts >= ? GROUP BY uid, b`).bind(...ids, t - 15 * DAY),
        ]);
        for (const r of fv.results || []) if (!fav[r.uid] || r.c > fav[r.uid][1]) fav[r.uid] = [r.feat, r.c];
        for (const r of sp.results || []) {
            const i = 13 - (bnow - r.b);
            if (i >= 0 && i < 14) (spark[r.uid] = spark[r.uid] || new Array(14).fill(0))[i] = r.c;
        }
    }
    const tt = (totals.results || [])[0] || {};
    return {
        now: t,
        total: tt.total || 0, online: tt.online || 0, fresh: tt.fresh || 0, power: tt.power || 0,
        premPct: tt.total ? Math.round(((tt.prem || 0) / tt.total) * 100) : 0,
        matches: ((count.results || [])[0] || {}).c || 0,
        more: all.length > lim,
        rows: rowsOut.map((r) => ({ ...r, fav: fav[r.uid] ? fav[r.uid][0] : null, spark: spark[r.uid] || new Array(14).fill(0) })),
    };
}

async function player(env, url) {
    const uid = Math.floor(Number(url.searchParams.get("id")));
    if (!(uid > 0)) return null;
    const t = now();
    const db = env.DB;
    const me = await db.prepare("SELECT * FROM players WHERE uid = ?").bind(uid).first();
    if (!me) return null;
    const bnow = Math.floor((t + TZ) / DAY);
    const [agg, feats, days, recent, errs, dayList] = await db.batch([
        db.prepare("SELECT COUNT(*) AS n, AVG(CASE WHEN last > ts THEN last - ts END) AS avg, SUM(CASE WHEN last > ts THEN last - ts ELSE 0 END) AS secs FROM sessions WHERE uid = ?").bind(uid),
        db.prepare("SELECT f.feat AS k, COUNT(*) AS c FROM feats f JOIN sessions s ON s.sid = f.sid WHERE s.uid = ? GROUP BY f.feat ORDER BY c DESC LIMIT 12").bind(uid),
        db.prepare(`SELECT ${B('ts', TZ, DAY)} AS b, COUNT(*) AS c FROM sessions WHERE uid = ? AND ts >= ? GROUP BY b`).bind(uid, t - 15 * DAY),
        db.prepare("SELECT sid, ts, last, game FROM sessions WHERE uid = ? ORDER BY ts DESC LIMIT 5").bind(uid),
        db.prepare("SELECT msg, COUNT(*) AS c FROM errors WHERE uid = ? GROUP BY h ORDER BY MAX(ts) DESC LIMIT 5").bind(uid),
        db.prepare(`SELECT DISTINCT ${B('ts', TZ, DAY)} AS b FROM sessions WHERE uid = ? ORDER BY b`).bind(uid),
    ]);
    const a = (agg.results || [])[0] || {};
    const sess = recent.results || [];
    let recentFeats = {};
    if (sess.length) {
        const marks = sess.map(() => "?").join(",");
        const fr = await db.prepare(`SELECT sid, feat FROM feats WHERE sid IN (${marks})`).bind(...sess.map((s) => s.sid)).all();
        for (const r of fr.results || []) (recentFeats[r.sid] = recentFeats[r.sid] || []).push(r.feat);
    }
    let streak = 0;
    let run = 0;
    let prev = null;
    for (const d of dayList.results || []) {
        run = prev !== null && d.b === prev + 1 ? run + 1 : 1;
        streak = Math.max(streak, run);
        prev = d.b;
    }
    const dayArr = new Array(14).fill(0);
    for (const d of days.results || []) {
        const i = 13 - (bnow - d.b);
        if (i >= 0 && i < 14) dayArr[i] = d.c;
    }
    return {
        now: t, uid, name: me.name, cc: me.cc, plat: me.plat, prem: me.prem, age: me.age, first: me.first_seen, last: me.last_seen,
        runs: me.runs, game: me.game, exec: me.exec, ver: me.ver,
        sessions: a.n || 0, avgMin: a.avg ? Math.max(1, Math.round(a.avg / 60)) : 0, hours: Math.round(((a.secs || 0) / 3600) * 10) / 10, streak,
        feats: (feats.results || []).map((f) => [f.k, f.c]),
        days: dayArr,
        recent: sess.map((s) => ({ ts: s.ts, mins: Math.max(0, Math.round((s.last - s.ts) / 60)), game: s.game, feats: recentFeats[s.sid] || [] })),
        errors: (errs.results || []).map((e) => ({ msg: e.msg, c: e.c })),
    };
}

// ---------------------------------------------------------------- panel routes

async function panel(request, env, url, base, ctx) {
    // the pages use relative links (login, logout), so the panel always lives at <base>/
    if (url.pathname === base) return new Response(null, { status: 308, headers: { location: base + "/" } });
    const rest = url.pathname.slice(base.length);
    const ok = await authed(request, env);

    if (rest === "/login" && request.method === "POST") {
        await new Promise((r) => setTimeout(r, 500)); // slows a guessing script down
        const form = await request.formData().catch(() => null);
        const given = form ? String(form.get("key") || "") : "";
        if (env.ACCESS_KEY && given && same(await hmac(env.ACCESS_KEY, given), await hmac(env.ACCESS_KEY, env.ACCESS_KEY))) {
            const value = await hmac(env.ACCESS_KEY, "qustah-stats-v1");
            return new Response(null, {
                status: 303,
                headers: {
                    location: base + "/",
                    "set-cookie": `${COOKIE}=${value}; Path=${base}; Max-Age=${30 * DAY}; HttpOnly; Secure; SameSite=Strict`,
                    "cache-control": "no-store",
                },
            });
        }
        return html(PAGE_LOCK.replace("<!--err-->", '<p class="err">That key is not right.</p>'), 401);
    }
    if (rest === "/logout") {
        return new Response(null, { status: 303, headers: { location: base + "/", "set-cookie": `${COOKIE}=; Path=${base}; Max-Age=0; HttpOnly; Secure; SameSite=Strict` } });
    }
    if (rest === "/") return html(ok ? PAGE_PANEL : PAGE_LOCK.replace("<!--err-->", ""));
    if (!ok) return notFound();

    await ensureSchema(env);
    if (rest === "/api/stats") return json(await stats(env, url));
    if (rest === "/api/players") return json(await players(env, url));
    if (rest === "/api/player") {
        const data = await player(env, url);
        return data ? json(data) : json({ error: "not found" }, 404);
    }
    if (rest === "/api/alerts") {
        if (request.method === "POST") {
            const body = await request.json().catch(() => ({}));
            if (body.key in ALERTS) await env.DB.prepare("INSERT INTO settings(k, v) VALUES(?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v").bind(body.key, body.on ? "1" : "0").run();
        }
        return json({ ...(await settingsOf(env)), webhook: Boolean(env.DISCORD_WEBHOOK) });
    }
    return notFound();
}

// ---------------------------------------------------------------- scheduled (hourly)

async function scheduled(event, env) {
    await ensureSchema(env);
    const t = now();
    const set = await settingsOf(env);
    const hour = new Date(event.scheduledTime || Date.now()).getUTCHours();
    if (set.alert_slow) {
        const row = await env.DB.prepare("SELECT AVG(load) AS v, COUNT(*) AS n FROM sessions WHERE ts >= ? AND load > 0").bind(t - 3600).first();
        if (row && row.n >= 5 && row.v > 5) await alertOwner(env, `Slow hub: the average load time over the last hour was ${row.v.toFixed(1)} s.`);
    }
    if (hour === 6) {
        // 09:00 in Turkey
        if (set.alert_daily) {
            const [ex, nw, top] = await env.DB.batch([
                env.DB.prepare("SELECT COUNT(*) AS c FROM sessions WHERE ts >= ?").bind(t - DAY),
                env.DB.prepare("SELECT COUNT(*) AS c FROM players WHERE first_seen >= ?").bind(t - DAY),
                env.DB.prepare("SELECT msg, COUNT(*) AS c FROM errors WHERE ts >= ? GROUP BY h ORDER BY c DESC LIMIT 1").bind(t - DAY),
            ]);
            const e = (top.results || [])[0];
            await alertOwner(env, `Daily summary: ${(ex.results[0] || {}).c || 0} executions, ${(nw.results[0] || {}).c || 0} new players.` + (e ? ` Top error: \`${e.msg}\` (${e.c}x).` : " No errors."));
        }
        await env.DB.batch([
            env.DB.prepare("DELETE FROM feats WHERE sid IN (SELECT sid FROM sessions WHERE ts < ?)").bind(t - 90 * DAY),
            env.DB.prepare("DELETE FROM sessions WHERE ts < ?").bind(t - 90 * DAY),
            env.DB.prepare("DELETE FROM errors WHERE ts < ?").bind(t - 30 * DAY),
        ]);
    }
}

export default {
    async fetch(request, env, ctx) {
        try {
            const url = new URL(request.url);
            const strip = (v) => String(v || "").replace(/^\/+|\/+$/g, "");
            const logPath = strip(env.LOG_PATH);
            if (logPath.length >= 16 && url.pathname === "/" + logPath && request.method === "POST") return await ingest(request, env, ctx);
            const path = strip(env.STATS_PATH);
            if (path.length >= 16) {
                const base = "/" + path;
                if (url.pathname === base || url.pathname.startsWith(base + "/")) return await panel(request, env, url, base, ctx);
            }
            return notFound();
        } catch (e) {
            return json({ ok: false }, 500);
        }
    },
    scheduled,
};

// @@PAGES@@
