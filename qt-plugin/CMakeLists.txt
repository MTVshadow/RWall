cmake_minimum_required(VERSION 3.22)
project(rwall_qt_plugin LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui GuiPrivate Quick Qml ShaderTools DBus Network Multimedia)
find_package(LayerShellQt QUIET)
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
        src/network_stats_watcher.h
        src/network_stats_watcher.cpp
        src/devices_watcher.h
        src/devices_watcher.cpp
        src/weather_watcher.h
        src/weather_watcher.cpp
        src/ambient_player.h
        src/ambient_player.cpp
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
    Qt6::GuiPrivate
    Qt6::Quick
    Qt6::Qml
    Qt6::DBus
    Qt6::Network
    Qt6::Multimedia
    "${RWALL_CORE_LIB}"
    avformat
    avcodec
    swscale
    avutil
    pthread
    dl
    m
)

# Standalone multi-WM Wayland (Hyprland/Sway/Niri via LayerShellQt) & X11 daemon + Settings GUI
add_executable(rwall-daemon
    daemon/main.cpp
    daemon/daemon_config.h
    daemon/daemon_config.cpp
    daemon/wm_watcher.h
    daemon/wm_watcher.cpp
    daemon/daemon.qrc
)

target_link_libraries(rwall-daemon PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
    Qt6::Network
)

if(LayerShellQt_FOUND)
    message(STATUS "RWall: LayerShellQt found — enabling native Wayland wlr-layer-shell (Hyprland/Sway/Niri)")
    target_compile_definitions(rwall-daemon PRIVATE RWALL_HAVE_LAYER_SHELL_QT=1)
    target_link_libraries(rwall-daemon PRIVATE LayerShellQt::Interface)
else()
    message(STATUS "RWall: LayerShellQt not found — rwall-daemon will build without Wayland layer-shell")
endif()

find_path(XCB_INCLUDE_DIR xcb/xcb.h)
find_library(XCB_LIBRARY xcb)
if(XCB_INCLUDE_DIR AND XCB_LIBRARY)
    message(STATUS "RWall: libxcb found — enabling native X11 EWMH desktop mode (i3/bspwm/Awesome/Openbox)")
    target_compile_definitions(rwall-daemon PRIVATE RWALL_HAVE_XCB=1)
    target_include_directories(rwall-daemon PRIVATE "${XCB_INCLUDE_DIR}")
    target_link_libraries(rwall-daemon PRIVATE "${XCB_LIBRARY}")
    find_path(XCB_SHAPE_INCLUDE_DIR xcb/shape.h)
    find_library(XCB_SHAPE_LIBRARY xcb-shape)
    if(XCB_SHAPE_INCLUDE_DIR AND XCB_SHAPE_LIBRARY)
        target_compile_definitions(rwall-daemon PRIVATE RWALL_HAVE_XCB_SHAPE=1)
        target_link_libraries(rwall-daemon PRIVATE "${XCB_SHAPE_LIBRARY}")
    endif()
endif()
