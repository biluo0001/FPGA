#include "select_window_new.h"
#include <QPushButton>
#include <QVBoxLayout>
#include "waveform_window_new.h"

SelectWindowNew::SelectWindowNew(QWidget *parent)
    : QWidget(parent)
{
    btnSignal = new QPushButton("信号发生器", this);
    btnScope = new QPushButton("示波器", this);

    QVBoxLayout *layout = new QVBoxLayout;
    layout->addWidget(btnSignal);
    layout->addWidget(btnScope);
    setLayout(layout);

    connect(btnSignal, &QPushButton::clicked, [=]() { openWaveform(0); });
    connect(btnScope, &QPushButton::clicked, [=]() { openWaveform(1); });
}

void SelectWindowNew::openWaveform(int mode)
{
    WaveformWindowNew *w = new WaveformWindowNew(mode);
    w->show();
    close();
}