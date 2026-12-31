pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import "../../services/QuotaHistory.mjs" as History

Flickable {
    id: root
    required property var windows
    required property var history
    required property var activity
    required property date now
    signal back()

    property int selected: 0
    readonly property var current: windows[selected] ?? windows[0]
    readonly property int minutes: current?.windowDurationMins ?? 0
    readonly property bool weekly: minutes === 10080
    property real viewedReset: 0
    onMinutesChanged: viewedReset = 0
    readonly property var periods: History.periods(History.combine(history[minutes] ?? [], activity.archive[minutes]))
    readonly property int page: {
        const index = periods.findIndex(p => p.reset === viewedReset);
        return index < 0 ? periods.length - 1 : index;
    }
    readonly property bool live: page === periods.length - 1
    readonly property var points: periods[page]?.points ?? []
    readonly property var last: points[points.length - 1]
    readonly property bool realtime: live && !chart.range
    readonly property real periodReset: periods[page]?.reset ?? 0
    onPeriodResetChanged: {
        chart.range = null;
        ranking.expanded = "";
        ranking.all = false;
        contentY = originY;
    }
    readonly property var recordPeak: {
        let best = null;
        for (let i = Math.max(0, page - 10); i < page; ++i) {
            const peak = History.peak(History.smooth(periods[i].points));
            if (peak && (!best || peak.drop > best.drop))
                best = peak;
        }
        return best;
    }
    readonly property var comparison: History.comparison(periods, page, last, weekly)
    readonly property var alerts: {
        const list = [];
        const peak = chart.range ? History.peak(chart.plotted.filter(p => p.time >= chart.range[0].time && p.time <= chart.range[1].time)) : live ? (weekly ? null : recent) : chart.high;
        if (peak?.drop >= 5)
            list.push(peak.drop + "% used within 15m");
        if (tokens.peak >= 100000)
            list.push(count(tokens.peak) + " peak input");
        if (tokens.cold)
            list.push(tokens.cold + (tokens.cold === 1 ? " call" : " calls") + " below 50% cache");
        const elapsed = realtime ? 15 : recent?.elapsed;
        if (elapsed >= 1 && tokens.calls / elapsed >= 5)
            list.push((tokens.calls / elapsed).toFixed(1) + " calls/min");
        if (tokens.parallel > 1)
            list.push(tokens.parallel + " sessions in one minute");
        if (tokens.compactions)
            list.push(tokens.compactions + (tokens.compactions === 1 ? " compaction" : " compactions"));
        if (activity.partial)
            list.push(activity.syncing ? "Syncing local logs…" : "Local logs incomplete");
        if (!tokens.calls && recent?.drop > 0 && (!weekly || !realtime))
            list.push("Quota fell without local calls");
        if (chart.range && chart.bars.some(b => b.partial && b.end.time > chart.range[0].time && b.start.time < chart.range[1].time))
            list.push("Quota sampling gap");
        return list;
    }
    readonly property var recent: chart.range ? History.summary(chart.range) : live ? History.recent(points, weekly ? 1440 : 15) : History.summary(points)
    readonly property var tokens: {
        if (chart.range)
            return activity.usage(chart.range[0].time, chart.range[1].time);
        if (!live && points.length)
            return activity.usage(points[0].time - 1, points[points.length - 1].time);
        const end = Math.max(now.getTime(), Date.now());
        return activity.usage(end - 15 * 60000, end);
    }
    readonly property bool stable: !!recent && recent.drop >= 0 && (!realtime || (recent.elapsed >= (weekly ? 60 : 2) && recent.drop > 0 && now.getTime() - recent.end.time < 12 * 60000))
    readonly property string estimate: {
        if (!stable || !recent)
            return "—";
        if (recent.end.left <= 0)
            return "Exhausted";
        const minutesLeft = recent.end.left / recent.rate;
        const untilReset = (recent.end.reset * 1000 - recent.end.time) / 60000;
        return minutesLeft >= untilReset ? "Resets first" : "≈ " + duration(minutesLeft);
    }
    spacing: 10

    function duration(minutes) {
        if (minutes < 1)
            return Math.max(1, Math.round(minutes * 60)) + "s";
        const total = Math.round(minutes);
        if (total < 60)
            return total + "m";
        return Math.floor(total / 60) + "h" + (total % 60 ? " " + total % 60 + "m" : "");
    }

    function count(value) {
        return tokens.calls ? value.toLocaleString(Qt.locale("en_US"), "f", 0) : "—";
    }

    RowLayout {
        Button {
            text: "Codex"
            iconName: "go-previous-symbolic"
            onClicked: root.back()
        }
        Item { Layout.fillWidth: true }
        SegmentedControl {
            Layout.fillWidth: false
            Layout.preferredWidth: 190
            visible: root.windows.length > 1
            model: root.windows.map(w => ({ text: w.windowDurationMins === 300 ? "5-hour" : w.windowDurationMins === 10080 ? "Weekly" : w.windowDurationMins + "m" }))
            currentIndex: root.selected
            onActivated: index => root.selected = index
        }
    }

    RowLayout {
        Text {
            Layout.fillWidth: true
            color: Theme.textPrimary
            font.pixelSize: 18
            text: chart.range ? "End of selection" : root.live ? "Remaining quota" : "Last recorded quota"
        }
        Text {
            color: Theme.accent
            font.pixelSize: 22
            text: chart.range ? chart.range[1].left + "%" : !root.live && root.last ? root.last.left + "%" : root.current ? (100 - root.current.usedPercent) + "%" : "—"
        }
    }

    RowLayout {
        Button {
            text: "‹  Previous"
            enabled: root.page > 0
            onClicked: root.viewedReset = root.periods[root.page - 1].reset
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 12
            color: Theme.textSecondary
            text: {
                if (!root.last || !root.points.length)
                    return "No samples";
                const first = new Date(root.points[0].time);
                const last = new Date(root.last.time);
                const date = Qt.formatDateTime(first, "MMM d");
                return first.toDateString() === last.toDateString() ? date : date + " – " + Qt.formatDateTime(last, "MMM d");
            }
        }
        Button {
            text: "Next  ›"
            enabled: !root.live
            onClicked: root.viewedReset = root.page + 2 === root.periods.length ? 0 : root.periods[root.page + 1].reset
        }
        Button {
            text: "Latest"
            enabled: !root.live
            onClicked: root.viewedReset = 0
        }
    }

    QuotaTrend {
        id: chart
        points: root.points
    }

    RowLayout {
        visible: root.points.length > 1
        Text {
            Layout.fillWidth: true
            color: Theme.textSecondary
            font.pixelSize: 12
            text: chart.range ? "Selected interval" : "Drag the line or click a bar to inspect usage"
        }
        Button {
            enabled: !!chart.range
            text: "Clear selection"
            onClicked: chart.range = null
        }
    }

    Row {
        id: metrics
        Layout.fillWidth: true
        Repeater {
            model: [
                [root.recent ? "Used in " + root.duration(root.recent.elapsed) : "Recent usage", root.recent ? Math.max(0, root.recent.drop) + "%" : "—"],
                ["Average pace", root.stable && root.recent ? (root.recent.rate * (root.weekly ? 60 : 1)).toFixed(2) + (root.weekly ? "% / h" : "% / min") : "—"],
                root.realtime ? ["Time to empty", root.estimate] : ["Quota left", root.recent ? root.recent.start.left + "% → " + root.recent.end.left + "%" : "—"]
            ]
            delegate: ColumnLayout {
                id: metric
                required property var modelData
                width: metrics.width / 3
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: metric.modelData[0]
                    font.pixelSize: 12
                    color: Theme.textSecondary
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: metric.modelData[1]
                    font.pixelSize: 17
                    color: Theme.textPrimary
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !chart.range
        Text {
            Layout.fillWidth: true
            color: Theme.textSecondary
            font.pixelSize: 11
            wrapMode: Text.Wrap
            text: {
                const c = root.comparison;
                if (!c || !root.last)
                    return "No comparable periods yet";
                const ratio = c.ratio != null ? "  ·  " + c.ratio.toFixed(2) + "×" : "";
                return "Used " + (100 - root.last.left) + "%  ·  Prior " + c.count + " avg at same point "  + c.average.toFixed(1) + "%" + ratio + (root.recordPeak ? "\nPrior peak within 15m  " + root.recordPeak.drop + "%" : "");
            }
        }
        Button {
            visible: !!chart.high
            text: "Peak 15m  " + (chart.high?.drop ?? 0) + "%"
            font.pixelSize: 12
            onClicked: chart.select(chart.high.start, chart.high.end)
        }
    }

    Separator {}

    RowLayout {
        Text {
            Layout.fillWidth: true
            text: "Local activity"
            font.weight: Font.Medium
            font.pixelSize: 15
            color: Theme.textPrimary
        }
        Text {
            text: chart.range ? "Selection" : root.live ? "Last 15 minutes" : "Recorded period"
            font.pixelSize: 12
            color: Theme.textSecondary
        }
    }

    GridLayout {
        columns: 2
        columnSpacing: 24
        rowSpacing: 9
        uniformCellWidths: true
        Repeater {
            model: [
                ["Observed calls", root.tokens.calls],
                ["Cache hit rate", root.tokens.input ? (100 * root.tokens.cached / root.tokens.input).toFixed(1) + "%" : "—"],
                ["Input tokens", root.count(root.tokens.input)],
                ["Cached input", root.count(root.tokens.cached)],
                ["Output tokens", root.count(root.tokens.output)],
                ["Uncached input", root.count(root.tokens.input - root.tokens.cached)]
            ]
            delegate: RowLayout {
                id: stat
                required property var modelData
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: stat.modelData[0]
                    color: Theme.textSecondary
                    font.pixelSize: 12
                }
                Text {
                    text: stat.modelData[1]
                    color: Theme.textPrimary
                    font.pixelSize: 12
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text.length > 0
        wrapMode: Text.Wrap
        color: Theme.warning
        font.pixelSize: 12
        text: root.alerts.join("  ·  ")
    }

    Separator { visible: ranking.visible }

    SessionRanking {
        id: ranking
        threads: root.tokens.threads
    }
}
