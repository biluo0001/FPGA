#include "waveform_window_new.h"
#include "waveform_widget_new.h"
#include "tcp_manager_keep.h"
#include "message_panel_new.h"
#include <QPushButton>
#include <QHBoxLayout>
#include <QVBoxLayout>

WaveformWindowNew::WaveformWindowNew(int mode, QWidget *parent)
    : QWidget(parent)
{
    waveWidget = new WaveformWidgetNew(this);
    messagePanel = new MessagePanelNew(this);
    tcpManager = new TcpManagerKeep(this);

    QHBoxLayout *btnLayout = new QHBoxLayout;
    QStringList btnNames = {"增大频率", "改变波形", "增大幅值", "减小幅值", "向下平移", "向上平移"};
    for (int i = 0; i < 6; ++i) {
        btns[i] = new QPushButton(btnNames[i], this);
        btnLayout->addWidget(btns[i]);
    }
    connect(btns[0], &QPushButton::clicked, [=](){
        waveWidget->increaseFrequency();
        tcpManager->sendMessage(QByteArray(1, 0x01));
        messagePanel->addSent("发送命令: 增大频率");
    });
    connect(btns[1], &QPushButton::clicked, [=](){
        waveWidget->nextWaveType();
        tcpManager->sendMessage(QByteArray(1, 0x02));
        messagePanel->addSent(QString("发送命令: 改变波形").arg(waveWidget->getCurrentType()));
    });
    connect(btns[2], &QPushButton::clicked, [=](){
        waveWidget->increaseAmplitude();
        tcpManager->sendMessage(QByteArray(1, 0x03));
        messagePanel->addSent("发送命令: 增大幅值");
    });
    connect(btns[3], &QPushButton::clicked, [=](){
        waveWidget->decreaseAmplitude();
        tcpManager->sendMessage(QByteArray(1, 0x04));
        messagePanel->addSent("发送命令: 减小幅值");
    });
    connect(btns[4], &QPushButton::clicked, [=](){
        waveWidget->moveUp();
        tcpManager->sendMessage(QByteArray(1, 0x06));
        messagePanel->addSent("发送命令: 向下平移");
    });
    connect(btns[5], &QPushButton::clicked, [=](){
        waveWidget->moveDown();
        tcpManager->sendMessage(QByteArray(1, 0x05));
        messagePanel->addSent("发送命令: 向上平移");
    });

    QVBoxLayout *mainLayout = new QVBoxLayout;
    mainLayout->addLayout(btnLayout);
    mainLayout->addWidget(waveWidget);
    mainLayout->addWidget(messagePanel);
    setLayout(mainLayout);

    connect(tcpManager, &TcpManagerKeep::infoUpdated, [=](const QString& laddr, quint16 lport,
                                                      const QString& raddr, quint16 rport) {
        messagePanel->setInfo(laddr, lport, raddr, rport);
    });

    if (mode == 0) {
        tcpManager->connectTo("192.168.43.25", 8080);
        messagePanel->setInfo("本地[客户端]", 0, "远程[服务器]:192.168.43.25", 8080);
    } else {
        tcpManager->startServer(8080);
        messagePanel->setInfo("本地[服务器]", 8080, "远程[客户端]:等待连接", 0);
    }
    connect(tcpManager, &TcpManagerKeep::messageReceived, messagePanel, &MessagePanelNew::addReceived);
    connect(tcpManager, &TcpManagerKeep::clientConnected, [=](const QString& addr, quint16 port) {});
}
