#include "keybindinginput.h"
#include "core/keybindingkey.h"

#include <QKeyEvent>
#include <QKeySequence>
#include <QQuickItem>

bool KeyBindingInput::acceptsKey(int key) const { return isBindingKey(key); }

QString KeyBindingInput::keyName(int key) const {
    return acceptsKey(key) ? QKeySequence(key).toString(QKeySequence::NativeText) : QString();
}

void KeyBindingInput::setWindow(QQuickWindow *window) {
    if (m_window == window) return;
    if (m_window) {
        m_window->removeEventFilter(this);
        disconnect(m_window, nullptr, this, nullptr);
    }
    releaseKeys();
    if (m_enabled) emit stopRequested();
    m_window = window;
    if (window) {
        window->installEventFilter(this);
        connect(window, &QQuickWindow::activeFocusItemChanged, this, &KeyBindingInput::releaseKeys);
        connect(window, &QWindow::visibilityChanged, this, [this](QWindow::Visibility visibility) {
            if (m_enabled && (visibility == QWindow::Minimized || visibility == QWindow::Hidden))
                emit stopRequested();
        });
    }
    emit windowChanged();
}

void KeyBindingInput::setEnabled(bool enabled) {
    if (m_enabled == enabled) return;
    m_enabled = enabled;
    if (!enabled) releaseKeys();
    emit enabledChanged();
}

void KeyBindingInput::releaseKeys() {
    const auto held = m_held;
    m_held.clear();
    for (const int key : held) emit keyCanceled(key);
    emit keysCanceled();
}

bool KeyBindingInput::editing() const {
    for (auto *item = m_window->activeFocusItem(); item; item = item->parentItem()) {
        if (item->inherits("QQuickTextInput") || item->inherits("QQuickTextEdit")
            || item->inherits("QQuickPopupItem")) return true;
    }
    return false;
}

bool KeyBindingInput::eventFilter(QObject *watched, QEvent *event) {
    if (!m_enabled || watched != m_window) return false;
    switch (event->type()) {
    case QEvent::WindowDeactivate:
    case QEvent::Hide:
        emit stopRequested();
        return false;
    case QEvent::KeyRelease: {
        const auto *key = static_cast<QKeyEvent *>(event);
        if (key->isAutoRepeat() || !m_held.remove(key->key())) return false;
        emit keyReleased(key->key());
        return true;
    }
    case QEvent::KeyPress:
    case QEvent::ShortcutOverride: {
        const auto *key = static_cast<QKeyEvent *>(event);
        const auto modifiers = key->modifiers() & ~Qt::KeypadModifier;
        if (modifiers != Qt::NoModifier) {
            releaseKeys();
            return false;
        }
        if (!m_window->isActive() || editing()) return false;
        if (key->key() != Qt::Key_Escape && !m_keys.contains(key->key())) return false;
        event->accept();
        if (event->type() == QEvent::ShortcutOverride) return true;
        if (!key->isAutoRepeat()) {
            if (key->key() == Qt::Key_Escape) emit stopRequested();
            else if (!m_held.contains(key->key())) {
                m_held.insert(key->key());
                emit keyPressed(key->key());
            }
        }
        return true;
    }
    default:
        return false;
    }
}
