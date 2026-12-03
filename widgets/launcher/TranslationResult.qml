pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.config

Flickable {
    id: root
    required property string terms
    readonly property string target: /[\u3400-\u9fff]/.test(terms) ? "en" : "zh-CN"
    property var request: null
    property var result: null
    readonly property string translation: result?.sentences?.map(segment => segment.trans ?? "").join("") ?? ""
    readonly property var dictionary: result?.dict ?? []
    readonly property var definition: result?.definitions?.[0]?.entry?.[0]
    readonly property string pronunciation: dictionary.length || definition ? result.sentences.find(segment => segment.src_translit)?.src_translit ?? "" : ""
    property bool failed
    signal finished

    Layout.topMargin: 6
    Layout.leftMargin: 10
    Layout.rightMargin: 10
    Layout.bottomMargin: 6
    spacing: 10
    onTermsChanged: {
        debounce.stop();
        timeout.stop();
        if (request) {
            const old = request;
            request = null;
            old.abort();
        }
        result = null;
        contentY = 0;
        failed = false;
        if (terms)
            debounce.start();
    }

    function activate() {
        if (translation) {
            Quickshell.clipboardText = translation;
            finished();
        } else if (failed) {
            Qt.openUrlExternally("https://translate.google.com/?sl=auto&tl=" + target + "&text=" + encodeURIComponent(terms) + "&op=translate");
            finished();
        }
    }
    Timer {
        id: debounce
        interval: 400
        onTriggered: {
            const xhr = new XMLHttpRequest();
            root.request = xhr;
            xhr.open("GET", "https://translate.googleapis.com/translate_a/single?client=gtx&dj=1&sl=auto&hl=en&dt=t&dt=bd&dt=rm&dt=md&tl=" + root.target + "&q=" + encodeURIComponent(root.terms));
            xhr.onreadystatechange = () => {
                if (root.request !== xhr || xhr.readyState !== XMLHttpRequest.DONE)
                    return;
                root.request = null;
                timeout.stop();
                if (xhr.status === 200) {
                    try {
                        root.result = JSON.parse(xhr.responseText);
                    } catch (e) {}
                }
                root.failed = !root.translation;
            };
            timeout.start();
            xhr.send();
        }
    }
    Timer {
        id: timeout
        interval: 8000
        onTriggered: {
            const xhr = root.request;
            root.request = null;
            xhr.abort();
            root.failed = true;
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        Text {
            Layout.fillWidth: true
            text: root.translation || (root.failed ? "Translation unavailable" : root.terms ? "Translating…" : "Enter text to translate")
            color: root.translation ? Theme.textPrimary : Theme.textSecondary
            font.pixelSize: root.dictionary.length || root.definition ? 21 : root.translation ? 16 : 14
            font.weight: root.dictionary.length || root.definition ? Font.DemiBold : Font.Normal
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            visible: root.pronunciation !== ""
            text: root.terms + "  ·  " + root.pronunciation
            color: Theme.textSecondary
            font.pixelSize: 13
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
    GridLayout {
        Layout.fillWidth: true
        visible: root.dictionary.length > 0
        columnSpacing: 14
        rowSpacing: 4
        Repeater {
            model: root.dictionary
            delegate: Text {
                required property int index
                required property var modelData
                Layout.row: index
                Layout.column: 0
                Layout.alignment: Qt.AlignTop
                text: modelData.pos
                color: Theme.textSecondary
                font.pixelSize: 13
                textFormat: Text.PlainText
            }
        }
        Repeater {
            model: root.dictionary
            delegate: Text {
                required property int index
                required property var modelData
                Layout.row: index
                Layout.column: 1
                Layout.fillWidth: true
                text: modelData.terms.slice(0, 6).join(root.target === "en" ? ", " : "、")
                color: Theme.textPrimary
                font.pixelSize: 14
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: !!root.definition?.gloss
        spacing: 2
        Text {
            text: "Definition"
            color: Theme.textSecondary
            font.pixelSize: 12
            font.weight: Font.Medium
        }
        Text {
            Layout.fillWidth: true
            text: root.definition?.gloss ?? ""
            color: Theme.textPrimary
            font.pixelSize: 14
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
    Text {
        Layout.alignment: Qt.AlignRight
        visible: root.translation !== "" || root.failed
        text: root.failed ? "Open in Google Translate ↵" : "Copy translation ↵"
        color: Theme.textSecondary
        font.pixelSize: 12
        TapHandler {
            onTapped: root.activate()
        }
    }
}
