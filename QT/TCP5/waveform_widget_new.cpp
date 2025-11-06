#include "waveform_widget_new.h"
#include <QPainter>
#include <QtMath>
#include <random>

WaveformWidgetNew::WaveformWidgetNew(QWidget *parent)
    : QWidget(parent), currentType(0), freq(1.0), amp(1.0), offset(0.0)
{
    setMinimumHeight(180);
}

void WaveformWidgetNew::setWaveType(int type)
{
    currentType = type % 6;
    update();
}

void WaveformWidgetNew::nextWaveType()
{
    currentType = (currentType + 1) % 6;
    update();
}

void WaveformWidgetNew::setFrequency(double f)
{
    freq = qMax(0.1, f);
    update();
}

void WaveformWidgetNew::setAmplitude(double a)
{
    amp = qMax(0.1, a);
    update();
}

void WaveformWidgetNew::setOffset(double off)
{
    offset = off;
    update();
}

void WaveformWidgetNew::increaseFrequency() { setFrequency(freq + 0.2); }
void WaveformWidgetNew::increaseAmplitude() { setAmplitude(amp + 0.2); }
void WaveformWidgetNew::decreaseAmplitude() { setAmplitude(amp - 0.2); }
void WaveformWidgetNew::moveUp() { setOffset(offset - 0.2); }
void WaveformWidgetNew::moveDown() { setOffset(offset + 0.2); }

void WaveformWidgetNew::paintEvent(QPaintEvent *event)
{
    Q_UNUSED(event);
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    p.fillRect(rect(), Qt::white);

    int w = width(), h = height();
    int points = w;
    QVector<QPointF> arr;
    for (int i = 0; i < points; ++i) {
        double x = (double)i / w * 2 * M_PI * freq;
        double v = 0;
        switch (currentType) {
        case 0: v = amp * qSin(x); break;
        case 1: v = amp * (2.0 / M_PI * asin(qSin(x))); break;
        case 2: v = amp * (qSin(x) >= 0 ? 1.0 : -1.0); break;
        case 3: v = amp * (2.0 * (x / (2 * M_PI) - floor(x / (2 * M_PI) + 0.5))); break;
        case 4: v = amp * (-2.0 * (x / (2 * M_PI) - floor(x / (2 * M_PI) + 0.5))); break;
        case 5: v = amp * ((std::rand() % 2000) / 1000.0 - 1); break;
        }
        double y = h / 2 - (v + offset) * (h / 2 * 0.8);
        arr.push_back(QPointF(i, y));
    }
    QPolygonF poly(arr);
    p.setPen(Qt::blue);
    p.drawPolyline(poly);
}