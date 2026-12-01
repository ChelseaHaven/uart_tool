import QtQuick
import QtQuick.Controls

AppButton {
    id: action
    required property string description
    property bool parametersIcon: false
    implicitWidth: 32; implicitHeight: 29
    Accessible.name: description
    ToolTip.visible: hovered
    ToolTip.text: description
    ToolTip.delay: 500
    contentItem: Canvas {
        readonly property color ink: action.enabled ? Theme.text : Theme.disabledText
        onInkChanged: requestPaint()
        onPaint: {
            const ctx=getContext("2d")
            ctx.reset()
            ctx.strokeStyle=ink; ctx.lineWidth=1.6; ctx.lineCap="round"; ctx.lineJoin="round"
            ctx.translate(width/2-9,height/2-9)
            ctx.beginPath()
            if(action.parametersIcon) {
                for(let i=0;i<3;++i) {
                    const x=3+i*6, y=i===1 ? 11 : 6
                    ctx.moveTo(x,2); ctx.lineTo(x,y-2)
                    ctx.moveTo(x,y+2); ctx.lineTo(x,16)
                    ctx.rect(x-2,y-2,4,4)
                }
            } else {
                ctx.moveTo(9,1); ctx.lineTo(9,11)
                ctx.moveTo(5,7); ctx.lineTo(9,11); ctx.lineTo(13,7)
                ctx.moveTo(2,11); ctx.lineTo(2,16); ctx.lineTo(16,16); ctx.lineTo(16,11)
            }
            ctx.stroke()
        }
    }
}
