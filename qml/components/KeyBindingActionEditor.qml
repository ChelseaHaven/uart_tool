import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: action
    required property var binding
    required property var bindingsModel
    property bool releaseAction: false
    readonly property int mode: releaseAction ? binding.releaseMode : binding.mode
    readonly property string command: releaseAction ? binding.releaseCommand : binding.command
    readonly property string ending: releaseAction ? binding.releaseEnding : binding.ending
    readonly property string dictionaryDraft: releaseAction ? binding.releaseDictionaryDraft : binding.dictionaryDraft
    readonly property bool continuous: releaseAction ? binding.releaseRepeat : binding.repeat
    readonly property int intervalMs: releaseAction ? binding.releaseIntervalMs : binding.intervalMs
    spacing: 5
    function setRole(name,value) {
        const role=releaseAction ? "release"+name[0].toUpperCase()+name.slice(1) : name
        bindingsModel.setProperty(binding.index,role,value)
    }
    function snapshotParameters() {
        return dictionaryEditor.item ? dictionaryEditor.item.snapshotParameters() : JSON.parse(dictionaryDraft)
    }
    function encode() {
        if(mode===2) return dictionaryEditor.item ? dictionaryEditor.item.encode() : {error:"请配置字典参数。"}
        return command.length ? {text:command} : {error:"请输入发送内容。"}
    }
    function changeMode(nextMode) {
        if(mode===2) setRole("dictionaryDraft",JSON.stringify(snapshotParameters()))
        setRole("mode",nextMode)
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 5
        AppTextField {
            objectName: "keyBinding"+(action.releaseAction?"Release":"")+"Command_"+action.binding.index
            Layout.fillWidth: true; Layout.minimumWidth: 45
            implicitHeight: 29
            visible: action.mode !== 2
            placeholderText: action.mode === 1 ? "HEX，如 AA 01" : "发送内容"
            text: action.command
            maximumLength: 65536
            selectByMouse: true
            onTextEdited: action.setRole("command",text)
        }
        Item { Layout.fillWidth: true; visible: action.mode === 2 }
        AppButton {
            objectName: (action.releaseAction?"addReleaseBindingParameter_":"addBindingParameter_")+action.binding.index
            visible: action.mode === 2
            text: "＋ 参数"; implicitHeight: 29
            enabled: dictionaryEditor.item?.canAddParameter === true
            onClicked: dictionaryEditor.item.addParameter()
        }

    }
    RowLayout {
        Layout.fillWidth: true; spacing: 5
        ConfigCombo {
            objectName: "keyBinding"+(action.releaseAction?"Release":"")+"Mode_"+action.binding.index
            Accessible.name: "发送格式"
            Layout.fillWidth: false; Layout.preferredWidth: 74
            implicitHeight: 29
            model: ["文本", "HEX", "字典"]
            currentIndex: action.mode
            onActivated: index => action.changeMode(index)
        }
        SendEndingCombo {
            objectName: "keyBinding"+(action.releaseAction?"Release":"")+"Ending_"+action.binding.index
            Layout.preferredWidth: 88; implicitHeight: 29
            currentIndex: model.findIndex(option => option.value === action.ending)
            onActivated: index => action.setRole("ending",valueAt(index))
        }
        CheckBox {
            objectName: "keyBinding"+(action.releaseAction?"Release":"")+"Repeat_"+action.binding.index
            text: "连发"; padding: 0; font.pixelSize: 11
            checked: action.continuous
            onToggled: action.setRole("repeat",checked)
        }
        AppTextField {
            id: interval
            objectName: "keyBinding"+(action.releaseAction?"Release":"")+"Interval_"+action.binding.index
            Accessible.name: "连发周期（毫秒）"
            Layout.fillWidth: true; Layout.minimumWidth: 44; Layout.maximumWidth: 75
            implicitHeight: 29
            enabled: action.continuous
            maximumLength: 5
            validator: IntValidator { bottom: 10; top: 60000 }
            Binding {
                target: interval; property: "text"
                when: !interval.activeFocus
                value: String(action.intervalMs || "")
                restoreMode: Binding.RestoreNone
            }
            onTextEdited: action.setRole("intervalMs",
                acceptableInput ? Number(text) : 0)
        }
        Text { text: "ms"; color: Theme.secondary; font.pixelSize: 11 }
    }
    RowLayout {
        visible: action.releaseAction
        Layout.fillWidth: true
        spacing: 5
        Text { text: "发送次数"; color: Theme.secondary }
        AppTextField {
            id: releaseCountInput
            objectName: action.releaseAction ? "keyBindingReleaseCount_"+action.binding.index : ""
            Layout.preferredWidth: 76; Layout.minimumWidth: 52
            implicitHeight: 29
            enabled: action.continuous
            selectByMouse: true; maximumLength: 10
            Accessible.name: "抬起发送次数，0为无限"
            validator: IntValidator { bottom: 0; top: 2147483647 }
            Binding {
                target: releaseCountInput; property: "text"
                when: action.releaseAction && !releaseCountInput.activeFocus
                value: String(action.releaseAction ? action.binding.releaseCount : 0)
                restoreMode: Binding.RestoreNone
            }
            onTextEdited: action.setRole("count",acceptableInput ? Number(text) : -1)
        }
        Text {
            Layout.fillWidth: true
            text: action.continuous ? "0 = 无限" : "不连发时发送 1 次"
            color: Theme.muted; font.pixelSize: 11
        }
    }
    Loader {
        id: dictionaryEditor
        Layout.fillWidth: true
        Layout.preferredHeight: item ? item.implicitHeight : 0
        visible: active
        active: action.mode === 2
        sourceComponent: ParameterSendEditor { expandRows: true; allowVariableReferences: true }
        onLoaded: item.restoreParameters(JSON.parse(action.dictionaryDraft))
    }
}
