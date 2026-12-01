import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Uart.Ui 1.0

Item {
    id: panel
    objectName: "sendPanel"
    required property QtObject sender
    property var variableSource: null
    required property int formatIndex
    readonly property bool tuning: formatIndex===2
    property string lastStatus: ""
    property bool lastFailed: false
    property var textHistory: []
    property var hexHistory: []
    property int historyIndex: -1
    property string historyDraft: ""
    property bool restoringHistory: false
    readonly property bool canSend: sender!==null && sender.connected
        && (tuning || input.length>0 || endingCombo.currentValue!=="none")
    readonly property bool intervalValid: intervalInput.acceptableInput
        && Number(intervalInput.text)>0 && Number(intervalInput.text)<=2147483647
    readonly property bool sendEnabled: sendTimer.running || (canSend && (!repeatToggle.checked || intervalValid))
    readonly property string sendLabel: sendTimer.running?"停止":"发送"
    function snapshot() {
        return {mode:formatIndex,text:input.text,ending:endingCombo.currentValue,
                repeat:repeatToggle.checked,intervalMs:intervalInput.text,
                parameters:parameterEditor.snapshotParameters()}
    }

    function restore(config) {
        sendTimer.stop()
        input.text=config.text
        endingCombo.currentIndex=endingCombo.indexOfValue(config.ending)
        repeatToggle.checked=config.repeat
        intervalInput.text=config.intervalMs
        parameterEditor.restoreParameters(config.parameters)
    }

    function historyForCurrentMode() {
        return formatIndex===1 ? hexHistory : textHistory
    }
    function setHistoryForCurrentMode(entries) {
        if(formatIndex===1) hexHistory=entries
        else textHistory=entries
    }
    function rememberSend(payload) {
        if(formatIndex!==0 && formatIndex!==1) return
        let entries=historyForCurrentMode().slice()
        if(entries.length===0 || entries[entries.length-1]!==payload) entries.push(payload)
        if(entries.length>100) entries=entries.slice(entries.length-100)
        setHistoryForCurrentMode(entries)
        historyIndex=-1
    }
    function showHistoryText(value, cursor) {
        restoringHistory=true
        input.text=value
        input.cursorPosition=cursor
        restoringHistory=false
    }
    function historyUp() {
        const entries=historyForCurrentMode()
        if(entries.length===0) return false
        if(historyIndex<0) {
            historyDraft=input.text
            historyIndex=entries.length
        }
        if(historyIndex>0) historyIndex--
        showHistoryText(entries[historyIndex], 0)
        return true
    }
    function historyDown() {
        if(historyIndex<0) return false
        const entries=historyForCurrentMode()
        if(historyIndex<entries.length-1) {
            historyIndex++
            showHistoryText(entries[historyIndex], input.text.length)
        } else {
            historyIndex=-1
            showHistoryText(historyDraft, historyDraft.length)
        }
        return true
    }

    function submit() {
        if(sendTimer.running) {
            sendTimer.stop()
            return
        }
        if(!sendEnabled || !sendOnce()) return
        if(repeatToggle.checked && sender.connected) sendTimer.start(Number(intervalInput.text))
    }
    function sendOnce() {
        if(!canSend) {
            if(sender && sender.connected) {
                lastStatus="请输入发送内容。"
                lastFailed=true
            }
            return false
        }
        let payload=input.text
        if(tuning) {
            const encoded=parameterEditor.encode()
            if(encoded.error) {
                lastStatus=encoded.error
                lastFailed=true
                return false
            }
            payload=encoded.text
        }
        const accepted=sender.sendWithVariables(payload,formatIndex===1,endingCombo.currentValue,
            variableSource ? variableSource.variableValues() : [])
        lastStatus=sender.statusText
        lastFailed=sender.failed
        if(accepted && input.text.length>0) rememberSend(input.text)
        return accepted
    }
    SendTimer {
        id: sendTimer
        onTick: { if(!panel.sendOnce()) stop() }
    }
    onSenderChanged: sendTimer.stop()
    onFormatIndexChanged: {
        sendTimer.stop()
        historyIndex=-1
        panel.lastStatus=""
        panel.lastFailed=false
    }
    Connections {
        target: panel.sender
        function onConnectionChanged() {
            sendTimer.stop()
            panel.lastStatus=""
            panel.lastFailed=false
        }
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 6
        ParameterSendEditor {
            id: parameterEditor
            allowVariableReferences: true
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumWidth: 0; Layout.maximumWidth: panel.width
            visible: panel.tuning
            onSubmitRequested: panel.submit()
        }
        Rectangle {
            visible: !panel.tuning
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumWidth: 0; Layout.maximumWidth: panel.width
            color: Theme.input; border.color: input.activeFocus?Theme.accent:Theme.border; radius: 5
            ScrollView {
                anchors.fill: parent; anchors.margins: 1; clip: true
                TextArea {
                    id: input
                    objectName: "sendInput"
                    textFormat: TextEdit.PlainText; wrapMode: TextEdit.WrapAnywhere; selectByMouse: true
                    placeholderText: panel.formatIndex===1?"AA 01 FF":"输入要发送的内容"
                    color: Theme.text; selectionColor: Theme.selection; selectedTextColor: Theme.selectionText
                    font.family: "monospace"; font.pixelSize: 13; padding: 8
                    background: null
                    persistentSelection: true
                    ContextMenu.menu: null
                    TextEditingMenu { editor: input }
                    onTextChanged: if(!panel.restoringHistory) panel.historyIndex=-1
                    Keys.onPressed: function(event) {
                        if (event.matches(StandardKey.Copy)) input.copy()
                        else if (event.matches(StandardKey.Paste)) input.paste()
                        else if (event.modifiers===Qt.NoModifier && event.key===Qt.Key_Up
                                 && input.text.slice(0,input.cursorPosition).indexOf("\n")<0
                                 && panel.historyUp()) event.accepted=true
                        else if (event.modifiers===Qt.NoModifier && event.key===Qt.Key_Down
                                 && input.text.slice(input.cursorPosition).indexOf("\n")<0
                                 && panel.historyDown()) event.accepted=true
                        else if ((event.key===Qt.Key_Return || event.key===Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier))
                            panel.submit()
                        else return
                        event.accepted=true
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2
            AppButton {
                objectName: "addSendParameter"
                visible: panel.tuning
                text: "+ 参数"; implicitWidth: 48; implicitHeight: 27
                enabled: parameterEditor.canAddParameter
                onClicked: parameterEditor.addParameter()
            }
            SendEndingCombo {
                id: endingCombo
                Layout.minimumWidth: 56; Layout.preferredWidth: 56; Layout.maximumWidth: 56
                leftPadding: 6; rightPadding: 20
                implicitHeight: 27
                currentIndex: 1
            }
            CheckBox {
                id: repeatToggle
                objectName: "timedSendToggle"
                text: "定时发送"; padding: 0; spacing: 3; font.pixelSize: 12
                enabled: !sendTimer.running
            }
            AppTextField {
                id: intervalInput
                objectName: "timedSendInterval"
                Layout.minimumWidth: 40; Layout.preferredWidth: 40; Layout.maximumWidth: 40
                implicitHeight: 27
                leftPadding: 4; rightPadding: 4
                text: "1000"
                Accessible.name: "发送间隔（毫秒）"
                enabled: !sendTimer.running
                selectByMouse: true
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 1; top: 2147483647 }
            }
            Text { text: "ms"; color: Theme.secondary; font.pixelSize: 12 }
            Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }
            AppButton {
                id: sendButton
                objectName: "sendButton"
                text: panel.sendLabel; primary: true; implicitWidth: 46; implicitHeight: 27
                enabled: panel.sendEnabled
                onClicked: panel.submit()
            }
        }
        Text {
            Layout.fillWidth: true; font.pixelSize: 11; elide: Text.ElideRight
            visible: text.length>0
            text: panel.lastStatus
            color: panel.lastFailed?Theme.error:Theme.muted
            HoverHandler { id: statusHover }
            ToolTip.visible: statusHover.hovered; ToolTip.text: text
        }
    }
}
