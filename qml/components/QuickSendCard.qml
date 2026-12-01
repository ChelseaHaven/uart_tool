import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ComponentFrame {
    id: card
    required property QtObject sender
    property var variableSource: null
    required property int instanceId
    objectName: "quickSendCard_"+instanceId
    title: "快捷发送"
    compactBody: true
    readonly property int minimumCardWidth: format.currentIndex===2 ? 320 : 280
    headerActions: [
        ConfigCombo {
            id: format
            objectName: "sendMode"
            Accessible.name: "发送格式"
            Layout.fillWidth: false
            Layout.preferredWidth: 86
            implicitHeight: 29
            model: ["文本","HEX","字典"]
            currentIndex: 0
        }
    ]

    SendPanel {
        id: sendEditor
        anchors.fill: parent
        sender: card.sender
        variableSource: card.variableSource
        formatIndex: format.currentIndex
    }

    function snapshotSend() { return sendEditor.snapshot() }
    function restoreSend(config) {
        format.currentIndex=config.mode
        sendEditor.restore(config)
    }
}
