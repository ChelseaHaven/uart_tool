#include "serialsource.h"
#include "core/receivetime.h"
#include <QMutex>
#include <algorithm>
#include <utility>

class SerialSource::Device : public QObject {
public:
    struct Read {
        QByteArray bytes;
        qint64 receivedNs;
        qint64 utcUs;
    };

    explicit Device(SerialSource *owner) : m_owner(owner), m_serial(new QSerialPort(this)) {
        m_serial->setReadBufferSize(64 * 1024);
        connect(m_serial, &QSerialPort::readyRead, this, [this] {
            if (!queueRead()) close(queueFullError());
        });
        connect(m_serial, &QSerialPort::errorOccurred, this, [this](QSerialPort::SerialPortError error) {
            if (error == QSerialPort::NoError || m_changingPort || !m_serial->isOpen()) return;
            close(QStringLiteral("串口连接中断：%1").arg(m_serial->errorString()));
        });
    }

    QString open(const SerialSettings &settings) {
        m_changingPort = true;
        m_serial->setPortName(settings.path);
        const bool opened = m_serial->setBaudRate(settings.baud)
            && m_serial->setDataBits(settings.dataBits)
            && m_serial->setParity(settings.parity)
            && m_serial->setStopBits(settings.stopBits)
            && m_serial->setFlowControl(settings.flowControl)
            && m_serial->open(QIODevice::ReadWrite);
        m_changingPort = false;
        if (opened) return {};
        return QStringLiteral("打开失败：%1。请检查设备是否存在、是否被占用及访问权限。")
            .arg(m_serial->errorString());
    }

    void close(QString error = {}) {
        if (!m_serial->isOpen()) return;
        m_changingPort = true;
        if (!queueRead() && error.isEmpty()) error = queueFullError();
        m_serial->close();
        m_changingPort = false;
        if (error.isEmpty()) return;
        QMutexLocker lock(&m_mutex);
        m_readError = error;
        postDrain();
    }

    ByteWriteResult write(const QByteArray &bytes) {
        if (!m_serial->isWritable()) return {-1,QStringLiteral("串口未连接或不可写。")};
        if (m_serial->bytesToWrite()+bytes.size()>256*1024)
            return {-1,QStringLiteral("发送缓冲区已满，请稍后再试。")};
        const auto accepted=m_serial->write(bytes);
        return {accepted,accepted<0?QStringLiteral("发送失败：%1").arg(m_serial->errorString()):QString()};
    }

    QList<Read> takeReads(QString &error) {
        QMutexLocker lock(&m_mutex);
        m_pendingBytes = 0;
        m_drainPosted = false;
        error = std::exchange(m_readError, {});
        return std::exchange(m_reads, {});
    }

private:
    static QString queueFullError() {
        return QStringLiteral("串口接收队列已满，连接已断开。");
    }

    bool queueRead() {
        auto bytes = m_serial->readAll();
        if (bytes.isEmpty()) return true;
        const auto receivedNs = ReceiveTime::monotonicNs();
        const auto utcUs = ReceiveTime::utcUs();
        QMutexLocker lock(&m_mutex);
        // Bound the handoff if the GUI stops processing events altogether.
        if (m_pendingBytes + bytes.size() > 4 * 1024 * 1024 || m_reads.size() >= 65536)
            return false;
        m_pendingBytes += bytes.size();
        m_reads.append({std::move(bytes), receivedNs, utcUs});
        postDrain();
        return true;
    }

    void postDrain() {
        if (m_drainPosted) return;
        m_drainPosted = true;
        QMetaObject::invokeMethod(m_owner, &SerialSource::drainReads, Qt::QueuedConnection);
    }

    SerialSource *m_owner;
    QSerialPort *m_serial;
    bool m_changingPort = false;
    QMutex m_mutex;
    QList<Read> m_reads;
    QString m_readError;
    qsizetype m_pendingBytes = 0;
    bool m_drainPosted = false;
};

SerialSource::SerialSource(PortScanner scanner, QObject *parent)
    : ByteSource(parent), m_device(new Device(this)), m_scanner(std::move(scanner)) {
    m_device->moveToThread(&m_ioThread);
    connect(&m_ioThread, &QThread::finished, m_device, &QObject::deleteLater);
    m_ioThread.start();
}

SerialSource::~SerialSource() {
    m_ioThread.quit();
    m_ioThread.wait();
}

void SerialSource::setError(const QString &message) {
    if (m_error == message) return;
    m_error = message;
    emit errorChanged();
}

QList<SerialPortDescriptor> SerialSource::availablePorts() const {
    QList<SerialPortDescriptor> result;
    for (const auto &port : m_scanner())
        result.append({port.portName(), port.description(), port.systemLocation(),
                       port.hasVendorIdentifier() || port.hasProductIdentifier()});
    std::sort(result.begin(), result.end(), [](const auto &a, const auto &b) { return a.path < b.path; });
    return result;
}

bool SerialSource::open(const SerialSettings &settings) {
    const int baud = settings.baud, bits = settings.dataBits, parity = settings.parity;
    const int stops = settings.stopBits, flow = settings.flowControl;
    if (isOpen()) { setError(QStringLiteral("串口已连接，请先断开再修改参数。")); return false; }
    if (settings.path.isEmpty() || baud <= 0 || bits < 5 || bits > 8 ||
        (parity != 0 && parity != 2 && parity != 3 && parity != 4 && parity != 5) ||
        (stops != 1 && stops != 2) || flow < 0 || flow > 2) {
        setError(QStringLiteral("串口参数无效，请检查端口和波特率。")); return false;
    }
    QString error;
    QMetaObject::invokeMethod(m_device, [&] { error = m_device->open(settings); },
                              Qt::BlockingQueuedConnection);
    setError(error);
    if (!error.isEmpty()) return false;
    m_activePort = settings.path;
    m_open = true;
    emit opened();
    return true;
}

void SerialSource::close() {
    if (!isOpen()) return;
    QMetaObject::invokeMethod(m_device, [this] { m_device->close(); }, Qt::BlockingQueuedConnection);
    drainReads();
    if (!m_open) return;
    m_open = false;
    emit closed();
}

void SerialSource::drainReads() {
    QString error;
    const auto reads = m_device->takeReads(error);
    if (!m_open) return;
    for (const auto &read : reads)
        emit bytesReceived(read.bytes, read.receivedNs, read.utcUs);
    if (!error.isEmpty()) {
        setError(error);
        m_open = false;
        emit closed();
    }
}

ByteWriteResult SerialSource::writeBytes(const QByteArray &bytes) {
    if (!isWritable()) return {-1,QStringLiteral("串口未连接或不可写。")};
    if (bytes.size()>64*1024) return {-1,QStringLiteral("单次发送最多 64 KiB。")};
    ByteWriteResult result;
    QMetaObject::invokeMethod(m_device, [&] { result = m_device->write(bytes); },
                              Qt::BlockingQueuedConnection);
    return result;
}
