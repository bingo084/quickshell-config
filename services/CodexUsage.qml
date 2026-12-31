import QtQuick
import QtQuick.LocalStorage
import Quickshell
import Quickshell.Io
import "QuotaHistory.mjs" as History
import qs.services

QtObject {
    id: root
    required property string owner
    required property string plan
    required property real weeklyReset
    property int revision: 0
    property var names: ({})
    property var history: ({})
    property bool syncing: false
    property bool syncFailed: false
    property bool partial: true
    property var archiveCache: null
    property string file
    readonly property var database: {
        const db = LocalStorage.openDatabaseSync("codex-activity", "1.0", "Codex activity", 10000000);
        db.transaction(tx => {
            file = tx.executeSql("PRAGMA database_list").rows.item(0).file;
            tx.executeSql("CREATE TABLE IF NOT EXISTS calls (owner TEXT, id TEXT, time INTEGER, input INTEGER, cached INTEGER, output INTEGER, PRIMARY KEY(owner, id))");
            tx.executeSql("CREATE INDEX IF NOT EXISTS calls_time ON calls(time)");
            const columns = tx.executeSql("PRAGMA table_info(calls)").rows;
            if (columns.length === 6) {
                tx.executeSql("ALTER TABLE calls ADD COLUMN thread TEXT");
                tx.executeSql("ALTER TABLE calls ADD COLUMN model TEXT");
            }
            tx.executeSql("CREATE TABLE IF NOT EXISTS compactions (owner TEXT, thread TEXT, time INTEGER, PRIMARY KEY(owner,time,thread))");
        });
        return db;
    }

    onOwnerChanged: {
        names = {};
        if (history.owner)
            history = {};
        archiveCache = null;
        partial = true;
        Qt.callLater(sync);
    }
    onWeeklyResetChanged: {
        if (!archiveCache)
            Qt.callLater(sync);
    }

    readonly property Timer poll: Timer {
        interval: 300000
        repeat: true
        running: !!root.owner
        onTriggered: root.sync()
    }

    function sync() {
        if (syncing || !owner || !weeklyReset || !database || !file)
            return;
        const account = owner;
        syncing = true;
        const request = JSON.stringify({ file, owner, plan, reset: weeklyReset });
        CommandService.run(["python", Quickshell.shellPath("scripts/codex-usage.py")], [0], request).then(result => {
            if (account !== owner)
                return;
            const data = JSON.parse(result.stdout);
            const refreshAll = !archiveCache || syncFailed;
            syncFailed = false;
            const keys = Object.keys(data.names);
            if (keys.length !== Object.keys(names).length || keys.some(key => names[key] !== data.names[key]))
                names = data.names;
            partial = data.partial;
            if (refreshAll || data.readingsChanged)
                archiveCache = {};
            if (refreshAll || data.usageChanged)
                revision++;
        }).catch(error => {
            // Earlier log transactions may already have committed.
            syncFailed = true;
            partial = true;
            console.warn("Codex usage sync failed:", error);
        }).then(() => {
            syncing = false;
            if (account !== owner)
                Qt.callLater(sync);
        });
    }

    readonly property FileView historyFile: FileView {
        path: Quickshell.statePath("codex-usage.json")
        blockLoading: true
        printErrors: false
        onSaveFailed: error => console.warn("Could not save Codex usage:", FileViewError.toString(error))
    }

    function recordQuota(rateLimits) {
        if (!rateLimits || !owner)
            return;
        let previous = history;
        if (!previous.owner) {
            try {
                previous = JSON.parse(historyFile.text() || "{}");
            } catch (error) {
                console.warn("Could not read Codex usage:", error);
            }
        }
        const next = History.record(previous, owner, rateLimits, Date.now());
        if (next !== history)
            history = next;
        if (next !== previous)
            historyFile.setText(JSON.stringify(next));
    }

    // Keep one grouping per window. History.record replaces only changed arrays.
    function periods(minutes) {
        const live = history[minutes];
        if (!owner || !archiveCache || !minutes)
            return History.periods(live ?? []);
        if (!archiveCache[minutes])
            archiveCache[minutes] = { points: readings(minutes) };
        const entry = archiveCache[minutes];
        if (!entry.groups || entry.live !== live) {
            entry.live = live;
            entry.groups = History.periods(History.combine(live ?? [], entry.points));
        }
        return entry.groups;
    }

    function readings(minutes) {
        const points = [];
        database.readTransaction(tx => {
            const rows = tx.executeSql("SELECT time, remaining AS 'left', reset FROM readings WHERE owner=? AND minutes=? ORDER BY time", [owner, minutes]).rows;
            for (let i = 0; i < rows.length; ++i)
                points.push(rows.item(i));
        });
        return points;
    }

    function recordTokens(params) {
        const { last, total } = params.tokenUsage;
        if (!owner || !last.totalTokens)
            return;
        const key = Qt.md5(params.threadId + ":" + total.totalTokens);
        try {
            let inserted = false;
            database.transaction(tx => {
                const result = tx.executeSql("INSERT OR IGNORE INTO calls (owner,id,time,input,cached,output,thread) VALUES (?, ?, ?, ?, ?, ?, ?)", [owner, key, Date.now(), last.inputTokens, last.cachedInputTokens, last.outputTokens, Qt.md5(params.threadId)]);
                inserted = result.rowsAffected > 0;
            });
            if (inserted)
                revision++;
        } catch (error) {
            partial = true;
            console.warn("Could not save Codex token usage:", error);
        }
    }

    function usage(start, end) {
        revision; // qmllint disable confusing-expression-statement
        const result = { calls: 0, input: 0, cached: 0, output: 0, peak: 0, cold: 0, compactions: 0, parallel: 0, threads: [] };
        if (!owner || !database)
            return result;
        const args = [owner, start, end];
        const titles = names;
        database.readTransaction(tx => {
            const rows = tx.executeSql(`SELECT thread, group_concat(DISTINCT model) AS models, count(*) AS calls,
                sum(input) AS input, sum(cached) AS cached, sum(output) AS output, max(input) AS peak,
                sum(input >= 10000 AND cached * 2 < input) AS cold
                FROM calls WHERE owner=? AND time>? AND time<=? GROUP BY thread ORDER BY sum(input-cached) DESC`, args).rows;
            for (let i = 0; i < rows.length; i++) {
                const row = rows.item(i);
                const title = titles[row.thread] || (row.models === "codex-auto-review" ? "Auto review" : "Session") + " · " + (row.thread ?? "unknown").slice(0, 6);
                result.threads.push(Object.assign({ title }, row));
                for (const field of ["input", "output", "calls", "cached", "cold"])
                    result[field] += row[field];
                result.peak = Math.max(result.peak, row.peak);
            }
            result.compactions = tx.executeSql("SELECT count(*) AS n FROM compactions WHERE owner=? AND time>? AND time<=?", args).rows.item(0).n;
            if (rows.length > 1)
                result.parallel = tx.executeSql("SELECT max(n) AS n FROM (SELECT count(DISTINCT thread) AS n FROM calls WHERE owner=? AND time>? AND time<=? GROUP BY time / 60000)", args).rows.item(0).n;
        });
        return result;
    }
}
