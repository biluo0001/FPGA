#include "message_panel_new.h"
#include <QVBoxLayout>

MessagePanelNew::MessagePanelNew(QWidget *parent)
    : QWidget(parent)
{
    infoLabel = new QLabel(this);
    textEdit = new QTextEdit(this);
    textEdit->setReadOnly(true);

    QVBoxLayout *layout = new QVBoxLayout;
    layout->addWidget(infoLabel);
    layout->addWidget(textEdit);
    setLayout(layout);
}

void MessagePanelNew::setInfo(const QString& local, quint16 lport, const QString& remote, quint16 rport)
{
    infoLabel->setText(QString("本机：%1:%2 | 对方：%3:%4").arg(local).arg(lport).arg(remote).arg(rport));
}

void MessagePanelNew::addSent(const QString& msg)
{
    textEdit->append(QString("<font color=\"blue\">发送: %1</font>").arg(msg));
}

void MessagePanelNew::addReceived(const QString& msg)
{
    textEdit->append(QString("<font color=\"red\">接收: %1</font>").arg(msg));
}