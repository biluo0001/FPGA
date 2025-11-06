#ifndef WAVEFORM_WIDGET_NEW_H
#define WAVEFORM_WIDGET_NEW_H

#include <QWidget>

class WaveformWidgetNew : public QWidget
{
    Q_OBJECT
public:
    explicit WaveformWidgetNew(QWidget *parent = nullptr);

    void setWaveType(int type); // 外部设置类型
    void nextWaveType();        // 轮流切换
    void setFrequency(double f);
    void setAmplitude(double a);
    void setOffset(double off);

    void increaseFrequency();
    void increaseAmplitude();
    void decreaseAmplitude();
    void moveUp();
    void moveDown();

    int getCurrentType() const { return currentType; }

protected:
    void paintEvent(QPaintEvent *event) override;

private:
    int currentType;
    double freq;
    double amp;
    double offset;
};

#endif // WAVEFORM_WIDGET_NEW_H