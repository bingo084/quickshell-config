import QtQuick
import qs.components

TextField {
    id: root
    signal step(int direction)
    signal dismissed
    signal previewToggled
    property bool previewAvailable
    property bool previewing
    property bool altPressed
    // Qt can report composition for an input method cursor update with no preedit text.
    readonly property bool composing: preeditText.length > 0
    readonly property bool selection: selectionStart !== selectionEnd
    property string killedText
    onActiveFocusChanged: if (!activeFocus)
        altPressed = false

    function previousCharacter(pos: int): int {
        const ch = text.charCodeAt(pos - 1);
        return Math.max(0, pos - (ch >= 0xdc00 && ch <= 0xdfff ? 2 : 1));
    }
    function nextCharacter(pos: int): int {
        const ch = text.charCodeAt(pos);
        return Math.min(length, pos + (ch >= 0xd800 && ch <= 0xdbff ? 2 : 1));
    }
    function kill(start: int, end: int) {
        if (end > start) {
            killedText = getText(start, end);
            remove(start, end);
        }
    }
    function wordBoundary(pos: int, direction: int): int {
        const word = /[\w\u0080-\uffff]/;
        let i = direction < 0 ? pos - 1 : pos;
        while (i >= 0 && i < length && !word.test(text[i]))
            i += direction;
        while (i >= 0 && i < length && word.test(text[i]))
            i += direction;
        return direction < 0 ? i + 1 : i;
    }

    Keys.onPressed: event => {
        event.accepted = false;
        if (event.key === Qt.Key_Alt) {
            if (!event.isAutoRepeat)
                altPressed = previewAvailable && !composing && (event.modifiers & ~Qt.AltModifier) === Qt.NoModifier;
            return;
        }
        altPressed = false;
        if (composing)
            return;
        if (previewing) {
            if (event.modifiers === Qt.NoModifier) {
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
                    step(event.key === Qt.Key_Down ? 1 : -1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    accepted();
            } else if (event.modifiers === Qt.ControlModifier) {
                if (event.key === Qt.Key_N || event.key === Qt.Key_P)
                    step(event.key === Qt.Key_N ? 1 : -1);
                else if (event.key === Qt.Key_J || event.key === Qt.Key_M)
                    accepted();
                else if (event.key === Qt.Key_G)
                    dismissed();
            }
            event.accepted = true;
            return;
        }
        const pos = cursorPosition;
        if (event.modifiers === Qt.ControlModifier) {
            switch (event.key) {
            case Qt.Key_A:
                cursorPosition = 0;
                break;
            case Qt.Key_E:
                cursorPosition = length;
                break;
            case Qt.Key_B:
                cursorPosition = selection ? selectionStart : previousCharacter(pos);
                break;
            case Qt.Key_F:
                cursorPosition = selection ? selectionEnd : nextCharacter(pos);
                break;
            case Qt.Key_H:
                remove(selection ? selectionStart : previousCharacter(pos), selection ? selectionEnd : pos);
                break;
            case Qt.Key_D:
                remove(selection ? selectionStart : pos, selection ? selectionEnd : nextCharacter(pos));
                break;
            case Qt.Key_U:
                kill(0, length);
                break;
            case Qt.Key_K:
                kill(pos, length);
                break;
            case Qt.Key_W:
                kill(text.slice(0, pos).replace(/\S+\s*$|\s+$/, "").length, pos);
                break;
            case Qt.Key_Y:
                if (killedText) {
                    if (selection)
                        remove(selectionStart, selectionEnd);
                    insert(cursorPosition, killedText);
                }
                break;
            case Qt.Key_N:
                step(1);
                break;
            case Qt.Key_P:
                step(-1);
                break;
            case Qt.Key_J:
            case Qt.Key_M:
                accepted();
                break;
            case Qt.Key_G:
                dismissed();
                break;
            default:
                return;
            }
        } else if (event.modifiers === Qt.AltModifier) {
            switch (event.key) {
            case Qt.Key_B:
                cursorPosition = wordBoundary(pos, -1);
                break;
            case Qt.Key_F:
                cursorPosition = wordBoundary(pos, 1);
                break;
            case Qt.Key_D:
                kill(pos, wordBoundary(pos, 1));
                break;
            default:
                return;
            }
        } else if (event.modifiers === Qt.NoModifier) {
            switch (event.key) {
            case Qt.Key_Up:
                step(-1);
                break;
            case Qt.Key_Down:
                step(1);
                break;
            default:
                return;
            }
        } else {
            return;
        }
        event.accepted = true;
    }

    Keys.onReleased: event => {
        if (event.key === Qt.Key_Alt && altPressed && !event.isAutoRepeat) {
            altPressed = false;
            event.accepted = true;
            if (previewAvailable && !composing)
                previewToggled();
        }
    }
}
