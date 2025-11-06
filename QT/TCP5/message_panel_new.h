#ifndef MESSAGE_PANEL_NEW_H
#define MESSAGE_PANEL_NEW_H

#include <QWidget>
#include <QTextEdit>
#include <QLabel>

class MessagePanelNew : public QWidget
{
    Q_OBJECT
public:
    explicit MessagePanelNew(QWidget *parent = nullptr);
    void setInfo(const QString& local, quint16 lport, const QString& remote, quint16 rport);

public slots:
    void addSent(const QString& msg);
    void addReceived(const QString& msg);

private:
    QLabel *infoLabel;
    QTextEdit *textEdit;
};

#endif // MESSAGE_PANEL_NEW_H