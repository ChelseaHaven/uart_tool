import QtQuick
import QtQuick.Controls

TextEdit {
    id: editor
    readonly property bool selecting: selectionPress.active
    readonly property bool hasSelection: selectionStart!==selectionEnd
    readonly property bool copyMenuOpen: copyMenu.visible

    readOnly: true
    selectByMouse: true
    persistentSelection: true
    selectionColor: Theme.selection
    selectedTextColor: Theme.selectionText
    wrapMode: TextEdit.WrapAnywhere
    textFormat: TextEdit.PlainText
    color: Theme.text
    font.family: "monospace"

    PointHandler {
        id: selectionPress
        acceptedButtons: Qt.LeftButton
    }
    function containsCopyMenuPoint(item, point) {
        return copyMenuOpen && copyMenu.contentItem.contains(copyMenu.contentItem.mapFromItem(item, point))
    }

    ContextMenu.menu: null
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        cursorShape: Qt.IBeamCursor
        onClicked: function(mouse) {
            if (!editor.hasSelection) return
            const position = mapToItem(copyMenu.parent, mouse.x, mouse.y)
            copyMenu.x = position.x
            copyMenu.y = position.y
            copyMenu.open()
        }
    }
    Menu {
        id: copyMenu
        parent: editor.Overlay.overlay || editor
        popupType: Popup.Item
        margins: 4
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        width: 116
        MenuItem {
            objectName: "copyReceiveText"
            text: "复制"
            enabled: editor.hasSelection
            onTriggered: editor.copy()
        }
    }
}
