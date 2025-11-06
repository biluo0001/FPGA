#ifndef SELECT_WINDOW_NEW_H
#define SELECT_WINDOW_NEW_H

#include <QWidget>
class QPushButton;

class SelectWindowNew : public QWidget
{
    Q_OBJECT
public:
    explicit SelectWindowNew(QWidget *parent = nullptr);

private slots:
    void openWaveform(int mode);

private:
    QPushButton *btnSignal;
    QPushButton *btnScope;
};

#endif // SELECT_WINDOW_NEW_H