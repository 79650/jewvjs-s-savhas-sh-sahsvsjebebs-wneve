// Minimal D1 stand-in on top of node:sqlite, enough for the Worker's queries.
import { DatabaseSync } from "node:sqlite";

export function makeD1() {
    const db = new DatabaseSync(":memory:");
    const stmt = (sql, args = []) => ({
        bind: (...a) => stmt(sql, a),
        run: async () => {
            const r = db.prepare(sql).run(...args);
            return { meta: { changes: Number(r.changes) } };
        },
        first: async () => db.prepare(sql).get(...args) || null,
        all: async () => ({ results: db.prepare(sql).all(...args) }),
        _exec: () => {
            const s = db.prepare(sql);
            if (/^\s*(SELECT|WITH)/i.test(sql)) return { results: s.all(...args) };
            const r = s.run(...args);
            return { results: [], meta: { changes: Number(r.changes) } };
        },
    });
    return {
        prepare: (sql) => stmt(sql),
        batch: async (list) => list.map((s) => s._exec()),
        raw: db,
    };
}
