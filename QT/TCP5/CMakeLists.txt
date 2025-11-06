cmake_minimum_required(VERSION 3.14)
project(QtWaveDemoNew LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

find_package(Qt6 REQUIRED COMPONENTS Widgets Network)

add_executable(QtWaveDemoNew
    main_app.cpp
    select_window_new.cpp
    select_window_new.h
    waveform_window_new.cpp
    waveform_window_new.h
    waveform_widget_new.cpp
    waveform_widget_new.h
    tcp_manager_keep.cpp
    tcp_manager_keep.h
    message_panel_new.cpp
    message_panel_new.h
)

target_link_libraries(QtWaveDemoNew PRIVATE Qt6::Widgets Qt6::Network)