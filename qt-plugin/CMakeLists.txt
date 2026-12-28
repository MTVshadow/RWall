cmake_minimum_required(VERSION 3.22)
project(rwall_qt_plugin LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Qml ShaderTools DBus Network)
qt_policy(SET QTP0001 NEW)

set(RWALL_CORE_LIB "${CMAKE_CURRENT_SOURCE_DIR}/../target/release/librwall_core.a" CACHE FILEPATH "Path to librwall_core.a")
set(RWALL_CORE_INCLUDE "${CMAKE_CURRENT_SOURCE_DIR}/../crates/rwall-core/include" CACHE PATH "Path to rwall_core.h")

qt_add_qml_module(rwallqml
    URI org.rwall
    VERSION 1.0
    PLUGIN_TARGET rwallqml
    SOURCES
        src/rwall_item.h
        src/rwall_item.cpp
        src/gamemode_watcher.h
        src/gamemode_watcher.cpp
        src/mpris_watcher.h
        src/mpris_watcher.cpp
        src/rwall_tools.h
        src/rwall_tools.cpp
        src/gallery_model.h
        src/gallery_model.cpp
        src/system_stats_watcher.h
        src/system_stats_watcher.cpp
        src/weather_watcher.h
        src/weather_watcher.cpp
    OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/org/rwall"
)

qt_add_shaders(rwallqml "rwall_shaders"
    BATCHABLE
    GLSL "100 es,120,150,300 es,330,410"
    PREFIX "/org/rwall/shaders"
    FILES
        shaders/wallpaper.vert
        shaders/wallpaper.frag
)

target_include_directories(rwallqml PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${RWALL_CORE_INCLUDE}"
)

target_link_libraries(rwallqml PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
    Qt6::DBus
    Qt6::Network
    "${RWALL_CORE_LIB}"
    avformat
    avcodec
    swscale
    avutil
    pthread
    dl
    m
)
