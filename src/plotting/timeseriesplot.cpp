#include "timeseriesplot.h"
#include <QPainter>
#include <QSaveFile>
#include <QPolygonF>
#include <QWheelEvent>
#include <QMouseEvent>
#include <algorithm>
#include <cmath>
#include <limits>

TimeSeriesPlot::TimeSeriesPlot(QQuickItem *parent):InteractivePlot(parent) {
    setAntialiasing(true); setClip(true);
}
void TimeSeriesPlot::setStream(NumericStream *stream) {
    if(m_stream==stream) return;
    if(m_stream) disconnect(m_stream,nullptr,this,nullptr);
    m_stream=stream;
    m_historyHeld=false;
    if(stream) {
        connect(stream,&NumericStream::samplesChanged,this,[this] { if(!m_paused) refresh(); });
        connect(stream,&NumericStream::channelsChanged,this,[this] { if(!m_stream || m_stream->channels().isEmpty()) { setSelecting(false); m_historyHeld=false; m_points.clear(); m_view.reset(); fitVisibleY(); emit viewChanged(); update(); } });
        connect(stream,&QObject::destroyed,this,[this] { m_points.clear(); update(); });
    }
    refresh(); emit streamChanged();
}
void TimeSeriesPlot::setChannels(const QStringList &channels) {
    const auto limited=channels.sliced(0,std::min<qsizetype>(8,channels.size()));
    if(m_channels==limited) return;
    setSelecting(false);
    m_historyHeld=false;
    m_channels=limited; refresh(); emit channelsChanged();
}
void TimeSeriesPlot::setExportChannels(const QStringList &channels) {
    if(m_selecting) return; // Columns stay paired with their frozen snapshot.
    QStringList unique;
    for(const auto &key:channels) {
        if(!unique.contains(key)) unique.append(key);
        if(unique.size()>=NumericStream::MaxChannels) break;
    }
    if(m_exportChannels==unique) return;
    m_exportChannels=unique; emit exportChannelsChanged();
}
void TimeSeriesPlot::setReferenceEnabled(bool enabled) {
    if (m_referenceEnabled == enabled) return;
    m_referenceEnabled = enabled;
    fitVisibleY();
    update();
    emit referenceChanged();
}
void TimeSeriesPlot::setReferenceValue(double value) {
    if (!std::isfinite(value) || m_referenceValue == value) return;
    m_referenceValue = value;
    fitVisibleY();
    update();
    emit referenceChanged();
}
void TimeSeriesPlot::setReferenceLines(const QVariantList &lines) {
    QVariantList normalized;
    for(const auto &entry:lines) {
        const auto line=entry.toMap();
        bool ok=false;
        const double value=line.value("value").toDouble(&ok);
        if(!ok || !std::isfinite(value)) continue;
        normalized.append(QVariantMap{{"enabled",line.value("enabled",true).toBool()},{"value",value}});
        if(normalized.size()>=128) break;
    }
    if(m_referenceLines==normalized) return;
    m_referenceLines=normalized;
    fitVisibleY(); update(); emit referenceChanged();
}
QVector<double> TimeSeriesPlot::referenceLevels() const {
    QVector<double> levels;
    if(m_referenceEnabled) levels.append(m_referenceValue);
    for(const auto &entry:m_referenceLines) {
        const auto line=entry.toMap();
        if(line.value("enabled").toBool()) levels.append(line.value("value").toDouble());
    }
    return levels;
}
void TimeSeriesPlot::setPaused(bool paused) {
    if(m_paused==paused) return;
    m_paused=paused;
    if(paused) { if(!m_historyHeld) { captureHistory(); update(); } }
    else refresh();
    emit pausedChanged();
}
void TimeSeriesPlot::setTextColor(const QColor &color) { if(color!=m_text) { m_text=color; update(); emit colorsChanged(); } }
void TimeSeriesPlot::setGridColor(const QColor &color) { if(color!=m_grid) { m_grid=color; update(); emit colorsChanged(); } }
QColor TimeSeriesPlot::colorAt(int index) const {
    static const QStringList dark{"#55cbd4","#efb864","#80aaff","#f08cac","#92cf83","#b8a0ee","#e9906f","#74c5a6"};
    static const QStringList light{"#078591","#b97913","#3d72d0","#ba507b","#538b38","#8257bc","#bd6338","#26806a"};
    const auto &palette=m_text.lightnessF()>0.55?dark:light;
    return QColor(palette[std::max(0,index)%palette.size()]);
}
void TimeSeriesPlot::refresh() {
    if(m_selecting || m_historyHeld) return;
    if(m_paused) { captureHistory(); fitVisibleY(); update(); return; }
    m_points.clear();
    if(m_stream) {
        m_end=m_stream->latestTime();
        const auto view=m_view.range(m_end);
        for(const auto &key:m_channels) m_points.append(m_stream->points(key,view.left,view.right));
    }
    fitVisibleY(); update();
}
void TimeSeriesPlot::captureHistory() {
    m_points.clear();
    if(!m_stream) return;
    m_end=m_stream->latestTime();
    for(const auto &key:m_channels) m_points.append(m_stream->points(key,m_end-PlotHistory::DurationSeconds,m_end));
}
QRectF TimeSeriesPlot::plotArea() const { return {62,12,std::max(1.,width()-76),std::max(1.,height()-40)}; }
void TimeSeriesPlot::fitVisibleY() {
    const auto view=m_view.range(m_end);
    long double low = std::numeric_limits<double>::max();
    long double high = -std::numeric_limits<double>::max();
    bool have = false;
    for(const auto level:referenceLevels()) {
        low=std::min(low,(long double)level); high=std::max(high,(long double)level); have=true;
    }
    for(const auto &series:m_points) for(const auto &point:series) if(point.x()>=view.left && point.x()<=view.right) {
        low=std::min(low,(long double)point.y()); high=std::max(high,(long double)point.y()); have=true;
    }
    m_view.fitY(have?low:-1,have?high:1);
}
void TimeSeriesPlot::resetView() { setSelecting(false); m_historyHeld=false; m_view.reset(); refresh(); emit viewChanged(); update(); }
void TimeSeriesPlot::wheelEvent(QWheelEvent *event) {
    if(m_selecting) { event->accept(); return; }
    const auto area=plotArea(); const auto pos=event->position();
    const bool x=pos.x()>=area.left(), y=pos.y()<=area.bottom();
    if(!x && !y) { event->ignore(); return; }
    const double steps=event->angleDelta().y()?event->angleDelta().y()/120.:event->pixelDelta().y()/40.;
    if(steps==0) { event->ignore(); return; }
    const double anchorX=std::clamp((pos.x()-area.left())/area.width(),0.,1.);
    const double anchorY=std::clamp((area.bottom()-pos.y())/area.height(),0.,1.);
    m_view.zoom(std::exp(-std::clamp(steps,-10.,10.)*0.18),x,y,anchorX,anchorY,m_end);
    if(m_paused || m_selecting || m_historyHeld) fitVisibleY(); else refresh();
    emit viewChanged(); update(); event->accept();
}
void TimeSeriesPlot::panBy(const QPointF &fraction,bool x,bool y) {
    m_view.pan(fraction.x(),fraction.y(),x,y,m_end);
    if(m_paused || m_selecting || m_historyHeld) fitVisibleY(); else refresh();
    emit viewChanged(); update();
}
void TimeSeriesPlot::mouseDoubleClickEvent(QMouseEvent *event) {
    if(!m_selecting) resetView();
    event->accept();
}
void TimeSeriesPlot::paint(QPainter *painter) {
    const auto area=plotArea();
    if(width()<100 || height()<65) return;
    painter->setRenderHint(QPainter::Antialiasing); QFont label=painter->font(); label.setPixelSize(10); painter->setFont(label);
    const auto view=m_view.range(m_end);
    const auto low=view.low,high=view.high;
    auto textNumber=[](long double n) { const auto bound=(long double)std::numeric_limits<double>::max(); return QString::number(double(std::clamp(n,-bound,bound)),'g',4); };
    drawGrid(painter,m_text,m_grid,yLabelWidth(),
             [&](double fraction) {
                 return QString::number(view.left-m_end+(view.right-view.left)*fraction,'g',3)+QStringLiteral(" s");
             },
             [&](double fraction) { return textNumber(low+(high-low)*fraction); });
    painter->save(); painter->setClipRect(area.adjusted(-1,-1,1,1));
    for (const auto level:referenceLevels()) {
        if(level<low || level>high) continue;
        const double y = area.bottom() - double((level - low) / (high - low)) * area.height();
        painter->setPen(QPen(m_text, 1.5, Qt::DashLine));
        painter->drawLine(QPointF(area.left(), y), QPointF(area.right(), y));
    }
    for(int index=0;index<m_points.size();++index) {
        QPolygonF curve; int bucket=-1; double minY=0,maxY=0,lastY=0,bucketX=0;
        auto flush=[&] { if(bucket<0) return; curve.append({bucketX,minY}); if(maxY!=minY) curve.append({bucketX,maxY}); if(lastY!=maxY) curve.append({bucketX,lastY}); };
        const auto &points=m_points[index];
        const auto gapThreshold=PlotHistory::gapThreshold(points);
        // Dense curves are drawn without antialiasing; grid and text keep it.
        painter->setRenderHint(QPainter::Antialiasing,points.size()<=qsizetype(area.width()));
        painter->setPen(QPen(colorAt(index),1.7));
        auto drawSegment=[&] {
            flush();
            if(curve.size()==1) painter->drawEllipse(curve.first(),2,2);
            else if(!curve.isEmpty()) painter->drawPolyline(curve);
            curve.clear();
            bucket=-1;
        };
        for(qsizetype i=0;i<points.size();++i) {
            const auto &point=points[i];
            if(point.x()<view.left && i+1<points.size() && points[i+1].x()<view.left) continue;
            if(i>0 && points[i-1].x()>view.right) break;
            if(i>0 && point.x()-points[i-1].x()>gapThreshold) drawSegment();
            const double x=area.left()+((point.x()-view.left)/(view.right-view.left))*area.width();
            const double y=area.bottom()-double(std::clamp(((long double)point.y()-low)/(high-low),-1e6L,1e6L))*area.height();
            const int pixel=int(std::clamp(x,-1e6,1e6));
            if(pixel!=bucket) { flush(); bucket=pixel; bucketX=x; minY=maxY=lastY=y; }
            else { minY=std::min(minY,y); maxY=std::max(maxY,y); lastY=y; }
        }
        drawSegment();
    }
    painter->setRenderHint(QPainter::Antialiasing);
    if(hasSelection()) {
        const double left=area.left()+(m_selectionLeft-view.left)/(view.right-view.left)*area.width();
        const double right=area.left()+(m_selectionRight-view.left)/(view.right-view.left)*area.width();
        QColor shade=colorAt(0); shade.setAlpha(45);
        painter->fillRect(QRectF(left,area.top(),right-left,area.height()),shade);
        painter->setPen(QPen(colorAt(0),2));
        painter->drawLine(QPointF(left,area.top()),QPointF(left,area.bottom()));
        painter->drawLine(QPointF(right,area.top()),QPointF(right,area.bottom()));
    }
    painter->restore();
    if (focusActive()) {
        const auto point=focusPosition();
        const double x=view.left-m_end+(view.right-view.left)*(point.x()-area.left())/area.width();
        const auto y=low+(high-low)*(area.bottom()-point.y())/area.height();
        drawFocus(painter,m_text,m_grid,QString::number(x,'g',6)+QStringLiteral(" s"),textNumber(y));
    }
}

void TimeSeriesPlot::setSelecting(bool enabled) {
    if(m_selecting==enabled) return;
    InteractivePlot::mouseUngrabEvent();
    m_selecting=enabled; m_selectionDrag=0;
    m_selectionLeft=m_selectionRight=0;
    m_exportRows.clear(); m_exportNames.clear();
    if(enabled) {
        if(!m_paused) captureHistory();
        m_historyHeld=true;
        m_view.hold(m_end);
        emit viewChanged();
    }
    if(enabled && m_stream) {
        const auto &keys=m_exportChannels.isEmpty() ? m_channels : m_exportChannels;
        m_exportRows=m_stream->exportRows(keys);
        for(const auto &key:keys) {
            QString name=key;
            for(const auto &entry:m_stream->channels()) {
                const auto channel=entry.toMap();
                if(channel.value("key")==key) { name=channel.value("name").toString(); break; }
            }
            m_exportNames.append(name);
        }
    }
    if(!enabled) {
        m_historyHeld=false;
        if(!m_paused) refresh();
    }
    emit selectionChanged(); update();
}
double TimeSeriesPlot::selectionTime(double x) const {
    const auto area=plotArea(); const auto view=m_view.range(m_end);
    if(x<=area.left()) return view.left;
    if(x>=area.right()) return view.right;
    return view.left+std::clamp((x-area.left())/area.width(),0.,1.)*(view.right-view.left);
}
void TimeSeriesPlot::mousePressEvent(QMouseEvent *event) {
    if(!m_selecting) { InteractivePlot::mousePressEvent(event); return; }
    emit plotPressed();
    const auto area=plotArea();
    const auto pos=event->position();
    if(pos.x()<area.left() || pos.x()>area.right()) { event->ignore(); return; }
    const double t=selectionTime(pos.x());
    const double tolerance=m_view.timeSpan()*12/area.width();
    if(hasSelection() && std::abs(t-m_selectionLeft)<tolerance) m_selectionDrag=1;
    else if(hasSelection() && std::abs(t-m_selectionRight)<tolerance) m_selectionDrag=2;
    else { m_selectionLeft=m_selectionRight=t; m_selectionDrag=2; }
    emit selectionChanged(); update(); event->accept();
}
void TimeSeriesPlot::mouseMoveEvent(QMouseEvent *event) {
    if(!m_selecting) { InteractivePlot::mouseMoveEvent(event); return; }
    if(m_selectionDrag) {
        const auto t=selectionTime(event->position().x());
        if(m_selectionDrag==1) m_selectionLeft=t; else m_selectionRight=t;
        if(m_selectionLeft>m_selectionRight) {
            std::swap(m_selectionLeft,m_selectionRight); m_selectionDrag=3-m_selectionDrag;
        }
        emit selectionChanged(); update();
    }
    event->accept();
}
void TimeSeriesPlot::mouseReleaseEvent(QMouseEvent *event) {
    if(!m_selecting) { InteractivePlot::mouseReleaseEvent(event); return; }
    mouseMoveEvent(event); m_selectionDrag=0; event->accept();
}
QString TimeSeriesPlot::selectionLabel() const {
    return QStringLiteral("Δt = %1 s").arg(hasSelection() ? m_selectionRight-m_selectionLeft : 0.,0,'f',3);
}
QString TimeSeriesPlot::exportSelection(const QUrl &url) const {
    if(!hasSelection() || !url.isLocalFile()) return QStringLiteral("请选择时间段和本地保存位置。");
    auto escape=[](QString text) { text.replace('"',QStringLiteral("\"\"")); return '"'+text+'"'; };
    QByteArray data("\xef\xbb\xbftime_s,frame");
    QSaveFile file(url.toLocalFile());
    if(!file.open(QIODevice::WriteOnly)) return QStringLiteral("导出失败：%1").arg(file.errorString());
    for(const auto &name:m_exportNames) data+=','+escape("data."+name).toUtf8();
    data+="\r\n";
    int count=0;
    for(const auto &row:m_exportRows) {
        if(row.time<m_selectionLeft || row.time>m_selectionRight) continue;
        data+=QByteArray::number(row.time,'f',9)+','+QByteArray::number(row.frame);
        qsizetype cell=0;
        for(qsizetype column=0;column<m_exportNames.size();++column) {
            data+=',';
            if(cell<row.values.size() && row.values[cell].first==column)
                data+=QByteArray::number(row.values[cell++].second,'g',17);
        }
        data+="\r\n"; ++count;
        if(data.size()>=64*1024) {
            if(file.write(data)!=data.size()) return QStringLiteral("导出失败：%1").arg(file.errorString());
            data.clear();
        }
    }
    if(!count) return QStringLiteral("所选区间没有数据。");
    if(file.write(data)!=data.size() || !file.commit())
        return QStringLiteral("导出失败：%1").arg(file.errorString());
    return {};
}
