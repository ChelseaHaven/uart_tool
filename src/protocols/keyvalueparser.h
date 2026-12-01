#pragma once
#include "protocolparser.h"
#include <QSet>

// Incremental named numeric text, independent of serial/GUI transports.
inline constexpr qsizetype MaxDictionaryFields = 128;
std::unique_ptr<ProtocolParser> makeKeyValueParser(const QSet<QString> &allowedFields = {});
