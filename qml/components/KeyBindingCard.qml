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
            ending: "crlf", dictionaryDraft: "[]"})
    }
    function snapshotBindings() {
        return Array.from({length: bindings.count}, (_, index) => {
            const row = bindings.get(index)
            return {keyCode: row.keyCode, command: row.command, mode: row.mode,
                repeat: row.repeat, intervalMs: row.intervalMs, ending: row.ending,
                parameters: bindingRows.itemAt(index).snapshotParameters()}
        })
    }
    function restoreBindings(rows) {
        bindings.clear()
        for (const row of rows) {
            bindings.append({keyCode: row.keyCode, command: row.command, mode: row.mode ?? (row.hex ? 1 : 0),
                repeat: row.repeat, intervalMs: row.intervalMs, ending: row.ending ?? "crlf",
                dictionaryDraft: JSON.stringify(row.parameters ?? [])})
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
    function send(row) {
        if (sender.sendWithVariables(row.payload, row.mode === 1, row.ending,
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
                        readonly property alias settingsPopup: bindingSettings
                        property bool held: false
                        property string payload: ""
                        function closeSettings() { bindingSettings.close() }
                        function snapshotParameters() {
                            return dictionaryEditor.item ? dictionaryEditor.item.snapshotParameters()
                                : JSON.parse(dictionaryDraft)
                        }
                        function encode() {
                            return dictionaryEditor.item ? dictionaryEditor.item.encode() : {text: command}
                        }
                        function changeMode(nextMode) {
                            if (mode === 2)
                                bindings.setProperty(index, "dictionaryDraft", JSON.stringify(snapshotParameters()))
                            bindings.setProperty(index, "mode", nextMode)
                            card.message = ""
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
                        Connections {
                            target: input
                            function onKeyPressed(key) {
                                if (key !== row.keyCode) return
                                row.held = true
                                if (card.send(row) && card.running && row.repeat)
                                    repeatTimer.start(row.intervalMs)
                            }
                            function onKeyReleased(key) {
                                if (key !== row.keyCode) return
                                row.held = false
                                repeatTimer.stop()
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
                                        Layout.fillWidth: true; spacing: 5
                                        AppTextField {
                                            objectName: "keyBindingCommand_" + row.index
                                            Layout.fillWidth: true; Layout.minimumWidth: 45
                                            implicitHeight: 29
                                            enabled: !card.running
                                            visible: row.mode !== 2
                                            placeholderText: row.mode === 1 ? "HEX，如 AA 01" : "发送内容"
                                            text: row.command
                                            maximumLength: 65536
                                            selectByMouse: true
                                            onTextEdited: bindings.setProperty(row.index, "command", text)
                                        }
                                        Item { Layout.fillWidth: true; visible: row.mode === 2 }
                                        AppButton {
                                            objectName: "addBindingParameter_" + row.index
                                            visible: row.mode === 2
                                            text: "＋ 参数"; implicitHeight: 29
                                            enabled: !card.running && dictionaryEditor.item?.canAddParameter === true
                                            onClicked: dictionaryEditor.item.addParameter()
                                        }

                                    }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 5
                                        ConfigCombo {
                                            objectName: "keyBindingMode_" + row.index
                                            Accessible.name: "发送格式"
                                            Layout.fillWidth: false; Layout.preferredWidth: 74
                                            implicitHeight: 29
                                            enabled: !card.running
                                            model: ["文本", "HEX", "字典"]
                                            currentIndex: row.mode
                                            onActivated: index => row.changeMode(index)
                                        }
                                        SendEndingCombo {
                                            objectName: "keyBindingEnding_" + row.index
                                            Layout.preferredWidth: 88; implicitHeight: 29
                                            enabled: !card.running
                                            currentIndex: model.findIndex(option => option.value === row.ending)
                                            onActivated: index => bindings.setProperty(row.index, "ending", valueAt(index))
                                        }
                                        CheckBox {
                                            text: "连发"; padding: 0; font.pixelSize: 11
                                            enabled: !card.running
                                            checked: row.repeat
                                            onToggled: bindings.setProperty(row.index, "repeat", checked)
                                        }
                                        AppTextField {
                                            id: interval
                                            objectName: "keyBindingInterval_" + row.index
                                            Accessible.name: "连发周期（毫秒）"
                                            Layout.fillWidth: true; Layout.minimumWidth: 44; Layout.maximumWidth: 75
                                            implicitHeight: 29
                                            enabled: !card.running && row.repeat
                                            maximumLength: 5
                                            validator: IntValidator { bottom: 10; top: 60000 }
                                            Binding {
                                                target: interval; property: "text"
                                                when: !interval.activeFocus
                                                value: String(row.intervalMs || "")
                                                restoreMode: Binding.RestoreNone
                                            }
                                            onTextEdited: bindings.setProperty(row.index, "intervalMs",
                                                acceptableInput ? Number(text) : 0)
                                        }
                                        Text { text: "ms"; color: Theme.secondary; font.pixelSize: 11 }
                                    }
                                    Loader {
                                        id: dictionaryEditor
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        visible: active
                                        active: row.mode === 2
                                        enabled: !card.running
                                        sourceComponent: ParameterSendEditor { expandRows: true; allowVariableReferences: true }
                                        onLoaded: item.restoreParameters(JSON.parse(row.dictionaryDraft))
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
                text: card.message || (card.running ? "Esc 停止 · 松键停止连发" : "")
                color: card.message ? Theme.error : Theme.muted
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }
}
