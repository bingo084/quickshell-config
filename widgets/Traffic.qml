import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services
import "Rate.mjs" as Rate

RowLayout {
    id: root
    readonly property real displayBps: Math.max(TrafficService.rxBps, TrafficService.txBps)

    spacing: 4
    visible: TrafficService.valid && root.displayBps > 102400

    Icon {
        readonly property string direction: TrafficService.rxBps === TrafficService.txBps ? "transmit-receive" : TrafficService.rxBps > TrafficService.txBps ? "receive" : "transmit"

        name: `assets/network-${direction}-symbolic`
    }

    Text {
        color: Theme.textPrimary
        text: Rate.format(root.displayBps)
    }
}
