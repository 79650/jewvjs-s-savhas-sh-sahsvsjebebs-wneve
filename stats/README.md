# Qustah stats Worker

A Cloudflare Worker + D1 database that receives usage events from the Luarmor builds (`tools/stats.lua`) and serves a
private stats panel.

    python3 stats/build.py                       builds stats/dist/worker.js (paste this into the Worker)
    node --experimental-sqlite stats/test/run.mjs   tests the built Worker against an in-memory SQLite
    node --experimental-sqlite stats/test/serve.mjs preview with sample data on http://127.0.0.1:8787/previewpathpreview1234/ (key: preview-key)

Bindings and variables (set in the Cloudflare dashboard, never in this repo):

| Name | Kind | Meaning |
| --- | --- | --- |
| `DB` | D1 binding | the database (tables are created on first use) |
| `STATS_PATH` | variable | the secret panel path, 16+ characters |
| `ACCESS_KEY` | secret | the key typed on the lock screen |
| `LOG_PATH` | variable | the secret path the scripts post to, 16+ characters (the log address is `https://qustah.xyz/<LOG_PATH>`) |
| `LOG_TOKEN` | secret | the token the scripts send with every event (same value in `tools/bundle.local.json`) |
| `DISCORD_WEBHOOK` | secret, optional | where alerts go |

Routes: `qustah.xyz/<LOG_PATH>` and `qustah.xyz/<STATS_PATH>*`. Cron triggers: `0 * * * *` (hourly: slow-hub check, and at
06:00 UTC the daily summary and cleanup of old rows).

Privacy: no IP address is read or stored; the only location is the country Cloudflare puts on the request. Players are
keyed by Roblox UserId. No chat is collected.
