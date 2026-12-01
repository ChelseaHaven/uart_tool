#include "keyvalueparser.h"
#include <QRegularExpression>
#include <QSet>
#include <QHash>
#include <QStringDecoder>
#include <cmath>

namespace {
class KeyValueParser final : public ProtocolParser {
    static constexpr qsizetype MaxLineBytes=8192;
    QByteArray m_pending;
    bool m_skipLine=false;
    QSet<QString> m_allowedFields;
    static constexpr quint64 ConfirmationWindow=10;
    static constexpr qsizetype RequiredOccurrences=3;
    quint64 m_lineNumber=0;
    QSet<QString> m_confirmedFields;
    QHash<QString,QList<quint64>> m_candidates;

    void confirmFields(DecodedFrame &frame) {
        // Explicitly configured names need no automatic discovery.
        if(!m_allowedFields.isEmpty()) return;
        for(auto it=m_candidates.begin();it!=m_candidates.end();) {
            auto &occurrences=it.value();
            while(!occurrences.isEmpty() && m_lineNumber-occurrences.first()>=ConfirmationWindow)
                occurrences.removeFirst();
            if(occurrences.isEmpty()) it=m_candidates.erase(it);
            else ++it;
        }
        QVector<DecodedField> confirmed;
        for(const auto &field:frame.fields) {
            if(!m_confirmedFields.contains(field.name)) {
                if(m_confirmedFields.size()>=MaxDictionaryFields) continue;
                // Bound discovery memory even when input contains changing garbage names.
                if(!m_candidates.contains(field.name) && m_candidates.size()>=MaxDictionaryFields)
                    continue;
                auto &occurrences=m_candidates[field.name];
                occurrences.append(m_lineNumber);
                if(occurrences.size()<RequiredOccurrences) continue;
                m_confirmedFields.insert(field.name);
                m_candidates.remove(field.name);
            }
            confirmed.append(field);
        }
        frame.fields=std::move(confirmed);
    }

    bool decode(const QByteArray &line,DecodedFrame &frame) {
        QStringDecoder decoder(QStringDecoder::Utf8,QStringDecoder::Flag::Stateless);
        const QString text=decoder.decode(line);
        if(decoder.hasError()) return false;
        const auto entries=text.split(',');
        if(entries.isEmpty() || entries.size()>MaxDictionaryFields) return false;
        static const QRegularExpression number(QStringLiteral("^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"));
        QSet<QString> names;
        for(const auto &entry:entries) {
            const auto colon=entry.indexOf(':');
            if(colon<0 || entry.indexOf(':',colon+1)>=0) return false;
            const auto name=entry.first(colon).trimmed();
            const auto token=entry.sliced(colon+1).trimmed();
            if(name.isEmpty() || name.size()>64 || names.contains(name) || !number.match(token).hasMatch()) return false;
            for(const auto character:name) if(character.isNull() || character.category()==QChar::Other_Control
                || character=='{' || character=='}' || character=='\'' || character=='"') return false;
            bool ok=false; const double value=token.toDouble(&ok);
            if(!ok || !std::isfinite(value)) return false;
            names.insert(name);
            if(m_allowedFields.isEmpty() || m_allowedFields.contains(name))
                frame.fields.append({name,"float64",value,int(token.toUtf8().size()),1});
        }
        frame.bytes=line;
        frame.sparseFields=true;
        return true;
    }
public:
    explicit KeyValueParser(QSet<QString> allowedFields) : m_allowedFields(std::move(allowedFields)) {}
    void feed(const QByteArray &bytes,const FrameSink &sink) override {
        for(char byte:bytes) {
            if(byte!='\n') {
                if(m_skipLine) { ++m_statistics.discardedBytes; continue; }
                if(m_pending.size()>=MaxLineBytes) {
                    m_statistics.discardedBytes+=quint64(m_pending.size()+1);
                    m_pending.clear(); m_skipLine=true;
                    reject(QStringLiteral("键值文本超过 8192 字节，已丢弃至换行处"));
                } else m_pending.append(byte);
                continue;
            }
            if(m_skipLine) { m_skipLine=false; continue; }
            const auto line=m_pending.trimmed(); m_pending.clear();
            if(line.isEmpty()) continue;
            ++m_lineNumber;
            DecodedFrame frame;
            if(decode(line,frame)) {
                confirmFields(frame);
                if(!frame.fields.isEmpty()) sink(std::move(frame));
            }
            else {
                m_statistics.discardedBytes+=quint64(line.size());
                reject(QStringLiteral("键值文本格式错误：每行使用 名称:数值,名称:数值；名称不能重复，每行最多 128 项，仅支持有限数值"));
            }
        }
    }
};
}
std::unique_ptr<ProtocolParser> makeKeyValueParser(const QSet<QString> &allowedFields) {
    return std::make_unique<KeyValueParser>(allowedFields);
}
