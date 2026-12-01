#pragma once

#include <Qt>

inline bool isBindingKey(int key) {
    return (key >= Qt::Key_A && key <= Qt::Key_Z)
        || (key >= Qt::Key_0 && key <= Qt::Key_9)
        || (key >= Qt::Key_Left && key <= Qt::Key_Down)
        || (key >= Qt::Key_F1 && key <= Qt::Key_F12)
        || key == Qt::Key_Space;
}
