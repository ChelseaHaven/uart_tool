import QtQuick
import QtQuick.Layouts

ComponentFrame {
    id: card
    required property int instanceId
    objectName: "globalVariablesCard_" + instanceId
    title: "全局变量"

    function snapshotVariables() { return editor.snapshotParameters() }
    function restoreVariables(values) { editor.restoreParameters(values) }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        ParameterSendEditor {
            id: editor
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumWidth: 0
            numericVariables: true
        }
        RowLayout {
            Layout.fillWidth: true
            AppButton {
                objectName: "addGlobalVariable"
                text: "＋ 变量"; implicitHeight: 27
                enabled: editor.canAddParameter
                onClicked: editor.addParameter()
            }
            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: "发送时用 ${speed} 引用"
                color: Theme.muted; font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }
}
