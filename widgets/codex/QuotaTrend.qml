pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import "../../services/QuotaHistory.mjs" as History

Rectangle {
    id: root
    required property var points
    readonly property var plotted: History.smooth(points)
    readonly property var first: points[0]
    readonly property var last: points[points.length - 1]
    readonly property real span: Math.max(1, (last?.time ?? 0) - (first?.time ?? 0))
    readonly property string format: first && last && new Date(first.time).toDateString() !== new Date(last.time).toDateString() ? "MM/dd hh:mm" : span < 60000 ? "hh:mm:ss" : "hh:mm"
    property var range: null
    // Keep painting every move, but sample the selection for synchronous SQL.
    property var activitySelection: null
    onRangeChanged: {
        if (!range || !pointer.start)
            flushSelection();
        else if (!sample.running)
            sample.start();
    }

    Timer {
        id: sample
        interval: 50
        onTriggered: root.flushSelection()
    }

    function flushSelection() {
        sample.stop();
        if (activitySelection !== range)
            activitySelection = range;
    }

    function clearSelection() {
        pointer.start = null;
        range = null;
    }

    readonly property int interval: History.bucketMinutes(span)
    readonly property var selectionPeak: range ? History.peak(plotted.filter(p => p.time >= range[0].time && p.time <= range[1].time)) : null
    readonly property bool selectionHasGap: !!range && bars.some(b => b.partial && b.end.time > range[0].time && b.start.time < range[1].time)
    readonly property var bars: History.buckets(plotted, interval)
    readonly property var high: History.peak(plotted)
    readonly property var hovered: barMouse.containsMouse ? bucketAt(barMouse.mouseX) : null

    function bucketAt(x) {
        if (!bars.length || graph.width <= 0)
            return null;
        const index = Math.floor(x / graph.width * span / (interval * 60000));
        return bars[Math.max(0, Math.min(index, bars.length - 1))];
    }
    readonly property var selected: pointer.containsMouse && !range ? nearest(pointer.mouseX) : null

    function nearest(x) {
        if (!last || graph.width <= 0)
            return null;
        const time = last.time - (1 - x / graph.width) * span;
        return History.nearest(plotted, time);
    }

    function select(a, b) {
        if (!a || !b || a.time === b.time) {
            range = null;
            return;
        }
        const next = a.time < b.time ? [a, b] : [b, a];
        if (!range || range[0] !== next[0] || range[1] !== next[1])
            range = next;
    }

    Layout.fillWidth: true
    implicitHeight: 282
    radius: 6
    color: Theme.cardBackground
    border.color: Theme.cardBorder

    function xFor(point) {
        return last ? (1 - (last.time - point.time) / span) * graph.width : 0;
    }

    function yFor(point) {
        return (1 - point.left / 100) * graph.height;
    }

    onPlottedChanged: graph.requestPaint()

    Repeater {
        model: 5
        delegate: Text {
            required property int index
            x: 8
            width: 34
            horizontalAlignment: Text.AlignRight
            y: graph.y + index * graph.height / 4 - height / 2
            text: (100 - index * 25) + "%"
            color: Theme.textSecondary
            font.pixelSize: 11
        }
    }

    Canvas {
        id: graph
        readonly property color line: Theme.accent
        readonly property color grid: Theme.trackBackground
        anchors.fill: parent
        anchors.leftMargin: 50
        anchors.rightMargin: 16
        anchors.topMargin: 18
        anchors.bottomMargin: 114
        onLineChanged: requestPaint()
        onGridChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.lineWidth = 1;
            ctx.strokeStyle = grid;
            ctx.beginPath();
            for (let i = 0; i <= 4; ++i) {
                const y = 0.5 + Math.round(i * (height - 1) / 4);
                ctx.moveTo(0, y);
                ctx.lineTo(width, y);
            }
            ctx.stroke();
            ctx.strokeStyle = line;
            ctx.fillStyle = line;
            ctx.lineJoin = "round";
            ctx.lineWidth = 2;
            ctx.beginPath();
            let previous = null;
            for (const point of root.plotted) {
                const x = root.xFor(point);
                const y = root.yFor(point);
                if (previous && History.connected(previous, point))
                    ctx.lineTo(x, y);
                else {
                    ctx.moveTo(x, y);
                    ctx.fillRect(x - 1, y - 1, 2, 2);
                }
                previous = point;
            }
            ctx.stroke();
        }

        Rectangle {
            visible: !!root.range
            x: root.range && root.last ? root.xFor(root.range[0]) : 0
            width: root.range && root.last ? root.xFor(root.range[1]) - x : 0
            height: parent.height
            color: Qt.alpha(Theme.accent, 0.14)
            border.color: Theme.accent
        }

        MouseArea {
            id: pointer
            property var start
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.CrossCursor
            onPressed: mouse => {
                start = root.nearest(mouse.x);
                root.range = null;
            }
            onPositionChanged: mouse => {
                if (pressed && start)
                    root.select(start, root.nearest(mouse.x));
            }
            onReleased: mouse => {
                if (start)
                    root.select(start, root.nearest(mouse.x));
                start = null;
                root.flushSelection();
            }
            onCanceled: root.clearSelection()
        }

        Rectangle {
            visible: !!root.selected
            x: marker.x + marker.radius
            width: 1
            height: parent.height
            color: Theme.border
        }

        Rectangle {
            id: marker
            readonly property var point: root.selected ?? root.last
            visible: !!point
            x: point ? root.xFor(point) - radius : 0
            y: point ? root.yFor(point) - radius : 0
            width: 7
            height: 7
            radius: 3.5
            color: Theme.accent
        }

        Text {
            anchors.centerIn: parent
            visible: root.points.length < 2
            text: root.last ? "Only one sample" : "Collecting usage history…"
            color: Theme.textSecondary
        }
    }

    Canvas {
        id: histogram
        anchors.left: graph.left
        anchors.right: graph.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        height: 60
        readonly property var values: root.bars
        readonly property color normal: Theme.accent
        readonly property color warning: Theme.warning
        readonly property color critical: Theme.critical
        readonly property color track: Theme.trackBackground
        onValuesChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: requestPaint()
        onNormalChanged: requestPaint()
        onWarningChanged: requestPaint()
        onCriticalChanged: requestPaint()
        onTrackChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const max = Math.max(1, ...values.map(b => b.drop ?? 0));
            for (const bar of values) {
                const x = root.xFor(bar.start);
                const w = Math.max(1, root.xFor(bar.end) - x - 1);
                if (bar.partial) {
                    ctx.fillStyle = track;
                    ctx.fillRect(x, 0, w, height);
                }
                if (bar.drop === null)
                    continue;
                const h = Math.max(1, bar.drop / max * height);
                const scale = Math.max(1, root.interval / 60);
                ctx.fillStyle = bar.drop === 0 ? track : bar.drop >= 5 * scale ? critical : bar.drop >= 2 * scale ? warning : normal;
                ctx.fillRect(x, height - h, w, h);
            }
        }

        Rectangle {
            readonly property var bounds: root.hovered ? [root.hovered.start, root.hovered.end] : root.range
            visible: !!bounds
            x: bounds && root.last ? root.xFor(bounds[0]) : 0
            width: bounds && root.last ? root.xFor(bounds[1]) - x : 0
            height: parent.height
            color: Qt.alpha(Theme.accent, 0.14)
            border.color: Theme.accent
        }

        MouseArea {
            id: barMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                const bar = root.bucketAt(mouse.x);
                if (bar)
                    root.select(bar.start, bar.end);
            }
        }
    }

    Text {
        anchors.right: histogram.left
        anchors.rightMargin: 7
        anchors.verticalCenter: histogram.verticalCenter
        color: Theme.textSecondary
        font.pixelSize: 11
        text: root.interval >= 60 ? root.interval / 60 + "h" : root.interval + "m"
    }

    Text {
        anchors.horizontalCenter: histogram.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 7
        visible: !!root.hovered
        font.pixelSize: 12
        color: Theme.accent
        text: root.hovered ? Qt.formatDateTime(new Date(root.hovered.start.time), root.format) + " – " + Qt.formatDateTime(new Date(root.hovered.end.time), root.format) + "  ·  " + (root.hovered.drop == null ? "Sampling gap" : root.hovered.drop + (root.hovered.partial ? "% observed · gaps" : "% used")) : ""
    }

    RowLayout {
        visible: !root.hovered
        anchors.left: graph.left
        anchors.right: graph.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 9
        Repeater {
            model: root.range ?? (root.selected ? [root.selected] : root.points.length > 1 && root.first && root.last ? [root.first, root.last] : [])
            delegate: Text {
                required property int index
                required property var modelData
                Layout.fillWidth: true
                horizontalAlignment: root.selected ? Text.AlignHCenter : index ? Text.AlignRight : Text.AlignLeft
                font.pixelSize: 12
                color: root.selected || root.range ? Theme.accent : Theme.textSecondary
                text: Qt.formatDateTime(new Date(modelData.time), root.selected ? "MMM d hh:mm:ss" : root.range ? "MM/dd hh:mm:ss" : root.format) + "  ·  " + modelData.left + "%" + (root.selected && modelData.raw != null ? "  (raw " + modelData.raw + "%)" : "")
            }
        }
    }
}
