#ifndef TCP_MANAGER_KEEP_H
#define TCP_MANAGER_KEEP_H

#include <QObject>
#include <QTcpSocket>
#include <QTcpServer>
#include <QString>

class TcpManagerKeep : public QObject
{
    Q_OBJECT
public:
    explicit TcpManagerKeep(QObject *parent = nullptr);
    ~TcpManagerKeep();

    void connectTo(const QString& host, quint16 port);
    void startServer(quint16 port);
    void sendMessage(const QString& msg);

signals:
    void messageReceived(const QString& msg);
    void clientConnected(const QString& address, quint16 port);
    void infoUpdated(const QString& localAddr, quint16 localPort, const QString& peerAddr, quint16 peerPort);

private slots:
    void onReadyRead();
    void onNewConnection();

private:
    QTcpSocket *socket;
    QTcpServer *server;
};

#endif // TCP_MANAGER_KEEP_H