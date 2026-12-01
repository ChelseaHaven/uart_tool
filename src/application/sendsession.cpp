#include "sendsession.h"

#include <QRegularExpression>
#include <QVariantMap>
#include <cmath>

bool SendSession::status(const QString &text,bool failed) {
    m_status=text; m_failed=failed; emit statusChanged(); return !failed;
}
void SendSession::transportChanged() {
    m_status.clear(); m_failed=false; emit connectionChanged(); emit statusChanged();
}
bool SendSession::sendWithVariables(const QString &input,bool hexMode,const QString &ending,
                                    const QVariantList &variables) {
    static const QRegularExpression reference(QStringLiteral(R"(\$\{([A-Za-z_][A-Za-z0-9_]{0,63})\})"));
    static const QRegularExpression number(QStringLiteral(
        R"(^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$)"));
    auto matches = reference.globalMatch(input);
    if (!matches.hasNext()) return send(input,hexMode,ending);
    if (input.size()>MaxPayload*4) return status(QStringLiteral("发送内容过长，单次最多 64 KiB。"),true);

    QString expanded;
    qsizetype offset = 0;
    while (matches.hasNext()) {
        const auto match = matches.next();
        const auto name = match.captured(1);
        QString value;
        bool found = false;
        for (const auto &entry : variables) {
            const auto row = entry.toMap();
            if (row.value("name").toString().trimmed() != name) continue;
            if (found) return status(QStringLiteral("全局变量名重复：%1").arg(name),true);
            found = true;
            value = row.value("value").toString().trimmed();
        }
        if (!found) return status(QStringLiteral("全局变量不存在：%1").arg(name),true);
        bool ok = false;
        const double numeric = value.toDouble(&ok);
        if (!ok || !std::isfinite(numeric) || !number.match(value).hasMatch())
            return status(QStringLiteral("全局变量 %1 需要有效数值。").arg(name),true);
        if (hexMode) {
            if (numeric < 0 || numeric > 255 || std::trunc(numeric) != numeric)
                return status(QStringLiteral("HEX 中的全局变量 %1 必须是 0–255 的整数。").arg(name),true);
            value = QStringLiteral("%1").arg(int(numeric),2,16,QLatin1Char('0'));
        }
        expanded += QStringView(input).sliced(offset,match.capturedStart()-offset);
        expanded += value;
        if (expanded.size()>MaxPayload*4) return status(QStringLiteral("发送内容过长，单次最多 64 KiB。"),true);
        offset = match.capturedEnd();
    }
    expanded += QStringView(input).sliced(offset);
    return send(expanded,hexMode,ending);
}

bool SendSession::send(const QString &input,bool hexMode,const QString &ending) {
    if(!connected()) return status(QStringLiteral("请先连接串口。"),true);
    if(input.size()>MaxPayload*4) return status(QStringLiteral("发送内容过长，单次最多 64 KiB。"),true);
    QByteArray suffix;
    if(ending==QStringLiteral("lf")) suffix="\n";
    else if(ending==QStringLiteral("crlf")) suffix="\r\n";
    else if(ending==QStringLiteral("cr")) suffix="\r";
    else if(ending!=QStringLiteral("none")) return status(QStringLiteral("无效的发送结尾。"),true);
    QByteArray payload;
    if(hexMode) {
        QByteArray digits; digits.reserve(input.size());
        for(const QChar ch:input) {
            if(ch.isSpace()) continue;
            const auto c=ch.unicode();
            if(!((c>='0' && c<='9') || (c>='a' && c<='f') || (c>='A' && c<='F')))
                return status(QStringLiteral("HEX 只允许 0–9、A–F 和空白，例如 AA 01 FF。"),true);
            digits.append(char(c));
        }
        if(digits.size()%2) return status(QStringLiteral("HEX 每个字节需要两位，不能只有半个字节。"),true);
        payload=QByteArray::fromHex(digits);
    } else payload=input.toUtf8();
    payload.append(suffix);
    if(payload.isEmpty()) return status(QStringLiteral("请输入发送内容。"),true);
    if(payload.size()>MaxPayload) return status(QStringLiteral("发送内容过长，单次最多 64 KiB（含结尾）。"),true);
    const auto result=m_sink.writeBytes(payload);
    if (result.accepted > 0) emit bytesSubmitted(payload.left(qMin<qint64>(result.accepted, payload.size())));
    if(result.accepted!=payload.size()) {
        if(!result.error.isEmpty()) return status(result.error,true);
        return status(QStringLiteral("发送未完整提交（%1 / %2 字节）。").arg(qMax(qint64(0),result.accepted)).arg(payload.size()),true);
    }
    return status(QStringLiteral("已提交 %1 字节。").arg(payload.size()),false);
}
