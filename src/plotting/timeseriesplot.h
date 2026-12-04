#pragma once
#include "numericstream.h"
#include "plotviewport.h"
#include "interactiveplot.h"
#include <QPointer>
#include <QColor>
#include <QUrl>

class TimeSeriesPlot : public InteractivePlot {
    Q_OBJECT
    Q_PROPERTY(NumericStream *stream READ stream WRITE setStream NOTIFY streamChanged)
    Q_PROPERTY(QStringList channels READ channels WRITE setChannels NOTIFY channelsChanged)
    Q_PROPERTY(QStringList exportChannels READ exportChannels WRITE setExportChannels NOTIFY exportChannelsChanged)
    Q_PROPERTY(bool selecting READ selecting WRITE setSelecting NOTIFY selectionChanged)
    Q_PROPERTY(bool hasSelection READ hasSelection NOTIFY selectionChanged)
    Q_PROPERTY(QString selectionLabel READ selectionLabel NOTIFY selectionChanged)
    Q_PROPERTY(int yLabelWidth READ yLabelWidth CONSTANT)
    Q_PROPERTY(double timeSpan READ timeSpan NOTIFY viewChanged)
    Q_PROPERTY(bool following READ following NOTIFY viewChanged)
    Q_PROPERTY(bool autoRange READ autoRange NOTIFY viewChanged)
    Q_PROPERTY(bool referenceEnabled READ referenceEnabled WRITE setReferenceEnabled NOTIFY referenceChanged)
    Q_PROPERTY(double referenceValue READ referenceValue WRITE setReferenceValue NOTIFY referenceChanged)
    Q_PROPERTY(QVariantList referenceLines READ referenceLines WRITE setReferenceLines NOTIFY referenceChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(QColor textColor READ textColor WRITE setTextColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor gridColor READ gridColor WRITE setGridColor NOTIFY colorsChanged)
public:
    explicit TimeSeriesPlot(QQuickItem *parent=nullptr);
    NumericStream *stream() const { return m_stream; }
    void setStream(NumericStream *stream);
    QStringList channels() const { return m_channels; }
    void setChannels(const QStringList &channels);
    QStringList exportChannels() const { return m_exportChannels; }
    void setExportChannels(const QStringList &channels);
    bool referenceEnabled() const { return m_referenceEnabled; }
    void setReferenceEnabled(bool enabled);
    double referenceValue() const { return m_referenceValue; }
    void setReferenceValue(double value);
    QVariantList referenceLines() const { return m_referenceLines; }
    void setReferenceLines(const QVariantList &lines);
    bool paused() const { return m_paused; }
    void setPaused(bool paused);
    QColor textColor() const { return m_text; }
    void setTextColor(const QColor &color);
    QColor gridColor() const { return m_grid; }
    void setGridColor(const QColor &color);
    Q_INVOKABLE QColor colorAt(int index) const;
    int yLabelWidth() const { return 54; }
    double timeSpan() const { return m_view.timeSpan(); }
    bool following() const { return m_view.following(); }
    bool autoRange() const { return m_view.autoRange(); }
    Q_INVOKABLE void resetView();
    bool selecting() const { return m_selecting; }
    void setSelecting(bool enabled);
    bool hasSelection() const { return m_selecting && m_selectionRight>m_selectionLeft; }
    QString selectionLabel() const;
    Q_INVOKABLE QString exportSelection(const QUrl &file) const;
    void paint(QPainter *painter) override;
signals:
    void streamChanged(); void channelsChanged(); void pausedChanged(); void colorsChanged(); void viewChanged();
    void referenceChanged();
    void exportChannelsChanged();
    void selectionChanged();
protected:
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void mouseDoubleClickEvent(QMouseEvent *event) override;
private:
    bool m_selecting=false;
    bool m_historyHeld=false;
    int m_selectionDrag=0;
    double m_selectionLeft=0,m_selectionRight=0;
    double selectionTime(double x) const;
    QVector<NumericStream::ExportRow> m_exportRows;
    QStringList m_exportNames;
    PlotViewport m_view;
    QRectF plotArea() const override;
    void panBy(const QPointF &fraction,bool x,bool y) override;
    void fitVisibleY();
    QPointer<NumericStream> m_stream;
    QStringList m_channels;
    QStringList m_exportChannels;
    QVector<QVector<QPointF>> m_points;
    QColor m_text=QColor("#8497aa"),m_grid=QColor("#d9e2eb");
    double m_end=0;
    bool m_paused=false;
    bool m_referenceEnabled=true;
    double m_referenceValue=0;
    QVariantList m_referenceLines;
    QVector<double> referenceLevels() const;
    void refresh();
    void captureHistory();
};
