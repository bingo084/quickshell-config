pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import "QuotaHistory.mjs" as History

Singleton {
    id: root
    property var rateLimits
    onRateLimitsChanged: {
        quotaReset.schedule();
        recordQuota();
    }
    property var quotaHistory: ({})
    readonly property alias activity: tokenHistory

    TokenHistory {
        id: tokenHistory
        plan: root.account?.planType ?? ""
        weeklyReset: root.rateLimits?.secondary?.resetsAt ?? 0
        owner: root.account?.email ? Qt.md5(JSON.stringify([root.account.email, root.account.planType, root.rateLimits?.limitId ?? "codex"])) : ""
    }

    property var resetCredits
    readonly property var availableResetCredits: (resetCredits?.credits ?? []).filter(credit => credit.status === "available")
    property var account
    property var provider
    property var updatedAt
    readonly property bool refreshing: Object.values(state.pending).some(request => ["config/read", "account/read", "account/rateLimits/read", "thread/loaded/list"].includes(request.method))
    readonly property bool resetting: Object.values(state.pending).some(request => request.method === "account/rateLimitResetCredit/consume")
    property var resetResult
    property string error
    property bool connected: false
    property var threads: ({})
    readonly property var waiting: connected ? waitingThreads() : []
    readonly property bool busy: connected && Object.values(threads).some(thread => thread.status.type === "active" && thread.status.activeFlags.length === 0)

    QtObject {
        id: state
        property int nextId: 0
        property var pending: ({})
        property var subscribed: ({})
        property var syncing: ({})
        property var questions: ({})
        property var restoring: ({})
        property var resetKeys: ({})
        property int quotaRequest: 0
        property bool accountReadFailed: false
    }

    FileView {
        id: historyFile
        path: Quickshell.statePath("codex-usage.json")
        blockLoading: true
        printErrors: false
        onSaveFailed: error => console.warn("Could not save Codex usage:", FileViewError.toString(error))
    }

    function recordQuota() {
        if (!rateLimits || !account?.email)
            return;
        const owner = tokenHistory.owner;
        let history = quotaHistory;
        if (!history.owner) {
            try {
                history = JSON.parse(historyFile.text() || "{}");
            } catch (error) {
                console.warn("Could not read Codex usage:", error);
            }
        }
        history = History.record(history, owner, rateLimits, Date.now());
        if (history !== quotaHistory) {
            quotaHistory = history;
            historyFile.setText(JSON.stringify(history));
        }
    }

    function request(method, params = {}) {
        const id = ++state.nextId;
        const pending = Object.assign({}, state.pending);
        pending[id] = {
            method,
            params
        };
        state.pending = pending;
        connection.write(JSON.stringify({
            id,
            method,
            params
        }) + "\n");
        return id;
    }

    function refresh(force = false) {
        if (!connected || refreshing || (!force && cooldown.running))
            return;
        cooldown.restart();
        error = "";
        request("config/read");
        request("account/read");
        request("thread/loaded/list");
    }

    function refreshUsage() {
        if (!connected || Object.values(state.pending).some(request => request.method === "account/read"))
            return;
        // A successful startup read can still return a null account.
        if (state.accountReadFailed || account == null)
            request("account/read");
        else
            refreshQuota();
    }

    function refreshQuota(force = false) {
        const pending = Object.values(state.pending).some(request => request.method === "account/rateLimits/read");
        if (connected && account?.type === "chatgpt" && (force || !pending))
            state.quotaRequest = request("account/rateLimits/read");
    }

    function useReset(creditId: string) {
        if (!connected || account?.type !== "chatgpt" || refreshing || resetting)
            return;
        if (!availableResetCredits.some(credit => credit.id === creditId))
            return;
        resetResult = null;
        // Retrying an uncertain result must not consume another reset.
        const key = state.resetKeys[creditId] ?? `quickshell-${Date.now()}-${Math.random().toString(36).slice(2)}`;
        state.resetKeys[creditId] = key;
        request("account/rateLimitResetCredit/consume", {
            creditId,
            idempotencyKey: key
        });
    }

    function waitingThreads() {
        const waiting = [];
        for (const thread of Object.values(threads)) {
            if (thread.status.type !== "active")
                continue;
            const reasons = [];
            if (thread.status.activeFlags.includes("waitingOnUserInput") || state.questions[thread.id]?.length > 0)
                reasons.push("reply");
            if (thread.status.activeFlags.includes("waitingOnApproval"))
                reasons.push("approval");
            if (reasons.length > 0)
                waiting.push({
                    id: thread.id,
                    title: thread.name || thread.preview || thread.id.slice(0, 8),
                    reasons
                });
        }
        return waiting;
    }

    function updateThread(thread) {
        const current = Object.assign({}, threads);
        current[thread.id] = Object.assign({}, current[thread.id], thread);
        if (current[thread.id].status.type !== "active") {
            delete state.restoring[thread.id];
            if (state.questions[thread.id])
                setQuestions(thread.id, []);
        }
        threads = current;
    }

    function updateQuestions(threadId, item) {
        const thread = threads[threadId];
        if (thread?.status.type !== "active")
            return;
        const current = state.questions[threadId] ?? [];
        const updated = questionsAfter(current, item);
        if (updated !== current)
            setQuestions(threadId, updated);
    }

    function questionsAfter(current, item) {
        if (item.type === "agentMessage" && item.questions?.length) {
            const added = item.questions.map((question, index) => ({
                        itemId: item.id,
                        index
                    }));
            return current.filter(question => question.itemId !== item.id).concat(added);
        } else if (item.type === "userMessage") {
            const answers = parseAnswers(item);
            if (answers.length > 0)
                return current.filter(question => !answers.some(answer => answer.itemId === question.itemId && answer.index === question.index));
        }
        return current;
    }

    function parseAnswers(item) {
        const start = "<send_user_message_question_reply>";
        const end = "</send_user_message_question_reply>";
        if (!Array.isArray(item.content))
            return [];
        const reply = item.content.find(part => part?.type === "text" && typeof part.text === "string" && part.text.startsWith(start));
        const endIndex = reply?.text.lastIndexOf(end) ?? -1;
        if (endIndex < start.length)
            return [];
        const matches = [];
        for (const answer of parseArray(reply.text.slice(start.length, endIndex))) {
            const [, itemId, index] = parseArray(answer?.questionItemId);
            if (typeof itemId === "string" && Number.isInteger(index) && index >= 0)
                matches.push({ itemId, index });
        }
        return matches;
    }

    function parseArray(text) {
        if (typeof text !== "string")
            return [];
        try {
            const value = JSON.parse(text);
            return Array.isArray(value) ? value : [];
        } catch (error) {
            return [];
        }
    }

    function setQuestions(threadId, questions) {
        const current = Object.assign({}, state.questions);
        if (questions.length > 0)
            current[threadId] = questions;
        else
            delete current[threadId];
        state.questions = current;
    }

    function finishRestore(threadId, items) {
        const restoring = state.restoring[threadId];
        delete state.restoring[threadId];
        if (threads[threadId]?.status.type !== "active")
            return;
        const ids = new Set(items.map(item => item.id));
        const live = restoring.live.filter(item => !ids.has(item.id));
        const questions = items.concat(live).reduce(questionsAfter, []);
        setQuestions(threadId, questions);
    }

    function syncSubscription(threadId) {
        if (!connected || state.syncing[threadId])
            return;
        const thread = threads[threadId];
        const active = thread?.status.type === "active" && !thread.ephemeral;
        if (active === Boolean(state.subscribed[threadId]))
            return;
        const params = {
            threadId
        };
        if (active) {
            params.excludeTurns = true;
            state.restoring[threadId] = {
                live: []
            };
        }
        state.syncing[threadId] = true;
        request(active ? "thread/resume" : "thread/unsubscribe", params);
    }

    function notification(message) {
        const params = message.params;
        switch (message.method) {
        case "account/updated":
            if (connected)
                request("account/read");
            break;
        case "account/rateLimits/updated":
            {
                if (account?.type !== "chatgpt")
                    break;
                const update = params.rateLimits;
                // Other model buckets have independent limits; retain the Codex bucket.
                if (update.limitId && update.limitId !== (rateLimits?.limitId ?? "codex"))
                    break;
                const merged = Object.assign({}, rateLimits);
                for (const key of Object.keys(update)) {
                    if (update[key] == null)
                        continue;
                    if (key === "primary" || key === "secondary") {
                        const window = Object.assign({}, merged[key]);
                        for (const field of Object.keys(update[key])) {
                            if (update[key][field] != null)
                                window[field] = update[key][field];
                        }
                        merged[key] = window;
                    } else {
                        merged[key] = update[key];
                    }
                }
                rateLimits = merged;
                updatedAt = new Date();
                break;
            }
        case "thread/tokenUsage/updated":
            if (account?.type === "chatgpt")
                tokenHistory.record(params);
            break;
        case "thread/started":
            updateThread(params.thread);
            syncSubscription(params.thread.id);
            break;
        case "item/completed":
            if (state.restoring[params.threadId] && (params.item.type === "userMessage" || params.item.questions?.length))
                state.restoring[params.threadId].live.push(params.item);
            updateQuestions(params.threadId, params.item);
            break;
        case "thread/status/changed":
            {
                const previous = threads[params.threadId];
                updateThread({
                    id: params.threadId,
                    status: params.status
                });
                if (previous?.status.type === "active" && params.status.type !== "active")
                    refreshQuota();
                syncSubscription(params.threadId);
                break;
            }
        case "thread/closed":
            {
                const current = Object.assign({}, threads);
                delete current[params.threadId];
                threads = current;
                setQuestions(params.threadId, []);
                delete state.restoring[params.threadId];
                delete state.subscribed[params.threadId];
                break;
            }
        }
    }

    function receive(message) {
        if (message.method) {
            // Ignore server requests; only handle notifications here.
            if (message.id === undefined)
                notification(message);
            return;
        }
        const pending = state.pending[message.id];
        if (!pending)
            return;
        const remaining = Object.assign({}, state.pending);
        delete remaining[message.id];
        state.pending = remaining;
        const method = pending.method;
        if (method === "account/rateLimits/read" && message.id !== state.quotaRequest)
            return;
        const threadId = pending.params.threadId;
        if (method === "thread/resume" || method === "thread/unsubscribe")
            delete state.syncing[threadId];
        const restoring = state.restoring[threadId];
        const restoringRequest = method === "thread/turns/list";
        if (restoringRequest && restoring?.requestId !== message.id)
            return;
        if (message.error) {
            if (method === "account/read")
                state.accountReadFailed = true;
            if (method === "account/rateLimitResetCredit/consume") {
                resetResult = {
                    creditId: pending.params.creditId,
                    error: message.error.message
                };
                console.warn("Codex reset:", message.error.message);
                refreshQuota(true);
                return;
            }
            if (restoringRequest || method === "thread/resume")
                delete state.restoring[threadId];
            if (method === "thread/resume" && message.error.message.includes("no rollout found")) {
                // New threads are only persisted after their first prompt.
                subscriptionRetry.restart();
                return;
            }
            error = message.error.message;
            console.warn("Codex", method + ":", error);
            return;
        }
        const result = message.result;
        switch (method) {
        case "initialize":
            connection.write(JSON.stringify({
                method: "initialized"
            }) + "\n");
            connected = true;
            refresh(true);
            break;
        case "config/read":
            readProvider(result.config);
            break;
        case "account/read":
            if (state.accountReadFailed)
                error = "";
            state.accountReadFailed = false;
            if (account?.email !== result.account?.email || account?.planType !== result.account?.planType) {
                rateLimits = null;
                resetCredits = null;
                quotaHistory = {};
                state.quotaRequest = 0;
            }
            account = result.account;
            if (account?.type === "chatgpt") {
                refreshQuota(!rateLimits);
            } else {
                rateLimits = null;
                resetCredits = null;
                updatedAt = account != null ? new Date() : null;
            }
            break;
        case "account/rateLimits/read":
            rateLimits = result.rateLimits;
            resetCredits = result.rateLimitResetCredits;
            updatedAt = new Date();
            error = "";
            break;
        case "account/rateLimitResetCredit/consume":
            resetResult = {
                creditId: pending.params.creditId,
                outcome: result.outcome
            };
            delete state.resetKeys[pending.params.creditId];
            refreshQuota(true);
            break;
        case "thread/loaded/list":
            {
                const current = {};
                const questions = {};
                const restoring = {};
                for (const id of result.data) {
                    if (threads[id])
                        current[id] = threads[id];
                    if (state.questions[id])
                        questions[id] = state.questions[id];
                    if (state.restoring[id])
                        restoring[id] = state.restoring[id];
                    request("thread/read", {
                        threadId: id
                    });
                }
                threads = current;
                state.questions = questions;
                state.restoring = restoring;
                break;
            }
        case "thread/read":
            updateThread(result.thread);
            syncSubscription(threadId);
            break;
        case "thread/resume":
            state.subscribed[threadId] = true;
            if (threads[threadId]?.status.type === "active") {
                if (!state.restoring[threadId])
                    state.restoring[threadId] = {
                        live: []
                    };
                state.restoring[threadId].requestId = request("thread/turns/list", {
                    threadId,
                    limit: 1,
                    itemsView: "full"
                });
            }
            syncSubscription(threadId);
            break;
        case "thread/turns/list":
            {
                const turn = result.data.find(turn => turn.status === "inProgress");
                finishRestore(threadId, turn?.items ?? []);
                break;
            }
        case "thread/unsubscribe":
            delete state.subscribed[threadId];
            syncSubscription(threadId);
            break;
        }
    }

    function readProvider(config) {
        const id = config.model_provider ?? "openai";
        const definition = id === "openai" ? {
            name: "OpenAI",
            base_url: config.openai_base_url
        } : config.model_providers?.[id];
        if (!definition || (id === "openai" && !definition.base_url)) {
            provider = null;
            return;
        }
        provider = {
            name: definition.name,
            address: (definition.base_url ?? "").replace(/^(https?:\/\/)[^/]*@/i, "$1").split(/[?#]/)[0]
        };
    }

    Connections {
        target: SessionService

        function onResumed() {
            root.refresh(true);
        }
    }

    Connections {
        target: NetworkService

        function onReady() {
            root.refreshUsage();
        }
    }

    Process {
        id: connection
        autoRestart: true
        command: {
            const codexHome = Quickshell.env("CODEX_HOME") || Quickshell.env("HOME") + "/.codex";
            return ["websocat", "-B", "4194304", "-t", "-E", "--ws-c-uri=ws://localhost/", "-", `ws-c:unix:${codexHome}/app-server-control/app-server-control.sock`];
        }
        stdinEnabled: true
        running: true
        onStarted: root.request("initialize", {
            clientInfo: {
                name: "quickshell",
                version: "0.1.0"
            },
            capabilities: {
                optOutNotificationMethods: ["item/agentMessage/delta", "item/reasoning/textDelta", "item/reasoning/summaryTextDelta", "item/commandExecution/outputDelta", "item/fileChange/outputDelta", "turn/diff/updated", "turn/plan/updated", "item/started"]
            }
        })
        stdout: SplitParser {
            onRead: line => root.receive(JSON.parse(line))
        }
        stderr: SplitParser {
            onRead: line => console.warn(line)
        }
        onExited: {
            const reset = Object.values(state.pending).find(request => request.method === "account/rateLimitResetCredit/consume");
            if (reset)
                root.resetResult = {
                    creditId: reset.params.creditId,
                    error: "Connection lost. Refresh and retry this reset."
                };
            root.connected = false;
            root.threads = {};
            state.pending = {};
            state.subscribed = {};
            state.syncing = {};
            state.questions = {};
            state.restoring = {};
            root.error = "Codex daemon disconnected.";
            state.accountReadFailed = false;
            subscriptionRetry.stop();
        }
    }

    Timer {
        id: subscriptionRetry
        interval: 1000
        onTriggered: {
            for (const id of Object.keys(root.threads))
                root.syncSubscription(id);
        }
    }

    Timer {
        id: cooldown
        interval: 5000
    }

    Timer {
        id: quotaReset

        function schedule() {
            stop();
            const now = Date.now();
            let next = Infinity;
            for (const window of [root.rateLimits?.primary, root.rateLimits?.secondary]) {
                if (window?.resetsAt == null)
                    continue;
                // Allow a second for the reset, then retry once if the old window remains.
                const first = window.resetsAt * 1000 + 1000;
                const check = first > now ? first : first + 5000;
                if (check > now)
                    next = Math.min(next, check);
            }
            if (next < Infinity) {
                interval = next - now;
                start();
            }
        }

        onTriggered: {
            root.refreshQuota();
            schedule();
        }
    }

    Timer {
        interval: 300000
        running: root.connected
        repeat: true
        onTriggered: root.refreshUsage()
    }
}
