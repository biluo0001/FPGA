#ifndef WAVEFORM_WINDOW_NEW_H
#define WAVEFORM_WINDOW_NEW_H

#include <QWidget>
class WaveformWidgetNew;
class QPushButton;
class TcpManagerKeep;
class MessagePanelNew;

class WaveformWindowNew : public QWidget
{
    Q_OBJECT
public:
    explicit WaveformWindowNew(int mode, QWidget *parent = nullptr);

private:
    WaveformWidgetNew *waveWidget;
    QPushButton *btns[6];
    TcpManagerKeep *tcpManager;
    MessagePanelNew *messagePanel;
};

#endif // WAVEFORM_WINDOW_NEW_H