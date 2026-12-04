#pragma once

#include <QList>
#include <QPointer>
#include <QQuickWindow>
#include <QSet>

class KeyBindingInput : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QList<int> keys MEMBER m_keys)
public:
    using QObject::QObject;
    QQuickWindow *window() const { return m_window; }
    void setWindow(QQuickWindow *window);
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    Q_INVOKABLE bool acceptsKey(int key) const;
    Q_INVOKABLE QString keyName(int key) const;
signals:
    void windowChanged();
    void enabledChanged();
    void keyPressed(int key);
    void keyReleased(int key);
    void keyCanceled(int key);
    void keysCanceled();
    void stopRequested();
protected:
    bool eventFilter(QObject *watched, QEvent *event) override;
private:
    void releaseKeys();
    bool editing() const;
    QPointer<QQuickWindow> m_window;
    QList<int> m_keys;
    QSet<int> m_held;
    bool m_enabled = false;
};
