import QtQuick
import Quickshell

Scope {
    id: root
    required property Item anchorItem
    default property Item content
    property real contentMargin: 12
    property real topMargin: 4
    property bool backgroundVisible: true
    property real preferredWidth: 0
    property real minimumWidth: 0
    property real maximumWidth: Infinity
    property Item overlay: null
    property list<Region> regions
    property bool ready: true
    readonly property bool visible: PopupHost.activePopup === root && PopupHost.opened
    readonly property real availableHeight: PopupHost.height > 0
        ? Math.max(0, PopupHost.height - topMargin - 2 * (contentMargin + (backgroundVisible ? 1 : 0)))
        : Infinity

    function open(anchorItem = root.anchorItem) {
        PopupHost.open(root, anchorItem);
    }

    function close() {
        if (PopupHost.activePopup === root)
            closeAll();
    }

    function closeOthers() {
        if (!visible)
            closeAll();
    }

    function closeAll() {
        PopupHost.close();
    }

    function toggle(anchorItem = root.anchorItem) {
        if (visible && root.anchorItem === anchorItem)
            close();
        else
            open(anchorItem);
    }

    Component.onDestruction: {
        if (PopupHost.activePopup === root)
            PopupHost.release();
    }
}
