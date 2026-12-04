import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Uart.Ui 1.0

ComponentFrame {
    id: card
    required property QtObject sender
    property var variableSource: null
    required property int instanceId
    property bool running: false
    property int learningRow: -1
    property int reorderTarget: -1
    property var activeBindingSettings: null
    property var popupCoordinator: null
    function closeBindingSettings() { if(activeBindingSettings) activeBindingSettings.close() }
    property string message: ""
    signal runRequested()
    signal stopRequested()
    objectName: "keyBindingCard_" + instanceId
    title: "按键绑定"

    function addBinding() {
        bindings.append({keyCode: 0, command: "", mode: 0, repeat: true, intervalMs: 100,
            ending: "crlf", dictionaryDraft: "[]", releaseEnabled:false, releaseCommand:"",
            releaseMode:0, releaseEnding:"crlf", releaseDictionaryDraft:"[]", releaseRepeat:false, releaseIntervalMs:100, releaseCount:0})
    }
    function snapshotBindings() {
        return Array.from({length: bindings.count}, (_, index) => {
            const row = bindings.get(index)
            return {keyCode: row.keyCode, command: row.command, mode: row.mode,
                repeat: row.repeat, intervalMs: row.intervalMs, ending: row.ending,
                parameters: bindingRows.itemAt(index).snapshotParameters(),
                release:{enabled:row.releaseEnabled,text:row.releaseCommand,mode:row.releaseMode,
                    ending:row.releaseEnding,repeat:row.releaseRepeat,intervalMs:row.releaseIntervalMs,count:row.releaseCount,parameters:bindingRows.itemAt(index).snapshotReleaseParameters()}}
        })
    }
    function restoreBindings(rows) {
        bindings.clear()
        for (const row of rows) {
            bindings.append({keyCode: row.keyCode, command: row.command, mode: row.mode ?? (row.hex ? 1 : 0),
                repeat: row.repeat, intervalMs: row.intervalMs, ending: row.ending ?? "crlf",
                dictionaryDraft: JSON.stringify(row.parameters ?? []),
                releaseEnabled:row.release?.enabled ?? false, releaseCommand:row.release?.text ?? "",
                releaseMode:row.release?.mode ?? 0, releaseEnding:row.release?.ending ?? "crlf",
                releaseDictionaryDraft:JSON.stringify(row.release?.parameters ?? []),
                releaseRepeat:row.release?.repeat ?? false, releaseIntervalMs:Number(row.release?.intervalMs ?? 100), releaseCount:Number(row.release?.count ?? 0)})
        }
    }
    function learnKey(index, key) {
        if (!input.acceptsKey(key)) {
            message = "请选择字母、数字、方向键、空格或 F1–F12"
            return
        }
        for (let i = 0; i < bindings.count; ++i) {
            if (i !== index && bindings.get(i).keyCode === key) {
                message = "该按键已绑定"
                return
            }
        }
        bindings.setProperty(index, "keyCode", key)
        message = ""
        learningRow = -1
    }
    function start() {
        const keys = []
        for (let i = 0; i < bindings.count; ++i) {
            const row = bindings.get(i)
            if (!input.acceptsKey(row.keyCode) || (row.mode !== 2 && row.command.length === 0)
                || (row.repeat && (row.intervalMs < 10 || row.intervalMs > 60000))) {
                message = "请补全第 " + (i + 1) + " 条的按键、指令和周期"
                return
            }
            if (keys.includes(row.keyCode)) {
                message = "同一按键只能绑定一条指令"
                return
            }
            const editor = bindingRows.itemAt(i)
            const encoded = editor.encode()
            if (encoded.error) {
                message = "第 " + (i + 1) + " 条绑定：" + encoded.error
                return
            }
            if(row.releaseEnabled) {
                if(row.releaseRepeat && (row.releaseIntervalMs<10 || row.releaseIntervalMs>60000)) {
                    message="第 "+(i+1)+" 条请填写有效的抬起连发周期（10–60000 ms）"
                    return
                }
                if(row.releaseRepeat && row.releaseCount<0) {
                    message="第 "+(i+1)+" 条请填写有效的抬起发送次数，0 表示无限。"
                    return
                }
                const released=editor.encodeRelease()
                if(released.error) {
                    message="第 "+(i+1)+" 条抬起发送："+released.error
                    return
                }
                editor.releasePayload=released.text
            }
            editor.payload = encoded.text
            editor.closeSettings()
            keys.push(row.keyCode)
        }
        input.keys = keys
        learningRow = -1
        message = ""
        activateForKeyboard()
        runRequested()
    }
    function send(row, released=false) {
        if (sender.sendWithVariables(released ? row.releasePayload : row.payload,
                (released ? row.releaseMode : row.mode)===1,released ? row.releaseEnding : row.ending,
                variableSource ? variableSource.variableValues() : [])) return true
        message = sender.statusText
        stopRequested()
        return false
    }

    ListModel { id: bindings }
    Component.onCompleted: addBinding()

    KeyBindingInput {
        id: input
        window: card.Window.window
        enabled: card.running
        onStopRequested: card.stopRequested()
    }
    Connections {
        target: card.sender
        function onConnectionChanged() {
            if (card.running && !card.sender.connected) card.stopRequested()
        }
    }

    headerActions: [
        AppButton {
            objectName: "runKeyBindings"
            text: card.running ? "停止" : "运行"
            primary: card.running
            implicitWidth: 56; implicitHeight: 29
            enabled: card.running || (card.sender && card.sender.connected && bindings.count > 0)
            onClicked: card.running ? card.stopRequested() : card.start()
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        ScrollView {
            id: bindingList
            Layout.fillWidth: true; Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            Flow {
                id: bindingFlow
                width: bindingList.availableWidth
                spacing: 8
                Repeater {
                    id: bindingRows
                    model: bindings
                    delegate: Rectangle {
                        id: row
                        required property int index
                        required property int keyCode
                        required property string command
                        required property int mode
                        required property string dictionaryDraft
                        required property bool repeat
                        required property int intervalMs
                        required property string ending
                        required property bool releaseEnabled
                        required property string releaseCommand
                        required property int releaseMode
                        required property string releaseEnding
                        required property string releaseDictionaryDraft
                        required property bool releaseRepeat
                        required property int releaseIntervalMs
                        required property int releaseCount
                        property double releaseSent: 0
                        property bool editingRelease: false
                        property string releasePayload: ""
                        readonly property alias settingsPopup: bindingSettings
                        property bool held: false
                        property string payload: ""
                        function closeSettings() { bindingSettings.close() }
                        function snapshotParameters() { return pressEditor.snapshotParameters() }
                        function snapshotReleaseParameters() { return releaseEditor.snapshotParameters() }
                        function encode() { return pressEditor.encode() }
                        function encodeRelease() { return releaseEditor.encode() }
                        function releaseMorePending() { return releaseCount===0 || releaseSent<releaseCount }
                        function sendRelease() {
                            if(!releaseMorePending()) { releaseTimer.stop(); return false }
                            if(!card.send(row,true)) return false
                            ++releaseSent
                            if(!releaseMorePending()) releaseTimer.stop()
                            return true
                        }
                        width: 38; height: 38
                        z: tileGesture.sorting ? 10 : 0
                        objectName: "bindingTile_" + row.index
                        color: held ? Theme.accentSoft : Theme.input
                        radius: 5; border.color: held || card.reorderTarget===row.index ? Theme.accent : Theme.border

                        SendTimer {
                            id: repeatTimer
                            onTick: { if (card.running && row.held) card.send(row) }
                        }
                        SendTimer {
                            id: releaseTimer
                            onTick: {
                                if(!card.running || row.held || !row.releaseEnabled || !row.sendRelease()) stop()
                            }
                        }
                        Connections {
                            target: input
                            function onKeysCanceled() {
                                row.held=false
                                repeatTimer.stop()
                                releaseTimer.stop()
                            }
                            function onKeyPressed(key) {
                                if (key !== row.keyCode) return
                                releaseTimer.stop()
                                row.held = true
                                if (card.send(row) && card.running && row.repeat)
                                    repeatTimer.start(row.intervalMs)
                            }
                            function onKeyReleased(key) {
                                if (key !== row.keyCode) return
                                const wasHeld=row.held
                                row.held = false
                                repeatTimer.stop()
                                if(wasHeld && card.running && row.releaseEnabled && card.sender.connected) {
                                    row.releaseSent=0
                                    if(row.sendRelease() && card.running && row.releaseRepeat && row.releaseMorePending())
                                        releaseTimer.start(row.releaseIntervalMs)
                                }
                            }
                            function onKeyCanceled(key) {
                                if(key!==row.keyCode) return
                                row.held=false
                                repeatTimer.stop()
                                releaseTimer.stop()
                            }
                        }

                        AppButton {
                            id: keyButton
                            objectName: "learnBindingKey_" + row.index
                            text: card.learningRow === row.index ? "按键" : row.keyCode===Qt.Key_Left ? "←"
                                : row.keyCode===Qt.Key_Right ? "→" : row.keyCode===Qt.Key_Up ? "↑"
                                : row.keyCode===Qt.Key_Down ? "↓" : input.keyName(row.keyCode) || "绑键"
                            enabled: !card.running
                            anchors.fill: parent
                            font.pixelSize: 13
                            transform: Translate {
                                x: tileGesture.sorting ? tileGesture.delta.x : 0
                                y: tileGesture.sorting ? tileGesture.delta.y : 0
                            }
                            primary: row.held || card.learningRow === row.index
                            onClicked: {
                                card.learningRow = row.index
                                forceActiveFocus()
                            }
                            onActiveFocusChanged: {
                                if (!activeFocus && card.learningRow === row.index)
                                    card.learningRow = -1
                            }
                            Keys.priority: Keys.BeforeItem
                            Keys.onPressed: event => {
                                if (card.learningRow !== row.index) return
                                event.accepted = true
                                if (event.isAutoRepeat) return
                                if (event.key === Qt.Key_Escape) card.learningRow = -1
                                else if (!(event.modifiers & ~Qt.KeypadModifier))
                                    card.learnKey(row.index, event.key)
                            }
                        }

                        MouseArea {
                            id: tileGesture
                            objectName: "bindingTileGesture_" + row.index
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            hoverEnabled: true
                            preventStealing: (pressedButtons & Qt.LeftButton)!==0
                            cursorShape: sorting ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            property bool sorting: false
                            property bool wasDragged: false
                            property point origin
                            property point delta: Qt.point(0,0)
                            onPressed: function(mouse) {
                                wasDragged = false
                                origin = Qt.point(mouse.x,mouse.y)
                                delta = Qt.point(0,0)
                                if(mouse.button===Qt.LeftButton && card.running) mouse.accepted=false
                            }
                            onPositionChanged: function(mouse) {
                                if(!(pressedButtons & Qt.LeftButton) || card.running) return
                                delta=Qt.point(mouse.x-origin.x,mouse.y-origin.y)
                                if(!sorting) {
                                    if(Math.abs(delta.x)+Math.abs(delta.y)<8) return
                                    wasDragged=true
                                    sorting=true
                                    card.learningRow=-1
                                }
                                const point=mapToItem(bindingFlow,mouse.x,mouse.y)
                                const target=bindingFlow.childAt(point.x,point.y)
                                card.reorderTarget=target && target.index!==undefined ? target.index : -1
                            }
                            onReleased: function(mouse) {
                                if(!sorting) return
                                const from=row.index, to=card.reorderTarget
                                sorting=false
                                card.reorderTarget=-1
                                if(to>=0 && from!==to) bindings.move(from,to,1)
                            }
                            onCanceled: { sorting=false; card.reorderTarget=-1 }
                            onClicked: function(mouse) {
                                if(wasDragged) return
                                if(mouse.button===Qt.RightButton) bindingSettings.open()
                                else if(!card.running) keyButton.clicked()
                            }
                        }
                        HoverHandler { id: tileHover }
                        ToolButton {
                            objectName: "deleteBinding_" + row.index
                            anchors.top: parent.top; anchors.right: parent.right
                            width: 16; height: 16; padding: 0
                            z: 2
                            text: "×"; font.pixelSize: 12
                            visible: tileHover.hovered && !tileGesture.sorting && !card.running
                            Accessible.name: "删除绑定"
                            background: Rectangle { color: Theme.surface; radius: 4; border.color: Theme.border }
                            onClicked: {
                                bindingSettings.close()
                                card.learningRow=-1
                                bindings.remove(row.index)
                            }
                        }

                        Popup {
                            id: bindingSettings
                            objectName: "bindingSettings_" + row.index
                            parent: Overlay.overlay
                            width: Math.min(420, card.Window.window ? card.Window.window.width-24 : 420)
                            implicitHeight: Math.min(form.implicitHeight+20, card.Window.window ? card.Window.window.height-40 : 600)
                            padding: 10
                            focus: true
                            exit: Transition {}
                            onAboutToShow: {
                                if(card.activeBindingSettings && card.activeBindingSettings!==bindingSettings)
                                    card.activeBindingSettings.close()
                                card.activeBindingSettings=bindingSettings
                                if(card.popupCoordinator) card.popupCoordinator.claimBindingSettings(card)
                                card.learningRow = -1
                                const point = row.mapToItem(parent, 0, row.height+4)
                                x = Math.max(12,Math.min(point.x,parent.width-width-12))
                                y = Math.max(12,Math.min(point.y,parent.height-height-12))
                            }
                            onClosed: {
                                if(card.activeBindingSettings===bindingSettings) {
                                    card.activeBindingSettings=null
                                    if(card.popupCoordinator) card.popupCoordinator.releaseBindingSettings(card)
                                }
                            }
                            background: Rectangle { color: Theme.surface; border.color: Theme.border; radius: 7 }
                            contentItem: ScrollView {
                                id: settingsScroll
                                clip: true
                                contentWidth: availableWidth
                                ColumnLayout {
                                    id: form
                                    width: settingsScroll.availableWidth
                                    spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true
                                        AppButton {
                                            objectName: "keyPressTab_"+row.index
                                            text: "按下发送"; implicitHeight: 29
                                            primary: !row.editingRelease
                                            onClicked: row.editingRelease=false
                                        }
                                        AppButton {
                                            objectName: "keyReleaseTab_"+row.index
                                            text: "抬起发送"; implicitHeight: 29
                                            primary: row.editingRelease
                                            onClicked: row.editingRelease=true
                                        }
                                    }
                                    CheckBox {
                                        objectName: "enableKeyRelease_"+row.index
                                        visible: row.editingRelease
                                        text: "启用抬起发送"
                                        enabled: !card.running
                                        checked: row.releaseEnabled
                                        onToggled: bindings.setProperty(row.index,"releaseEnabled",checked)
                                    }
                                    KeyBindingActionEditor {
                                        id: pressEditor
                                        objectName: "bindingPressEditor_"+row.index
                                        Layout.fillWidth: true
                                        visible: !row.editingRelease
                                        enabled: !card.running
                                        binding: row; bindingsModel: bindings
                                    }
                                    KeyBindingActionEditor {
                                        id: releaseEditor
                                        objectName: "bindingReleaseEditor_"+row.index
                                        Layout.fillWidth: true
                                        visible: row.editingRelease
                                        enabled: !card.running && row.releaseEnabled
                                        binding: row; bindingsModel: bindings; releaseAction: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            AppButton {
                text: "＋ 绑定"; implicitHeight: 27
                enabled: !card.running && bindings.count < 24
                onClicked: card.addBinding()
            }
            Text {
                Layout.fillWidth: true
                text: card.message || (card.running ? "Esc 停止 · 按下/抬起分别发送" : "")
                color: card.message ? Theme.error : Theme.muted
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }
}
