import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs as Files
import Uart.Ui 1.0

ComponentFrame {
    id: card
    required property var series
    required property int instanceId
    property bool paused: false
    property bool focusEnabled: true
    property var referenceLines: [{enabled:true,value:0}]
    readonly property alias referenceSettingsPopup: referenceMenu
    function editReferenceLine(index, enabled, value) {
        const lines=referenceLines.slice()
        lines[index]={enabled:enabled,value:value}
        referenceLines=lines
    }
    function removeReferenceLine(index) {
        referenceLines=referenceLines.filter((line,i)=>i!==index)
    }
    function settingsContainPoint(popup, source, position) {
        if(!popup.visible) return false
        const point=popup.contentItem.mapFromItem(source,position)
        return point.x>=-popup.leftPadding && point.y>=-popup.topPadding
            && point.x<=popup.contentItem.width+popup.rightPadding
            && point.y<=popup.contentItem.height+popup.bottomPadding
    }
    TapHandler {
        parent: card.Window.window ? card.Window.window.Overlay.overlay : card
        enabled: parameters.visible
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: {
            if(pressed && !card.settingsContainPoint(parameters,parent,point.position)
                && !card.settingsContainPoint(referenceMenu,parent,point.position)) {
                referenceMenu.close()
                parameters.close()
            }
        }
    }
    readonly property var channels: series ? series.channels : []
    property var selectedKeys: []
    property var exportKeys: []
    readonly property alias exportParameterPopup: exportParameters
    function openExportParameters() {
        exportKeys=exportKeys.filter(key=>series.hasChannel(key))
        if(exportKeys.length===0)
            exportKeys=selectedKeys.length ? selectedKeys.slice() : channels.map(channel=>channel.key)
        exportParameters.open()
    }
    function toggleExportChannel(key,checked) {
        const keys=exportKeys.filter(value=>value!==key)
        if(checked) keys.push(key)
        exportKeys=keys
    }
    property string exportNotice: ""
    property bool exportBusy: false
    property var activeExportDialog: null
    function openExportDialog() {
        if(activeExportDialog || exportBusy) return
        const owner=card.Window.window
        activeExportDialog=exportDialogFactory.createObject(card, {parentWindow: owner})
        // Finish the button's press/release before showing a native window.
        Qt.callLater(function() {
            if(card.activeExportDialog) card.activeExportDialog.open()
        })
    }
    function releaseExportDialog(dialog) {
        Qt.callLater(function() {
            if(card.activeExportDialog===dialog) card.activeExportDialog=null
            dialog.destroy()
        })
    }
    objectName: "timePlotCard_"+instanceId
    title: "时序图"
    titleLabelWidth: plot.yLabelWidth
    function toggleChannel(key,checked) {
        let keys=selectedKeys.filter(k=>k!==key)
        if(checked && keys.length<8) keys.push(key)
        selectedKeys=keys
    }
    function nameFor(key) {
        if(!series) return key
        const channel=series.channels.find(c=>c.key===key)
        return channel?channel.name:key
    }
    headerActions: [
        Text {
            visible: plot.selecting && plot.hasSelection
            text: plot.selectionLabel
            color: Theme.secondary; font.pixelSize: 11
            Layout.maximumWidth: Math.max(35,card.width-310)
            elide: Text.ElideRight
            HoverHandler { id: durationHover }
            ToolTip.visible: durationHover.hovered
            ToolTip.text: text
        },
        AppButton {
            visible: plot.selecting
            text: "结束选区"; implicitWidth: 72; implicitHeight: 29
            onClicked: { plot.selecting=false; card.exportNotice="" }
        },
        AppButton {
            objectName: "exportTimeRange_"+card.instanceId
            visible: plot.selecting
            text: "导出 CSV"; implicitWidth: 78; implicitHeight: 29
            enabled: plot.hasSelection && !card.exportBusy && !card.activeExportDialog
            onClicked: card.openExportDialog()
            ToolTip.visible: hovered && card.exportNotice.length>0
            ToolTip.text: card.exportNotice
        },
        PlotIconButton {
            visible: !plot.selecting
            description: "区间导出"
            primary: plot.selecting
            enabled: card.channels.length>0
            onClicked: card.openExportParameters()
        },
        PlotIconButton {
            visible: !plot.selecting
            id: parameterButton; objectName: "plotParameters_"+card.instanceId
            description: "选择参数"
            parametersIcon: true
            onClicked: parameters.open()
        },
        AppButton {
            visible: !plot.selecting
            text: "自动"; implicitWidth: card.width<440 ? 40 : 46; implicitHeight: 29
            onClicked: plot.resetView()
            ToolTip.visible: hovered; ToolTip.text: "恢复实时跟随和自动量程"
        }
    ]
    ColumnLayout {
        anchors.fill: parent; spacing: 5
        Flow {
            Layout.fillWidth: true; Layout.preferredHeight: Math.max(0,childrenRect.height); spacing: 12
            Repeater {
                model: card.selectedKeys
                Text {
                    required property string modelData; required property int index
                    text: "● "+card.nameFor(modelData); font.pixelSize: 11
                    color: { const changed=plot.textColor; return plot.colorAt(index) }
                }
            }
        }
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 80
            TimeSeriesPlot {
                id: plot; objectName: "timePlot_"+card.instanceId
                anchors.fill: parent; stream: card.series; channels: card.selectedKeys; paused: card.paused
                textColor: Theme.secondary; gridColor: Theme.divider
                focusEnabled: card.focusEnabled
                onPlotPressed: card.activateForKeyboard()
                referenceEnabled: false
                referenceLines: card.referenceLines
            }
        }
    }
    PlotParametersPopup {
        id: parameters
        closePolicy: Popup.CloseOnEscape
        onClosed: referenceMenu.close()
        objectName: "plotParametersPopup_" + card.instanceId
        parent: card
        trigger: parameterButton
        focusEnabled: card.focusEnabled
        focusToggleName: "plotFocusToggle_" + card.instanceId
        onFocusEdited: enabled => card.focusEnabled = enabled

        ItemDelegate {
            id: referencesButton
            objectName: "plotReferencesMenu_"+card.instanceId
            Layout.fillWidth: true
            implicitHeight: 34
            hoverEnabled: true
            onClicked: referenceMenu.open()
            onHoveredChanged: { if(hovered) referenceMenu.open() }
            contentItem: RowLayout {
                Text { text: "水平参考线"; color: Theme.text; Layout.fillWidth: true }
                Text { text: "›"; color: Theme.secondary }
            }
            background: Rectangle { radius: 4; color: referencesButton.hovered ? Theme.hover : "transparent" }
        }
        Text {
            visible: card.channels.length > 0
            text: "当前解析参数 · 最多 8 条曲线"
            color: Theme.muted
            font.pixelSize: 11
        }
        ScrollView {
            visible: card.channels.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: Math.min(220,parameterList.implicitHeight)
            contentWidth: availableWidth
            Column {
                id: parameterList; width: parent.width
                Repeater {
                    model: card.channels
                    CheckDelegate {
                        required property var modelData
                        required property int index
                        objectName: "plotChannel_"+card.instanceId+"_"+index
                        width: parameterList.width; height: 34; text: modelData.name
                        checked: card.selectedKeys.indexOf(modelData.key)>=0
                        enabled: checked || card.selectedKeys.length<8
                        onToggled: card.toggleChannel(modelData.key,checked)
                    }
                }
            }
        }
    }
    Popup {
        id: referenceMenu
        closePolicy: Popup.CloseOnEscape
        objectName: "plotReferencesPopup_"+card.instanceId
        parent: parameters.contentItem
        width: 280; padding: 10; focus: true
        onAboutToShow: {
            const origin=parent.mapToItem(card.Window.window.contentItem,0,0)
            x=origin.x+parent.width+parameters.padding+width<=card.Window.window.width
                ? parent.width+parameters.padding : -width-parameters.padding
            const trigger=referencesButton.mapToItem(parent,0,0)
            y=Math.max(8-origin.y,Math.min(trigger.y,card.Window.window.height-origin.y-height-8))
        }
        background: Rectangle { color: Theme.surface; border.color: Theme.border; radius: 8 }
        contentItem: ColumnLayout {
            spacing: 5
            ScrollView {
                id: referenceList
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(180,referenceRows.implicitHeight)
                contentWidth: availableWidth
                clip: true
                ColumnLayout {
                    id: referenceRows
                    width: referenceList.availableWidth
                    spacing: 5
                    Repeater {
                        model: card.referenceLines
                        RowLayout {
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 3
                            PlotReferenceEditor {
                                nameSuffix: index===0 ? String(card.instanceId) : card.instanceId+"_extra_"+(index-1)
                                axis: "y"; label: "参考线 "+(index+1)
                                valueWidth: 64
                                lineEnabled: modelData.enabled; value: modelData.value
                                onEnabledEdited: enabled => card.editReferenceLine(index,enabled,modelData.value)
                                onValueEdited: value => card.editReferenceLine(index,modelData.enabled,value)
                            }
                            ToolButton {
                                objectName: "removePlotReference_"+card.instanceId+"_"+index
                                implicitWidth: 26; implicitHeight: 28
                                icon.source: "../icons/edit-delete.svg"
                                icon.width: 16; icon.height: 16
                                icon.color: enabled ? Theme.text : Theme.disabledText
                                display: AbstractButton.IconOnly
                                ToolTip.visible: hovered; ToolTip.text: "删除参考线"
                                Accessible.name: "删除参考线"
                                onClicked: card.removeReferenceLine(index)
                            }
                        }
                    }
                }
            }
            AppButton {
                objectName: "addPlotReference_"+card.instanceId
                text: "＋ 水平参考线"; implicitHeight: 28
                enabled: card.referenceLines.length<128
                onClicked: card.referenceLines=card.referenceLines.concat([{enabled:true,value:0}])
            }

        }
    }
    Popup {
        id: exportParameters
        objectName: "exportParametersPopup_"+card.instanceId
        parent: card.Overlay.overlay || card
        width: 300; padding: 10; focus: true
        onAboutToShow: {
            const point=card.mapToItem(parent,Math.max(0,card.width-width),38)
            x=Math.max(0,Math.min(point.x,parent.width-width))
            y=Math.max(0,Math.min(point.y,parent.height-height))
        }
        background: Rectangle { color: Theme.surface; border.color: Theme.border; radius: 8 }
        contentItem: ColumnLayout {
            spacing: 6
            Text { text: "选择导出参数"; color: Theme.text; font.bold: true }
            RowLayout {
                AppButton {
                    objectName: "selectAllExportChannels_"+card.instanceId
                    text: "全选"; implicitWidth: 58; implicitHeight: 28
                    onClicked: card.exportKeys=card.channels.map(channel=>channel.key)
                }
                AppButton { text: "清空"; implicitWidth: 58; implicitHeight: 28; onClicked: card.exportKeys=[] }
                Text { text: "已选 "+card.exportKeys.length; color: Theme.secondary }
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(240,card.channels.length*34)
                contentWidth: availableWidth; clip: true
                Column {
                    id: exportChannelList
                    width: parent.width
                    Repeater {
                        model: card.channels
                        CheckDelegate {
                            required property var modelData
                            required property int index
                            objectName: "exportChannel_"+card.instanceId+"_"+index
                            width: exportChannelList.width; height: 34; text: modelData.name
                            checked: card.exportKeys.indexOf(modelData.key)>=0
                            onToggled: card.toggleExportChannel(modelData.key,checked)
                        }
                    }
                }
            }
            AppButton {
                objectName: "beginTimeRangeExport_"+card.instanceId
                text: "开始选区"; Layout.fillWidth: true; implicitHeight: 30
                enabled: card.exportKeys.length>0
                onClicked: {
                    plot.exportChannels=card.exportKeys
                    plot.selecting=true
                    card.exportNotice=""
                    exportParameters.close()
                }
            }
        }
    }
    Component {
        id: exportDialogFactory
        Files.FileDialog {
        id: exportDialog
        objectName: "exportTimeRangeDialog_"+card.instanceId
        parentWindow: card.Window.window
        modality: Qt.NonModal
        flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowCloseButtonHint | Qt.WindowStaysOnTopHint
        title: "导出所选时间段"
        fileMode: Files.FileDialog.SaveFile
        defaultSuffix: "csv"
        nameFilters: ["CSV 数据 (*.csv)"]
        onAccepted: {
            const file=selectedFile
            card.exportBusy=true
            Qt.callLater(function() {
                try {
                    const error=plot.exportSelection(file)
                    card.exportNotice=error || "已导出所选数据"
                } finally {
                    card.exportBusy=false
                    card.releaseExportDialog(exportDialog)
                }
            })
        }
        onRejected: card.releaseExportDialog(exportDialog)
        }
    }
    Connections {
        target: card.series
        function onChannelsChanged() {
            card.selectedKeys=card.selectedKeys.filter(key=>card.series.hasChannel(key))
            card.exportKeys=card.exportKeys.filter(key=>card.series.hasChannel(key))
        }
    }
}
