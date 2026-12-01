import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: editor
    signal submitRequested()
    property bool expandRows: false
    property bool numericVariables: false
    property bool allowVariableReferences: false
    implicitHeight: parameterRows.height
    readonly property bool canAddParameter: parameters.count<32

    function snapshotParameters() {
        const result=[]
        for(let i=0;i<parameters.count;++i) {
            const row=parameters.get(i)
            result.push({name:row.keyText,value:boundedValue(row.valueText,row.minimumText,row.maximumText),
                step:row.stepText,minimum:row.minimumText,maximum:row.maximumText})
        }
        return result
    }

    function restoreParameters(rows) {
        if(rows.length===0) return
        parameters.clear()
        for(const row of rows) {
            const minimum=row.minimum ?? ""
            const maximum=row.maximum ?? ""
            parameters.append({keyText:row.name,valueText:boundedValue(row.value,minimum,maximum),
                stepText:row.step,minimumText:minimum,maximumText:maximum})
        }
    }

    function addParameter() {
        if(!canAddParameter) return
        parameters.append({keyText:"",valueText:"",stepText:"0.1",minimumText:"",maximumText:""})
        if (!expandRows)
            Qt.callLater(function() { rows.contentY=Math.max(0,rows.contentHeight-rows.height) })
    }

    ListModel {
        id: parameters
        ListElement { keyText: ""; valueText: ""; stepText: "0.1"; minimumText: ""; maximumText: "" }
    }

    function isNumber(text) {
        return /^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/.test(text) && Number.isFinite(Number(text))
    }

    function boundedValue(text, minimum, maximum) {
        if (!isNumber(text.trim())) return text
        const number=Number(text)
        if (minimum && number<Number(minimum)) return minimum
        if (maximum && number>Number(maximum)) return maximum
        return text
    }

    function encode() {
        const names=new Set()
        const pairs=[]
        for(let index=0;index<parameters.count;++index) {
            const parameter=parameters.get(index)
            const name=parameter.keyText.trim()
            const value=parameter.valueText.trim()
            const row=index+1
            if(!name || /[:,{}'"\x00-\x1f\x7f-\x9f]/.test(name))
                return {error:"第 "+row+" 行请填写有效参数名。"}
            if(names.has(name)) return {error:"参数名重复："+name}
            const reference=allowVariableReferences && /^[+-]?\$\{[A-Za-z_][A-Za-z0-9_]{0,63}\}$/.test(value)
            if(!isNumber(value) && !reference)
                return {error:"第 "+row+" 行请输入有效数值" + (allowVariableReferences ? "或变量引用。" : "。")}
            names.add(name)
            pairs.push(name+":"+boundedValue(value,parameter.minimumText,parameter.maximumText))
        }
        return {text:pairs.join(",")}
    }

    component RangeInput: AppTextField {
        Layout.fillWidth: true
        maximumLength: 48
        placeholderText: "不限"
        selectByMouse: true
        color: Theme.text
        readonly property bool valid: !text.trim() || editor.isNumber(text.trim())
    }

    component ParameterValue: AppTextField {
        id: value
        required property string stepText
        required property string minimumText
        required property string maximumText
        property bool wheelArmed: false
        signal valueAdjusted(string nextValue)
        signal settingsChangedByUser(string step, string minimum, string maximum)
        placeholderText: editor.allowVariableReferences ? "数值或 ${speed}" : "数值"
        validator: editor.numericVariables ? numericValidator : null
        RegularExpressionValidator {
            id: numericValidator
            regularExpression: /^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/
        }
        Accessible.name: editor.numericVariables ? "变量数值" : "参数数值"
        selectByMouse: true
        maximumLength: editor.allowVariableReferences ? 67 : 48
        color: Theme.text
        ToolTip.visible: hovered && !stepPopup.opened
        ToolTip.text: "点击后滚轮调整 · 右键设置步长和范围"
        onActiveFocusChanged: { if(!activeFocus) wheelArmed=false }
        editingActionText: "设置步长和范围…"
        onEditingActionRequested: stepPopup.open()
        onEditingFinished: {
            const next=editor.boundedValue(text,minimumText,maximumText)
            if (next!==text) valueAdjusted(next)
        }

        function adjust(clicks) {
            const current=text.trim()
            if(current && !editor.isNumber(current)) return
            const next=Number(current)+clicks*Number(stepText)
            const minimum=minimumText ? Number(minimumText) : -Infinity
            const maximum=maximumText ? Number(maximumText) : Infinity
            const bounded=Math.max(minimum,Math.min(maximum,next))
            if (Number.isFinite(bounded))
                valueAdjusted(editor.boundedValue(String(Number(bounded.toPrecision(15))),minimumText,maximumText))
        }

        WheelHandler {
            target: null
            enabled: value.activeFocus && value.wheelArmed
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real pendingSteps: 0
            onEnabledChanged: { if(!enabled) pendingSteps=0 }
            onWheel: function(event) {
                const steps=event.angleDelta.y?event.angleDelta.y/120:event.pixelDelta.y/40
                pendingSteps+=steps
                const clicks=Math.trunc(pendingSteps)
                if(clicks!==0) {
                    pendingSteps-=clicks
                    value.adjust(clicks)
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            z: 1
            acceptedButtons: Qt.LeftButton
            onPressed: function(event) {
                value.wheelArmed=true
                event.accepted=false
            }
        }
        Keys.onReturnPressed: function(event) {
            if(event.modifiers & Qt.ControlModifier) editor.submitRequested()
            else event.accepted=false
        }
        Keys.onEnterPressed: function(event) {
            if(event.modifiers & Qt.ControlModifier) editor.submitRequested()
            else event.accepted=false
        }

        Popup {
            id: stepPopup
            objectName: "parameterStepPopup"
            parent: value
            width: 250
            x: value.width-width; y: value.height+4
            focus: true
            padding: 10
            readonly property bool validRange: minimumInput.valid && maximumInput.valid
                && (!minimumInput.text.trim() || !maximumInput.text.trim()
                    || Number(minimumInput.text)<=Number(maximumInput.text))
            onAboutToShow: {
                stepInput.text=value.stepText
                minimumInput.text=value.minimumText
                maximumInput.text=value.maximumText
            }
            onOpened: { stepInput.forceActiveFocus(); stepInput.selectAll() }
            function applySettings() {
                if (!stepInput.validStep || !validRange) return
                value.settingsChangedByUser(stepInput.text.trim(),minimumInput.text.trim(),maximumInput.text.trim())
                close()
            }
            background: Rectangle { color: Theme.surface; border.color: Theme.border; radius: 7 }

            contentItem: GridLayout {
                columns: 2; rowSpacing: 6; columnSpacing: 8
                Text { text: "步长"; color: Theme.text }
                RangeInput {
                    id: stepInput
                    objectName: "parameterStepInput"
                    Accessible.name: "滚轮步长"
                    placeholderText: ""
                    readonly property bool validStep: editor.isNumber(text.trim()) && Number(text)>0
                    onAccepted: stepPopup.applySettings()
                }
                Text { text: "最小值"; color: Theme.text }
                RangeInput { id: minimumInput; objectName: "parameterMinimumInput"; Accessible.name: "最小值"; onAccepted: stepPopup.applySettings() }
                Text { text: "最大值"; color: Theme.text }
                RangeInput { id: maximumInput; objectName: "parameterMaximumInput"; Accessible.name: "最大值"; onAccepted: stepPopup.applySettings() }
                Text {
                    visible: !stepPopup.validRange
                    Layout.columnSpan: 2
                    text: "请输入有效范围，最小值不能大于最大值。"
                    color: Theme.error; font.pixelSize: 11
                }
                AppButton {
                    Layout.columnSpan: 2; Layout.alignment: Qt.AlignRight
                    text: "确定"; implicitWidth: 58; implicitHeight: 30
                    enabled: stepInput.validStep && stepPopup.validRange
                    onClicked: stepPopup.applySettings()
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 4
        Flickable {
            id: rows
            objectName: "sendParameterRows"
            Layout.fillWidth: true; Layout.fillHeight: true
            contentWidth: width; contentHeight: parameterRows.height
            clip: true
            interactive: !editor.expandRows
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: parameterRows
                width: rows.width-(rows.contentHeight>rows.height?12:0)
                spacing: 5
                Repeater {
                    model: parameters
                    RowLayout {
                        id: row
                        required property int index
                        required property string keyText
                        required property string valueText
                        required property string stepText
                        required property string minimumText
                        required property string maximumText
                        width: parameterRows.width; height: 32; spacing: 5
                        Text {
                            Layout.preferredWidth: 20
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignRight
                            text: row.index+1
                            font.pixelSize: 12
                            color: Theme.muted
                        }
                        AppTextField {
                            objectName: "parameterName_"+row.index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.fillHeight: true
                            text: row.keyText
                            placeholderText: editor.numericVariables ? "变量名，如 speed" : "参数名，如 kp"
                            Accessible.name: editor.numericVariables ? "变量名" : "参数名"
                            validator: editor.numericVariables ? variableNameValidator : null
                            RegularExpressionValidator {
                                id: variableNameValidator
                                regularExpression: /^[A-Za-z_][A-Za-z0-9_]{0,63}$/
                            }
                            selectByMouse: true
                            maximumLength: 64
                            color: Theme.text
                            onTextEdited: parameters.setProperty(row.index,"keyText",text)
                        }
                        ParameterValue {
                            objectName: "parameterValue_"+row.index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.fillHeight: true
                            text: row.valueText
                            stepText: row.stepText
                            minimumText: row.minimumText; maximumText: row.maximumText
                            onTextEdited: parameters.setProperty(row.index,"valueText",text)
                            onValueAdjusted: function(next) { parameters.setProperty(row.index,"valueText",next) }
                            onSettingsChangedByUser: function(step, minimum, maximum) {
                                parameters.set(row.index,{stepText:step,minimumText:minimum,maximumText:maximum,
                                    valueText:editor.boundedValue(text,minimum,maximum)})
                            }
                        }
                        ToolButton {
                            objectName: "moveSendParameterUp_"+row.index
                            implicitWidth: 25; implicitHeight: 30
                            visible: parameters.count>1
                            enabled: row.index>0
                            text: "↑"; Accessible.name: "上移参数"
                            onClicked: parameters.move(row.index,row.index-1,1)
                        }
                        ToolButton {
                            implicitWidth: 25; implicitHeight: 30
                            visible: parameters.count>1
                            text: "×"; Accessible.name: "删除参数"
                            onClicked: parameters.remove(row.index)
                        }
                    }
                }
            }
        }
    }
}
