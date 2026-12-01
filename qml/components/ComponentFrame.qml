import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Shared chrome and geometry gestures for every workspace component.
Rectangle {
    id: frame
    property string title: "组件"
    property int titleLabelWidth: 0
    property bool maximized: false
    property bool selected: false
    property bool pasteAvailable: false
    property bool compactBody: false
    default property alias content: body.data
    property alias headerActions: extraActions.data
    signal activated()
    signal moveRequested(real dx,real dy)
    signal restoreForDragRequested(real ratio,real offsetY,real sceneX,real sceneY)
    signal resizeRequested(string edges,real dx,real dy)
    signal maximizeRequested()
    signal removeRequested()
    signal copyRequested()
    signal pasteRequested()
    color: Theme.surface; radius: 8
    border.color: selected?Theme.accent:Theme.border
    function activateForKeyboard() {
        forceActiveFocus(Qt.MouseFocusReason)
        activated()
    }
    TapHandler {
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: { if(pressed) frame.activated() }
    }
    // Consume presses on blank space and disabled controls before they reach a lower card.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: frame.activateForKeyboard()
        onClicked: function(mouse) {
            if (mouse.button!==Qt.RightButton) return
            componentMenu.x=mouse.x
            componentMenu.y=mouse.y
            componentMenu.open()
        }
    }
    Menu {
        id: componentMenu
        objectName: "componentContextMenu"
        parent: frame
        MenuItem {
            objectName: "copyComponentAction"
            text: "复制"
            onTriggered: frame.copyRequested()
        }
        MenuItem {
            objectName: "pasteComponentAction"
            text: "粘贴"
            enabled: frame.pasteAvailable
            onTriggered: Qt.callLater(frame.pasteRequested)
        }
        MenuItem {
            objectName: "deleteComponentAction"
            text: "删除"
            onTriggered: Qt.callLater(frame.removeRequested)
        }
    }
    Item {
        id: header; x: 10; y: 8; width: parent.width-20; height: 30
        readonly property real titleWidth: Math.max(0, actions.x - 8)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: frame.titleLabelWidth > 0 ? Math.min(header.titleWidth, frame.titleLabelWidth) : header.titleWidth
            horizontalAlignment: frame.titleLabelWidth > 0 ? Text.AlignRight : Text.AlignLeft
            elide: Text.ElideRight
            text: frame.title; font.bold: true; color: Theme.text
        }
        MouseArea {
            objectName: "componentMoveHandle"
            height: parent.height; width: header.titleWidth
            preventStealing: true; cursorShape: pressed?Qt.ClosedHandCursor:Qt.OpenHandCursor
            property point lastPosition
            property point pressPosition
            property real pressRatio: 0
            property real pressOffsetY: 0
            onPressed: function(mouse) {
                lastPosition=mapToItem(null,mouse.x,mouse.y)
                pressPosition=lastPosition
                pressRatio=(mouse.x+header.x)/frame.width
                pressOffsetY=mouse.y+header.y
                frame.activateForKeyboard()
            }
            onPositionChanged: function(mouse) {
                if(!pressed) return
                const position=mapToItem(null,mouse.x,mouse.y)
                if(frame.maximized) {
                    if(Math.abs(position.x-pressPosition.x)+Math.abs(position.y-pressPosition.y)<12) return
                    lastPosition=position
                    frame.restoreForDragRequested(pressRatio,pressOffsetY,position.x,position.y)
                    return
                }
                const dx=position.x-lastPosition.x, dy=position.y-lastPosition.y
                // Moving the card can synchronously deliver another position event.
                // Save the pointer in window coordinates before changing geometry.
                lastPosition=position
                if(dx!==0 || dy!==0) frame.moveRequested(dx,dy)
            }
            onDoubleClicked: frame.maximizeRequested()
        }
        RowLayout {
            id: actions; anchors.right: parent.right; height: parent.height; spacing: 4
            RowLayout { id: extraActions; spacing: 4 }
            ToolButton {
                text: frame.maximized?"❐":"□"; implicitWidth: 28; implicitHeight: 29
                Accessible.name: frame.maximized?"还原组件":"最大化组件"
                onClicked: { frame.activated(); frame.maximizeRequested() }
            }
            ToolButton {
                text: "×"; implicitWidth: 28; implicitHeight: 29; Accessible.name: "删除组件"
                onClicked: frame.removeRequested()
            }
        }
    }
    Item {
        id: body; anchors.left: parent.left; anchors.right: parent.right
        anchors.top: header.bottom; anchors.bottom: parent.bottom
        anchors.leftMargin: 10; anchors.rightMargin: 10
        anchors.topMargin: compactBody ? 6 : 10; anchors.bottomMargin: compactBody ? 6 : 10
    }
    Repeater {
        model: ["l","r","t","b","lt","rt","lb","rb"]
        MouseArea {
            required property string modelData
            objectName: "componentResize_"+modelData
            z: 30; visible: !frame.maximized; preventStealing: true
            readonly property bool corner: modelData.length===2
            x: modelData.includes("l")?0:modelData.includes("r")?frame.width-8:8
            y: modelData.includes("t")?0:modelData.includes("b")?frame.height-8:8
            width: corner || modelData==="l" || modelData==="r"?8:frame.width-16
            height: corner || modelData==="t" || modelData==="b"?8:frame.height-16
            cursorShape: corner?(modelData==="lt" || modelData==="rb"?Qt.SizeFDiagCursor:Qt.SizeBDiagCursor):(modelData==="l" || modelData==="r"?Qt.SizeHorCursor:Qt.SizeVerCursor)
            property point lastPosition
            onPressed: function(mouse) { lastPosition=mapToItem(null,mouse.x,mouse.y); frame.activateForKeyboard() }
            onPositionChanged: function(mouse) {
                if(!pressed) return
                const position=mapToItem(null,mouse.x,mouse.y)
                const dx=position.x-lastPosition.x, dy=position.y-lastPosition.y
                lastPosition=position
                if(dx!==0 || dy!==0) frame.resizeRequested(modelData,dx,dy)
            }
        }
    }
}
