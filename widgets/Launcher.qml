pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.config
import qs.services
import qs.widgets.launcher

PanelWindow { // qmllint disable uncreatable-type
    id: root
    readonly property var engines: new Map([
        ["g", { name: "Google", url: "https://www.google.com/search?q=" }],
        ["gh", { name: "GitHub", url: "https://github.com/search?q=" }],
        ["aw", { name: "ArchWiki", url: "https://wiki.archlinux.org/title/Special:Search?search=" }],
        ["aur", { name: "AUR", url: "https://aur.archlinux.org/packages?K=" }]
    ])
    readonly property ClipboardHistory history: historyLoader.item as ClipboardHistory
    readonly property string prefix: {
        if (LauncherService.clipboardMode)
            return "";
        const word = /^([a-z]+)\s/i.exec(query.text)?.[1].toLowerCase() ?? "";
        return word === "tr" || engines.has(word) ? word : "";
    }
    readonly property var engine: engines.get(prefix)
    readonly property string terms: prefix ? query.text.slice(prefix.length).trim() : ""
    readonly property var apps: visible && !LauncherService.clipboardMode && !prefix ? LauncherService.applications(query.text) : []
    readonly property var previewIndexes: {
        const indexes = [];
        (history?.matches ?? []).forEach((entry, index) => {
            if (entry.imageFormat || entry.file)
                indexes.push(index);
        });
        return indexes;
    }
    readonly property int previewPosition: previewIndexes.indexOf(results.currentIndex)
    property bool previewOpen

    property bool englishPending
    readonly property bool inputReady: englishPending && query.activeFocus && query.Window.active

    visible: LauncherService.output !== null
    screen: LauncherService.output ?? Quickshell.screens[0]
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    BackgroundEffect.blurRegion: Region {
        item: previewLoader.item ?? card
        radius: Theme.popupRadius
    }

    onVisibleChanged: {
        englishPending = visible;
        previewOpen = false;
        if (visible) {
            PopupHost.close();
            query.clear();
            query.forceActiveFocus();
        }
    }
    onInputReadyChanged: if (inputReady)
        Qt.callLater(startInput)

    function startInput() {
        if (inputReady) {
            englishPending = false;
            Quickshell.execDetached(["busctl", "--user", "--auto-start=no", "call", "org.fcitx.Fcitx5", "/rime", "org.fcitx.Fcitx.Rime1", "SetAsciiMode", "b", "true"]);
        }
    }

    Connections {
        target: LauncherService
        function onClipboardModeChanged() {
            root.previewOpen = false;
            query.clear();
        }
    }
    Loader {
        id: historyLoader
        active: root.visible && LauncherService.clipboardMode
        sourceComponent: ClipboardHistory {
            filterText: query.text
        }
    }

    function dismiss() {
        if (previewOpen)
            previewOpen = false;
        else
            LauncherService.output = null;
    }

    function openPreview(index: int) {
        if (!previewIndexes.includes(index))
            return;
        results.currentIndex = index;
        results.positionViewAtIndex(index, ListView.Contain);
        previewOpen = true;
        query.forceActiveFocus();
    }

    function activate(index: int) {
        if (LauncherService.clipboardMode) {
            const entry = history?.matches[index];
            if (entry) {
                LauncherService.output = null;
                const command = ["python", Quickshell.shellPath("scripts/clipboard-paste.py"), entry.id];
                Quickshell.execDetached(entry.file ? [...command, "--file"] : command);
            }
            return;
        }
        if (!prefix) {
            if (apps[index])
                LauncherService.launch(apps[index]);
            return;
        }
        if (!terms)
            return;
        if (prefix === "tr") {
            translation.activate();
            return;
        }
        Qt.openUrlExternally(engine.url + encodeURIComponent(terms));
        LauncherService.output = null;
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(0, Math.min(Math.round(parent.height * 0.26), parent.height - height))
        width: Math.max(0, Math.min(580, parent.width - 24))
        height: body.implicitHeight + 16
        opacity: previewLoader.active ? 0 : 1
        color: Theme.background
        radius: Theme.popupRadius
        border.color: Theme.border
        MouseArea {
            anchors.fill: parent
            enabled: !previewLoader.active
        }

        Shortcut {
            sequence: "Escape"
            enabled: root.visible
            onActivated: root.dismiss()
        }

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 8
            spacing: 4
            RowLayout {
                Layout.leftMargin: 10
                spacing: 8
                Icon {
                    name: "system-search-symbolic"
                }
                LauncherInput {
                    id: query
                    implicitHeight: 42
                    padding: 4
                    leftPadding: 4
                    font.pixelSize: 17
                    placeholderText: LauncherService.clipboardMode ? "Search clipboard history" : "Search applications"
                    background: null
                    focus: true
                    previewAvailable: root.previewPosition >= 0
                    previewing: previewLoader.active
                    onTextChanged: results.currentIndex = 0
                    onAccepted: if (!composing)
                        root.activate(results.currentIndex)
                    onDismissed: root.dismiss()
                    onPreviewToggled: {
                        if (root.previewOpen)
                            root.dismiss();
                        else
                            root.openPreview(results.currentIndex);
                    }
                    onStep: direction => {
                        if (previewing) {
                            const index = root.previewIndexes[root.previewPosition + direction];
                            if (index !== undefined) {
                                results.currentIndex = index;
                                results.positionViewAtIndex(index, ListView.Contain);
                            }
                        } else if (direction > 0)
                            results.incrementCurrentIndex();
                        else
                            results.decrementCurrentIndex();
                    }
                }
                Text {
                    visible: results.count > 0 && results.currentIndex >= 0 && !root.engine
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 10
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    text: `${results.currentIndex + 1} / ${results.count}`
                }
            }

            Separator {
                visible: results.count > 0 || empty.visible || translation.visible
            }
            TranslationResult {
                id: translation
                visible: root.prefix === "tr"
                maximumHeight: Math.max(40, root.height - 92)
                terms: root.visible && root.prefix === "tr" ? root.terms : ""
                onFinished: LauncherService.output = null
            }
            ListView {
                id: results
                readonly property int rowHeight: 40
                visible: count > 0
                maximumHeight: Math.min(8 * rowHeight, Math.max(rowHeight, root.height - 92))
                spacing: 0
                wheelDuration: 110
                model: LauncherService.clipboardMode ? root.history?.matches ?? [] : root.engine ? [null] : root.apps
                keyNavigationEnabled: false
                onModelChanged: currentIndex = 0
                delegate: Rectangle {
                    id: result
                    required property var modelData
                    required property int index
                    readonly property string imageFormat: LauncherService.clipboardMode ? modelData?.imageFormat ?? "" : ""
                    readonly property bool file: LauncherService.clipboardMode && !!modelData?.file
                    width: results.width
                    height: results.rowHeight
                    radius: 5
                    color: ListView.isCurrentItem ? Theme.controlBackground : mouse.containsMouse ? Theme.hoverOverlay : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10
                        Item {
                            id: iconFrame
                            implicitWidth: LauncherService.clipboardMode ? 32 : 24
                            implicitHeight: implicitWidth
                            Icon {
                                readonly property string appIcon: result.modelData?.icon ?? ""
                                anchors.centerIn: parent
                                visible: !thumb.item || thumb.item.status !== Image.Ready
                                implicitSize: 24
                                color: result.modelData && !LauncherService.clipboardMode ? "transparent" : Theme.textSecondary
                                theme: result.modelData && !LauncherService.clipboardMode ? "hicolor" : ""
                                source: appIcon.startsWith("/") ? "file://" + appIcon : ""
                                name: result.imageFormat ? "image-x-generic-symbolic" : result.file ? "text-x-generic-symbolic" : LauncherService.clipboardMode ? "edit-paste-symbolic" : result.modelData ? appIcon || "application-x-executable" : "system-search-symbolic"
                            }
                            Loader {
                                id: thumb
                                anchors.fill: parent
                                active: result.imageFormat !== "" && result.y < results.contentY + results.height && result.y + result.height > results.contentY
                                sourceComponent: ClipboardImage {
                                    entry: result.modelData
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: result.modelData?.name ?? ("Search " + (root.engine?.name ?? ""))
                            color: Theme.textPrimary
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        enabled: !previewLoader.active
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            if ((result.imageFormat || result.file) && iconFrame.contains(iconFrame.mapFromItem(mouse, event.x, event.y)))
                                root.openPreview(result.index);
                            else
                                root.activate(result.index);
                        }
                    }
                }
            }
            Text {
                id: empty
                visible: !root.prefix && (LauncherService.clipboardMode || query.text.trim() !== "") && results.count === 0
                Layout.leftMargin: 10
                padding: 4
                color: Theme.textSecondary
                text: {
                    if (!LauncherService.clipboardMode)
                        return "No matching applications";
                    if (!root.history || root.history.running)
                        return "Loading clipboard history…";
                    if (root.history.failed)
                        return "Clipboard history unavailable";
                    return root.history.entries.length ? "No matching entries" : "Clipboard history is empty";
                }
            }
        }
    }

    Loader {
        id: previewLoader
        anchors.centerIn: parent
        width: Math.min(1100, Math.round(parent.width * 0.84))
        height: Math.min(850, Math.round(parent.height * 0.8))
        active: root.visible && root.previewOpen && root.previewPosition >= 0
        sourceComponent: ClipboardPreview {
            entry: root.history?.matches[results.currentIndex]
            position: `${root.previewPosition + 1} / ${root.previewIndexes.length}`
            onDismissed: root.dismiss()
        }
    }
}
