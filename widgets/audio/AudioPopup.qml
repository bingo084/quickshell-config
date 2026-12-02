pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import qs.components
import qs.config
import qs.services

Popup {
    id: root
    readonly property int controlSize: 32
    property string page: ""
    readonly property PwNode selectedNode: page === "input" ? AudioService.source : AudioService.sink
    property var selection: null
    property string selectionError: ""

    preferredWidth: 360
    onPageChanged: {
        selection = null;
        selectionError = "";
    }
    onVisibleChanged: {
        if (visible) {
            page = "";
            AudioService.refreshPorts();
        }
    }

    function openPicker(page: string) {
        picker.contentY = 0;
        root.page = page;
    }

    function chooseDevice(node: PwNode, port: var) {
        selectionError = "";
        const request = AudioService.selectDevice(node, port);
        selection = request;
        request.then(() => {
            if (root.visible && root.selection === request)
                root.page = "";
        }, error => {
            if (root.visible && root.selection === request)
                root.selectionError = error.message;
        });
    }

    ColumnLayout {
        ColumnLayout {
            id: mainPage
            spacing: 10
            visible: root.page === ""

            RowLayout {
                id: mainHeader
                Layout.leftMargin: 6

                Text {
                    Layout.fillWidth: true
                    color: Theme.textPrimary
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    text: "Audio"
                }
                Button {
                    size: root.controlSize
                    radius: height / 2
                    iconName: "preferences-system-symbolic"
                    tooltip.text: "Audio settings"
                    onClicked: {
                        root.close();
                        Quickshell.execDetached(["pavucontrol"]);
                    }
                }
            }

            VolumeScroll {
                id: mainViewport
                Layout.maximumHeight: Math.max(0, root.availableHeight - mainHeader.implicitHeight - mainPage.spacing)
                spacing: 10

                DeviceSection {
                    id: outputSection
                    node: AudioService.sink
                    controlSize: root.controlSize
                    devices: AudioService.sinks
                    title: "Output"
                    wheelArea: mainViewport
                    onChooseDevice: root.openPicker("output")
                }
                Separator {
                    visible: outputSection.visible && inputSection.visible
                }
                DeviceSection {
                    id: inputSection
                    node: AudioService.source
                    controlSize: root.controlSize
                    devices: AudioService.sources
                    title: "Input"
                    wheelArea: mainViewport
                    onChooseDevice: root.openPicker("input")
                }
                Separator {
                    visible: appsSection.visible && (outputSection.visible || inputSection.visible)
                }
                ColumnLayout {
                    id: appsSection
                    spacing: 10
                    visible: AudioService.streams.length > 0

                    SectionLabel {
                        text: "Apps"
                    }
                    Repeater {
                        model: AudioService.streams
                        StreamRow {
                            required property PwNode modelData
                            node: modelData
                            controlSize: root.controlSize
                            wheelArea: mainViewport
                        }
                    }
                }
                Text {
                    visible: !outputSection.visible && !inputSection.visible && !appsSection.visible
                    Layout.leftMargin: 6
                    color: Theme.textSecondary
                    text: "No audio devices"
                }
            }
        }

        ColumnLayout {
            id: pickerPage
            spacing: 10
            visible: root.page !== ""

            ColumnLayout {
                id: pickerHeader
                spacing: pickerPage.spacing

                RowLayout {
                    Button {
                        size: root.controlSize
                        radius: height / 2
                        iconName: "go-previous-symbolic"
                        tooltip.text: "Back to Audio"
                        onClicked: root.page = ""
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.page === "input" ? "Input" : "Output"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: selectedVolume.leftMargin
                    Layout.rightMargin: selectedVolume.rightMargin
                    readonly property var port: AudioService.activePort(root.selectedNode)
                    text: port?.description || root.selectedNode?.description || root.selectedNode?.nickname || root.selectedNode?.name || "No device"
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                VolumeRow {
                    id: selectedVolume
                    node: root.selectedNode
                    controlSize: root.controlSize
                }
                Separator {}
                Text {
                    Layout.fillWidth: true
                    visible: root.selectionError !== ""
                    text: root.selectionError
                    color: Theme.critical
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
            DevicePicker {
                id: picker
                Layout.maximumHeight: Math.max(0, root.availableHeight - pickerHeader.implicitHeight - pickerPage.spacing)
                devices: root.page === "input" ? AudioService.sources : AudioService.sinks
                onChosen: (node, port) => root.chooseDevice(node, port)
            }
        }
    }
}
