#include "tcp_manager_keep.h"

TcpManagerKeep::TcpManagerKeep(QObject *parent)
    : QObject(parent), socket(nullptr), server(nullptr)
{}

TcpManagerKeep::~TcpManagerKeep()
{
    if (socket) socket->deleteLater();
    if (server) server->deleteLater();
}

void TcpManagerKeep::connectTo(const QString& host, quint16 port)
{
    if (socket) socket->deleteLater();
    socket = new QTcpSocket(this);
    connect(socket, &QTcpSocket::readyRead, this, &TcpManagerKeep::onReadyRead);
    connect(socket, &QTcpSocket::connected, this, [=]() {
        emit infoUpdated(
            socket->localAddress().toString(), socket->localPort(),
            socket->peerAddress().toString(), socket->peerPort()
        );
    });
    socket->connectToHost(host, port);
}

void TcpManagerKeep::startServer(quint16 port)
{
    if (server) server->deleteLater();
    server = new QTcpServer(this);
    connect(server, &QTcpServer::newConnection, this, &TcpManagerKeep::onNewConnection);
    server->listen(QHostAddress::Any, port);
}

void TcpManagerKeep::onNewConnection()
{
    if (socket) socket->deleteLater();
    socket = server->nextPendingConnection();
    connect(socket, &QTcpSocket::readyRead, this, &TcpManagerKeep::onReadyRead);
    emit clientConnected(socket->peerAddress().toString(), socket->peerPort());
    emit infoUpdated(
        socket->localAddress().toString(), socket->localPort(),
        socket->peerAddress().toString(), socket->peerPort()
    );
}

void TcpManagerKeep::sendMessage(const QString& msg)
{
    if (socket && socket->state() == QTcpSocket::ConnectedState) {
        QByteArray data = msg.toUtf8();
        socket->write(data);
    }
}

void TcpManagerKeep::onReadyRead()
{
    if (socket) {
        QByteArray data = socket->readAll();
        emit messageReceived(QString::fromUtf8(data));
    }
}