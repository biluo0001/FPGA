#include <QApplication>
#include "select_window_new.h"

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    SelectWindowNew w;
    w.show();
    return app.exec();
}