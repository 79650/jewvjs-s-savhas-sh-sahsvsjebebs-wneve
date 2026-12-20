(function () {
    "use strict";
    var $ = function (s) {
        return document.querySelector(s);
    };
    var BASE = location.pathname.replace(/\/+$/, "");
    var MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    var COUNTRY = new Intl.DisplayNames(["en"], { type: "region" });
    // Friendly names for the feature flags the scripts report. Unknown flags are shown as sent.
    var FEATS = @@FEATS@@;
    var BK_TITLES = { Game: "game", Platform: "plat", Executor: "exec", Country: "cc", Version: "ver" };
    var GAMES = { shindo: "Shindo Life", minigames: "Minigames" };
    var PLATS = { pc: "PC", mobile: "Mobile", console: "Console" };
    var COLORS = ["#3ecf8e", "#c9cbd0", "#8d9097", "#5c5f66", "#3d3f44", "#2c2e32", "#24262b", "#1c1d20"];

    var R = 14,
        metric = "ex",
        bkey = "Game",
        tab = "ov",
        data = null;
    var query = "",
        filt = "all",
        sortBy = "seen",
        shown = 8;

    function esc(v) {
        return String(v == null ? "" : v).replace(/[&<>"']/g, function (c) {
            return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
        });
    }
    function fmt(n) {
        return Math.round(n).toLocaleString("en-US");
    }
    function sum(a) {
        return a.reduce(function (x, y) {
            return x + y;
        }, 0);
    }
    function feat(k) {
        return FEATS[k] || k;
    }
    function ccName(c) {
        try {
            return c && c !== "XX" ? COUNTRY.of(c) : "Unknown";
        } catch (e) {
            return c;
        }
    }
    function ago(ts, now) {
        var s = Math.max(0, now - ts);
        if (s < 60) return "just now";
        var m = Math.floor(s / 60);
        if (m < 60) return m + "m ago";
        var h = Math.floor(m / 60);
        return h < 24 ? h + "h ago" : Math.floor(h / 24) + "d ago";
    }
    function dstr(ts) {
        var d = new Date((ts + 10800) * 1000);
        return MON[d.getUTCMonth()] + " " + d.getUTCDate();
    }
    function api(path, opt) {
        return fetch(BASE + "/api/" + path, opt).then(function (r) {
            if (r.status === 404 || r.status === 401) {
                location.reload();
                throw new Error("signed out");
            }
            return r.json();
        });
    }

    /* ---------- charts ---------- */
    function labelsOf(d) {
        var out = [];
        for (var k = 0; k < d.n; k++) {
            var b = d.bnow - (d.n - 1 - k);
            out.push(d.r === 1 ? ("0" + (b % 24)).slice(-2) + ":00" : (function (t) {
                var x = new Date(t * 1000);
                return MON[x.getUTCMonth()] + " " + x.getUTCDate();
            })(b * d.step));
        }
        return out;
    }
    function chart(host, vals, labels, color, id, valFmt, h) {
        h = h || 170;
        var real = vals.filter(function (v) {
            return v != null;
        });
        if (!real.length) {
            host.innerHTML = '<div class="nodata">No data yet.</div>';
            host.onmousemove = host.onmouseleave = null;
            return;
        }
        var vv = vals.map(function (v) {
            return v == null ? 0 : v;
        });
        var mx = Math.max.apply(null, vv),
            mn = Math.min.apply(null, vv),
            rg = mx - mn || 1,
            pad = 10,
            n = vv.length,
            W = 640,
            st = n > 1 ? W / (n - 1) : W,
            xy = [];
        if (mx === mn) (mn = 0), (rg = mx || 1);
        for (var k = 0; k < n; k++) xy.push([k * st, pad + (h - 2 * pad) * (1 - (vv[k] - mn) / rg)]);
        var d = "M" + xy.map(function (p) {
            return p[0].toFixed(0) + "," + p[1].toFixed(0);
        }).join(" L");
        var big = h > 100;
        host.innerHTML =
            '<svg viewBox="0 0 640 ' + h + '" preserveAspectRatio="none" aria-hidden="true"><defs><linearGradient id="' + id + '" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + color + '" stop-opacity=".26"/><stop offset="1" stop-color="' + color + '" stop-opacity="0"/></linearGradient></defs>' +
            (big ? '<line class="gl" x1="0" y1="' + h * 0.15 + '" x2="640" y2="' + h * 0.15 + '"/><line class="gl" x1="0" y1="' + h * 0.5 + '" x2="640" y2="' + h * 0.5 + '"/><line class="gl" x1="0" y1="' + h * 0.85 + '" x2="640" y2="' + h * 0.85 + '"/>' : "") +
            '<path d="' + d + " L640," + h + " L0," + h + ' Z" fill="url(#' + id + ')"/><path d="' + d + '" fill="none" stroke="' + color + '" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>' +
            '<div class="hv"><div class="ln"></div><div class="pt" style="background:' + color + '"></div><div class="tt"></div></div>';
        var hv = host.querySelector(".hv"),
            ln = hv.querySelector(".ln"),
            pt = hv.querySelector(".pt"),
            tt = hv.querySelector(".tt");
        host.onmousemove = function (e) {
            var r = host.getBoundingClientRect(),
                f = Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)),
                idx = Math.round(f * (n - 1)),
                x = n > 1 ? (idx / (n - 1)) * 100 : 50,
                y = (xy[idx][1] / h) * 100;
            ln.style.left = x + "%";
            pt.style.left = x + "%";
            pt.style.top = y + "%";
            tt.style.left = Math.min(88, Math.max(12, x)) + "%";
            tt.innerHTML = "<b>" + esc(vals[idx] == null ? "–" : valFmt(vals[idx])) + "</b>" + esc(labels[idx]);
            hv.classList.add("on");
        };
        host.onmouseleave = function () {
            hv.classList.remove("on");
        };
    }
    function axis(el, labels) {
        var n = labels.length,
            out = [];
        for (var k = 0; k < 5; k++) out.push("<span>" + esc(labels[Math.round((k * (n - 1)) / 4)]) + "</span>");
        el.innerHTML = out.join("");
    }
    function bars(id, rows) {
        // rows: [label, width 0-100, value text]
        $(id).innerHTML = rows.length
            ? rows
                  .map(function (r) {
                      return '<div class="r"><span>' + esc(r[0]) + '</span><span class="bar"><i style="width:' + r[1] + '%"></i></span><span class="p">' + esc(r[2]) + "</span></div>";
                  })
                  .join("")
            : '<div class="nodata">No data yet.</div>';
    }
    function delta(el, c, p) {
        if (!p) {
            el.className = "d";
            el.textContent = "no earlier data";
            return;
        }
        var pc = ((c - p) / p) * 100,
            up = pc >= 0;
        el.className = "d " + (up ? "up" : "dn");
        el.textContent = (up ? "▲ " : "▼ ") + Math.abs(Math.round(pc)) + "% vs previous " + (R === 1 ? "24h" : R + "d");
    }

    /* ---------- overview ---------- */
    function nice(key, v) {
        if (key === "Game") return GAMES[v] || v;
        if (key === "Platform") return PLATS[v] || v;
        if (key === "Country") return ccName(v);
        return v;
    }
    function renderOv(anim) {
        var d = data;
        if (!d) return;
        var tEx = sum(d.ex),
            tNw = sum(d.nw);
        $("#kAct").textContent = fmt(d.active);
        $("#kEx").textContent = fmt(tEx);
        $("#kUn").textContent = fmt(d.uniq);
        $("#kNw").textContent = fmt(tNw);
        delta($("#dEx"), tEx, sum(d.pex));
        delta($("#dUn"), d.uniq, d.puniq);
        delta($("#dNw"), tNw, sum(d.pnw));
        [].forEach.call(document.querySelectorAll(".rl"), function (e) {
            e.textContent = R === 1 ? "last 24 hours" : "last " + R + " days";
        });
        var isEx = metric === "ex",
            labels = labelsOf(d);
        chart($("#c1"), isEx ? d.ex : d.nw, labels, isEx ? "#3ecf8e" : "#c9cbd0", "g1", function (v) {
            return fmt(v) + (isEx ? " runs" : " new players");
        });
        axis($("#a1"), labels);
        var mxh = Math.max.apply(null, d.hours) || 1;
        var order = d.hours
            .map(function (v, k) {
                return [v, k];
            })
            .sort(function (a, b) {
                return b[0] - a[0];
            });
        var top = order.slice(0, 2).map(function (x) {
            return x[1];
        });
        $("#hrs").innerHTML = d.hours
            .map(function (v, k) {
                return '<i style="height:' + Math.max(3, Math.round((v / mxh) * 100)) + '%" class="' + (top.indexOf(k) > -1 && v ? "pk" : "") + '" title="' + ("0" + k).slice(-2) + ':00"></i>';
            })
            .join("");
        if (order[0][0]) {
            var a = Math.min(top[0], top[1]);
            $("#pk").textContent = "Peak " + ("0" + a).slice(-2) + ":00–" + ("0" + ((a + 2) % 24)).slice(-2) + ":00";
            $("#pkTip").textContent = "Best time to post an update: just before " + ("0" + a).slice(-2) + ":00 (UTC+3).";
        } else {
            $("#pk").textContent = "No data";
            $("#pkTip").textContent = "";
        }
        var rows = d.bk[BK_TITLES[bkey]] || [],
            tot = sum(
                rows.map(function (r) {
                    return r.c;
                })
            );
        bars(
            "#bBr",
            rows.map(function (r) {
                var p = tot ? Math.round((r.c / tot) * 100) : 0;
                return [nice(bkey, r.k), p, p + "%"];
            })
        );
        var fm = d.feats.length ? d.feats[0].c : 1;
        bars(
            "#bFeat",
            d.feats.map(function (f) {
                return [feat(f.k), Math.round((f.c / fm) * 92), fmt(f.c)];
            })
        );
        var names = ["next day", "after a week", "after a month"];
        $("#ret").innerHTML = d.ret
            .map(function (v, k) {
                return "<div><b>" + (v == null ? "–" : v + "%") + "</b><span>" + names[k] + "</span></div>";
            })
            .join("");
        $("#retTip").textContent = d.ret[0] == null ? "Needs at least 5 players that are old enough to measure." : "Of every 100 new players, " + d.ret[0] + " open the hub again the next day.";
        if (anim)
            [].forEach.call(document.querySelectorAll("#t-ov .card"), function (c) {
                c.classList.remove("fade");
                void c.offsetWidth;
                c.classList.add("fade");
            });
    }

    /* ---------- errors ---------- */
    function renderEr() {
        var d = data;
        if (!d) return;
        var labels = labelsOf(d);
        chart($("#c3"), d.load, labels, "#3ecf8e", "g3", function (v) {
            return v.toFixed(1) + " s";
        }, 110);
        axis($("#a3"), labels);
        var last = d.load.filter(function (v) {
            return v != null;
        });
        $("#ldv").textContent = last.length ? last[last.length - 1].toFixed(1) + " s" : "–";
        $("#ldp").textContent = "";
        $("#errT").innerHTML = d.errors.length
            ? d.errors
                  .map(function (e) {
                      var st = e.status === "New" ? "b" : e.status === "Watching" ? "w" : "g";
                      return "<tr><td><code>" + esc(e.msg) + "</code></td><td>" + esc(feat(e.w) || "–") + "</td><td>" + e.c + '</td><td class="mut">' + ago(e.last, d.now) + '</td><td><span class="pill ' + st + '">' + e.status + "</span></td></tr>";
                  })
                  .join("")
            : '<tr><td colspan="5" class="mut">No errors in this period.</td></tr>';
        var nw = d.errors.filter(function (e) {
            return e.status === "New";
        }).length;
        $("#errCnt").textContent = nw;
        $("#errCnt").style.display = nw ? "" : "none";
    }

    /* ---------- players ---------- */
    function hue(n) {
        var h = 2166136261;
        for (var i = 0; i < n.length; i++) {
            h ^= n.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return (h >>> 0) % 360;
    }
    function avStyle(n) {
        return "background:linear-gradient(135deg,hsl(" + hue(n) + ",55%,72%),hsl(" + ((hue(n) + 40) % 360) + ",50%,58%))";
    }
    function avHtml(n) {
        return '<span class="av" style="' + avStyle(n) + '">' + esc(n.slice(0, 2).toUpperCase()) + "</span>";
    }
    function spark(days) {
        var mx = Math.max.apply(null, days) || 1,
            n = days.length,
            pts = days
                .map(function (v, k) {
                    return ((k / (n - 1)) * 90).toFixed(1) + "," + (26 - (v / mx) * 22).toFixed(1);
                })
                .join(" ");
        return '<svg viewBox="0 0 92 28" aria-hidden="true"><polyline points="' + pts + '" fill="none" stroke="#3ecf8e" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"/></svg>';
    }
    function segOf(runs) {
        return runs >= 60 ? "Power" : runs >= 15 ? "Regular" : "Casual";
    }
    var plData = null,
        plRows = [];
    function loadPlayers(append) {
        var off = append ? plRows.length : 0;
        var qs = "q=" + encodeURIComponent(query) + "&f=" + filt + "&sort=" + sortBy + "&lim=8&off=" + off;
        return api("players?" + qs).then(function (p) {
            plData = p;
            plRows = append ? plRows.concat(p.rows) : p.rows;
            renderPlayers();
        });
    }
    function renderPlayers() {
        var p = plData;
        if (!p) return;
        $("#psOn").textContent = fmt(p.online);
        $("#psNew").textContent = fmt(p.fresh);
        $("#psPw").textContent = fmt(p.power);
        $("#psPr").textContent = p.premPct + "%";
        $("#uE").style.display = plRows.length ? "none" : "block";
        $("#uT").innerHTML = plRows
            .map(function (u) {
                var on = p.now - u.last_seen < 600,
                    fresh = p.now - u.first_seen < 86400;
                return (
                    '<div class="pr" data-u="' + u.uid + '" tabindex="0"><div class="pav">' + avHtml(u.name) + (on ? "<i></i>" : "") + "</div>" +
                    '<div class="pn"><b>' + esc(u.name) + (u.prem ? ' <span class="pill g">Premium</span>' : "") + (fresh ? ' <span class="pill n">New</span>' : "") + "</b><small>" + esc(u.cc) + " · " + esc(PLATS[u.plat] || u.plat) + " · " + esc(u.exec) + "</small></div>" +
                    '<div class="pg"><span class="pill">' + esc(GAMES[u.game] || u.game) + "</span></div>" +
                    '<div class="pf">' + esc(u.fav ? feat(u.fav) : "–") + "<small>" + segOf(u.runs) + " player</small></div>" +
                    '<div class="psp">' + spark(u.spark) + "</div>" +
                    '<div class="p1">' + u.runs + "</div>" +
                    '<div class="pseen' + (on ? " on" : "") + '">' + (on ? "Online" : ago(u.last_seen, p.now)) + "</div></div>"
                );
            })
            .join("");
        $("#pCnt").textContent = "Showing " + plRows.length + " of " + p.matches + " players";
        $("#more").style.display = p.more ? "" : "none";
    }

    /* ---------- drawer ---------- */
    var dr = $("#dr"),
        ov = $("#ov"),
        body = $("#dBody"),
        lastRow = null;
    function pill(t, c) {
        return '<span class="pill' + (c ? " " + c : "") + '">' + esc(t) + "</span>";
    }
    function dur(m) {
        return m >= 60 ? Math.floor(m / 60) + " h " + ("0" + (m % 60)).slice(-2) + " min" : m + " min";
    }
    function openDr(uid, row) {
        api("player?id=" + uid).then(function (p) {
            $("#dName").textContent = p.name;
            $("#dAv").textContent = p.name.slice(0, 2).toUpperCase();
            $("#dAv").style.cssText = avStyle(p.name);
            $("#dSub").textContent = "UserId " + p.uid + " · " + ccName(p.cc) + " · last seen " + ago(p.last, p.now);
            var mx = p.feats.length ? p.feats[0][1] : 1;
            var feats = p.feats.length
                ? p.feats
                      .map(function (f) {
                          return '<div class="r"><span>' + esc(feat(f[0])) + '</span><span class="bar"><i style="width:' + Math.round((f[1] / mx) * 100) + '%"></i></span><span class="p">' + f[1] + " <small>" + Math.round((f[1] / Math.max(1, p.sessions)) * 100) + "%</small></span></div>";
                      })
                      .join("")
                : '<p class="mut" style="margin:0;font-size:13px">No features recorded yet.</p>';
            var ses = p.recent
                .map(function (x) {
                    return '<div class="s"><div class="t">' + esc(GAMES[x.game] || x.game) + "<span>" + dstr(x.ts) + " · " + dur(x.mins) + '</span></div><div class="f">' + x.feats.map(function (f) { return pill(feat(f)); }).join("") + "</div></div>";
                })
                .join("");
            var dm = Math.max.apply(null, p.days) || 1;
            var days = p.days
                .map(function (v) {
                    return '<i class="' + (v ? "on" : "") + '" style="height:' + Math.max(4, Math.round((v / dm) * 100)) + '%"></i>';
                })
                .join("");
            var errs = p.errors.length
                ? '<div class="errs">' + p.errors.map(function (e) { return "<div><code>" + esc(e.msg) + '</code><span class="mut">' + e.c + " times</span></div>"; }).join("") + "</div>"
                : '<p class="mut" style="margin:10px 0 0;font-size:13px">No errors from this player.</p>';
            var months = Math.max(1, Math.round(p.age / 30));
            var age = p.age >= 365 ? (p.age / 365).toFixed(1) + " years" : months + (months === 1 ? " month" : " months");
            body.innerHTML =
                '<div class="chips">' + pill(segOf(p.runs) + " player", segOf(p.runs) === "Power" ? "g" : "") + pill(GAMES[p.game] || p.game) + pill(PLATS[p.plat] || p.plat) + pill(p.exec) + pill(p.ver) + (p.prem ? pill("Premium", "g") : "") + pill("Account " + age) + "</div>" +
                '<div class="sg"><div><b>' + p.runs + "</b><span>Executions</span></div><div><b>" + p.sessions + "</b><span>Sessions</span></div><div><b>" + (p.avgMin ? p.avgMin + " min" : "–") + "</b><span>Avg session</span></div><div><b>" + p.hours + " h</b><span>Total playtime</span></div><div><b>" + p.streak + " days</b><span>Longest streak</span></div><div><b>" + esc(p.feats.length ? feat(p.feats[0][0]) : "–") + "</b><span>Favorite feature</span></div></div>" +
                "<h4>Features used</h4><div class=\"bl\">" + feats + "</div><h4>Last 14 days</h4><div class=\"days\">" + days + "</div><div class=\"dl\"><span>" + dstr(p.now - 13 * 86400) + "</span><span>" + dstr(p.now - 6 * 86400) + "</span><span>" + dstr(p.now) + "</span></div>" +
                "<h4>Recent sessions</h4><div class=\"ses\">" + ses + "</div><h4>Errors</h4>" + errs +
                '<div class="priv">First seen ' + dstr(p.first) + ". No IP, location or personal details are stored for this player.</div>";
            lastRow = row;
            dr.classList.add("on");
            ov.classList.add("on");
            dr.setAttribute("aria-hidden", "false");
            body.scrollTop = 0;
            $("#dX").focus();
        });
    }
    function closeDr() {
        dr.classList.remove("on");
        ov.classList.remove("on");
        dr.setAttribute("aria-hidden", "true");
        if (lastRow && document.body.contains(lastRow)) lastRow.focus();
    }

    /* ---------- alerts ---------- */
    function loadAlerts() {
        return api("alerts").then(function (a) {
            [].forEach.call(document.querySelectorAll("#alr .sw2"), function (s) {
                var on = !!a[s.dataset.k];
                s.classList.toggle("on", on);
                s.setAttribute("aria-checked", on);
            });
            $("#whWarn").innerHTML = a.webhook ? "" : '<div class="warnbox">No Discord webhook is set, so alerts cannot be sent yet. Add the DISCORD_WEBHOOK secret to the Worker.</div>';
        });
    }
    function flip(s) {
        var on = !s.classList.contains("on");
        s.classList.toggle("on", on);
        s.setAttribute("aria-checked", on);
        api("alerts", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ key: s.dataset.k, on: on }) });
    }

    /* ---------- wiring ---------- */
    var tmr;
    function refresh(anim) {
        return api("stats?r=" + R).then(function (d) {
            data = d;
            $("#upd").textContent = "Live · updated " + new Date().toTimeString().slice(0, 5);
            renderOv(anim);
            renderEr();
        });
    }
    function show(t) {
        tab = t;
        [].forEach.call(document.querySelectorAll("#tabs button"), function (b) {
            b.classList.toggle("on", b.dataset.t === t);
        });
        ["ov", "pl", "er", "al"].forEach(function (k) {
            $("#t-" + k).hidden = k !== t;
        });
        $("#range").style.visibility = t === "ov" || t === "er" ? "visible" : "hidden";
        if (t === "ov") renderOv(true);
        if (t === "pl") loadPlayers(false);
        if (t === "al") loadAlerts();
    }
    function seg(sel, fn) {
        $(sel).addEventListener("click", function (e) {
            var b = e.target.closest("button");
            if (!b) return;
            [].forEach.call(this.children, function (c) {
                c.classList.toggle("on", c === b);
            });
            fn(b);
        });
    }
    seg("#tabs", function (b) {
        show(b.dataset.t);
    });
    seg("#metric", function (b) {
        metric = b.dataset.m;
        renderOv(false);
    });
    seg("#bk", function (b) {
        bkey = b.dataset.k;
        renderOv(false);
    });
    seg("#range", function (b) {
        R = +b.dataset.r;
        refresh(true);
    });
    seg("#fl", function (b) {
        filt = b.dataset.f;
        loadPlayers(false);
    });
    $("#q").addEventListener("input", function () {
        query = this.value.trim().toLowerCase();
        clearTimeout(tmr);
        tmr = setTimeout(function () {
            loadPlayers(false);
        }, 250);
    });
    $("#sort").addEventListener("change", function () {
        sortBy = this.value;
        loadPlayers(false);
    });
    $("#more").addEventListener("click", function () {
        loadPlayers(true);
    });
    $("#uT").addEventListener("click", function (e) {
        var r = e.target.closest(".pr");
        if (r) openDr(r.dataset.u, r);
    });
    $("#uT").addEventListener("keydown", function (e) {
        if (e.key === "Enter" || e.key === " ") {
            var r = e.target.closest(".pr");
            if (r) (e.preventDefault(), openDr(r.dataset.u, r));
        }
    });
    ov.addEventListener("click", closeDr);
    $("#dX").addEventListener("click", closeDr);
    document.addEventListener("keydown", function (e) {
        if (e.key === "Escape") closeDr();
    });
    $("#alr").addEventListener("click", function (e) {
        var s = e.target.closest(".sw2");
        if (s) flip(s);
    });
    $("#alr").addEventListener("keydown", function (e) {
        var s = e.target.closest(".sw2");
        if (s && (e.key === "Enter" || e.key === " ")) (e.preventDefault(), flip(s));
    });
    setInterval(function () {
        if (document.hidden || tab === "al") return;
        if (tab === "pl") loadPlayers(false);
        else refresh(false);
    }, 30000);
    refresh(false).then(function () {
        show("ov");
    });
})();
