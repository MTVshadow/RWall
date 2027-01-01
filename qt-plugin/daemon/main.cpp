#include "daemon_config.h"
#include "wm_watcher.h"

#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QLockFile>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickView>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>

#ifdef RWALL_HAVE_LAYER_SHELL_QT
#include <LayerShellQt/Window>
#endif

#ifdef RWALL_HAVE_XCB
#include <xcb/xcb.h>
#ifdef RWALL_HAVE_XCB_SHAPE
#include <xcb/shape.h>
#endif
#include <cstring>
#endif

namespace {

#ifdef RWALL_HAVE_XCB
xcb_atom_t internXcbAtom(xcb_connection_t *conn, const char *name) {
    xcb_intern_atom_cookie_t cookie = xcb_intern_atom(conn, 0, static_cast<uint16_t>(std::strlen(name)), name);
    xcb_intern_atom_reply_t *reply = xcb_intern_atom_reply(conn, cookie, nullptr);
    if (!reply) {
        return XCB_ATOM_NONE;
    }
    const xcb_atom_t atom = reply->atom;
    free(reply);
    return atom;
}

void configureX11DesktopWindow(QQuickView *view, const QRect &geom) {
    auto *x11App = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
    if (!x11App) {
        return;
    }
    xcb_connection_t *conn = x11App->connection();
    if (!conn) {
        return;
    }

    // Create native X11 window BEFORE mapping with override_redirect=1 so tiling WMs
    // (i3, bspwm, Awesome, dwm) never wrap, float, center, or raise it above user windows.
    view->create();
    const auto win = static_cast<xcb_window_t>(view->winId());
    if (win == XCB_WINDOW_NONE) {
        return;
    }

    const uint32_t overrideRedirect = 1;
    xcb_change_window_attributes(conn, win, XCB_CW_OVERRIDE_REDIRECT, &overrideRedirect);

#ifdef RWALL_HAVE_XCB_SHAPE
    // Make the background surface 100% click-through (empty X11 input shape) so clicking empty
    // desktop space passes straight to i3wm / bspwm / root window for monitor & workspace focus!
    xcb_shape_rectangles(conn, XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, XCB_CLIP_ORDERING_UNSORTED, win, 0, 0, 0, nullptr);
#endif

    const xcb_atom_t wmType = internXcbAtom(conn, "_NET_WM_WINDOW_TYPE");
    const xcb_atom_t wmTypeDesktop = internXcbAtom(conn, "_NET_WM_WINDOW_TYPE_DESKTOP");
    if (wmType != XCB_ATOM_NONE && wmTypeDesktop != XCB_ATOM_NONE) {
        xcb_change_property(conn, XCB_PROP_MODE_REPLACE, win, wmType, XCB_ATOM_ATOM, 32, 1, &wmTypeDesktop);
    }

    const xcb_atom_t wmState = internXcbAtom(conn, "_NET_WM_STATE");
    const xcb_atom_t states[4] = {
        internXcbAtom(conn, "_NET_WM_STATE_BELOW"),
        internXcbAtom(conn, "_NET_WM_STATE_STICKY"),
        internXcbAtom(conn, "_NET_WM_STATE_SKIP_TASKBAR"),
        internXcbAtom(conn, "_NET_WM_STATE_SKIP_PAGER"),
    };
    if (wmState != XCB_ATOM_NONE) {
        xcb_atom_t validStates[4];
        uint32_t count = 0;
        for (xcb_atom_t a : states) {
            if (a != XCB_ATOM_NONE) {
                validStates[count++] = a;
            }
        }
        if (count > 0) {
            xcb_change_property(conn, XCB_PROP_MODE_REPLACE, win, wmState, XCB_ATOM_ATOM, 32, count, validStates);
        }
    }

    // Pin to all virtual desktops / workspaces (0xFFFFFFFF)
    const xcb_atom_t wmDesktop = internXcbAtom(conn, "_NET_WM_DESKTOP");
    if (wmDesktop != XCB_ATOM_NONE) {
        const uint32_t allDesktops = 0xFFFFFFFFu;
        xcb_change_property(conn, XCB_PROP_MODE_REPLACE, win, wmDesktop, XCB_ATOM_CARDINAL, 32, 1, &allDesktops);
    }

    const uint32_t cfgValues[5] = {
        static_cast<uint32_t>(geom.x()),
        static_cast<uint32_t>(geom.y()),
        static_cast<uint32_t>(std::max(1, geom.width())),
        static_cast<uint32_t>(std::max(1, geom.height())),
        XCB_STACK_MODE_BELOW
    };
    xcb_configure_window(
        conn,
        win,
        XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y | XCB_CONFIG_WINDOW_WIDTH | XCB_CONFIG_WINDOW_HEIGHT | XCB_CONFIG_WINDOW_STACK_MODE,
        cfgValues
    );
#ifdef RWALL_HAVE_XCB_SHAPE
    xcb_shape_rectangles(conn, XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, XCB_CLIP_ORDERING_UNSORTED, win, 0, 0, 0, nullptr);
#endif
    xcb_flush(conn);
}

void lowerX11Window(QQuickView *view, const QRect &geom) {
    auto *x11App = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
    if (!x11App) {
        return;
    }
    xcb_connection_t *conn = x11App->connection();
    const auto win = static_cast<xcb_window_t>(view->winId());
    if (!conn || win == XCB_WINDOW_NONE) {
        return;
    }
    const uint32_t cfgValues[5] = {
        static_cast<uint32_t>(geom.x()),
        static_cast<uint32_t>(geom.y()),
        static_cast<uint32_t>(std::max(1, geom.width())),
        static_cast<uint32_t>(std::max(1, geom.height())),
        XCB_STACK_MODE_BELOW
    };
    xcb_configure_window(
        conn,
        win,
        XCB_CONFIG_WINDOW_X | XCB_CONFIG_WINDOW_Y | XCB_CONFIG_WINDOW_WIDTH | XCB_CONFIG_WINDOW_HEIGHT | XCB_CONFIG_WINDOW_STACK_MODE,
        cfgValues
    );
#ifdef RWALL_HAVE_XCB_SHAPE
    xcb_shape_rectangles(conn, XCB_SHAPE_SO_SET, XCB_SHAPE_SK_INPUT, XCB_CLIP_ORDERING_UNSORTED, win, 0, 0, 0, nullptr);
#endif
    xcb_flush(conn);
}
#endif

QString resolveUiDir() {
    const QString envDir = qEnvironmentVariable("RWALL_DATA_DIR");
    if (!envDir.isEmpty() && QFileInfo::exists(envDir + QStringLiteral("/config.qml"))) {
        return QDir(envDir).absolutePath();
    }

    const QString exeDir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {
        QDir::homePath() + QStringLiteral("/.local/share/plasma/wallpapers/org.rwall.wallpaper/contents/ui"),
        QStringLiteral("/usr/share/plasma/wallpapers/org.rwall.wallpaper/contents/ui"),
        QDir(exeDir + QStringLiteral("/../../plasma-plugin/org.rwall.wallpaper/contents/ui")).absolutePath(),
        QDir(exeDir + QStringLiteral("/../share/plasma/wallpapers/org.rwall.wallpaper/contents/ui")).absolutePath(),
    };
    for (const QString &cand : candidates) {
        if (QFileInfo::exists(cand + QStringLiteral("/config.qml"))) {
            return cand;
        }
    }
    return candidates.first();
}

void addQmlImportPaths(QQmlEngine *engine, const QString &uiDir) {
    const QString exeDir = QCoreApplication::applicationDirPath();
    engine->addImportPath(uiDir);
    engine->addImportPath(exeDir);
    engine->addImportPath(QDir(exeDir + QStringLiteral("/..")).absolutePath());
    engine->addImportPath(QDir::homePath() + QStringLiteral("/.local/share/plasma/wallpapers/org.rwall.wallpaper/contents/ui"));
    engine->addImportPath(QStringLiteral("/usr/share/plasma/wallpapers/org.rwall.wallpaper/contents/ui"));
}

QStringList connectedScreenNames() {
    QStringList names;
    const auto screens = QGuiApplication::screens();
    for (QScreen *s : screens) {
        if (s && !s->name().isEmpty()) {
            names.append(s->name());
        }
    }
    return names;
}

class MultiMonitorDaemon : public QObject {
    Q_OBJECT
public:
    MultiMonitorDaemon(
        DaemonConfig *cfg,
        WmWatcher *wm,
        const QString &uiDir,
        bool windowed,
        bool gnomeMode,
        const QString &onlyOutput,
        QObject *parent = nullptr
    )
        : QObject(parent),
          m_cfg(cfg),
          m_wm(wm),
          m_uiDir(uiDir),
          m_windowed(windowed),
          m_gnomeMode(gnomeMode),
          m_onlyOutput(onlyOutput) {
        for (QScreen *s : QGuiApplication::screens()) {
            attachScreen(s);
        }
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &MultiMonitorDaemon::attachScreen);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, &MultiMonitorDaemon::detachScreen);
    }

    ~MultiMonitorDaemon() override {
        for (QQuickView *view : m_views) {
            if (view) {
                view->close();
                view->deleteLater();
            }
        }
        m_views.clear();
    }

private:
    void attachScreen(QScreen *screen) {
        if (!screen || m_views.contains(screen)) {
            return;
        }
        const QString outName = screen->name().isEmpty() ? QStringLiteral("default") : screen->name();
        if (!m_onlyOutput.isEmpty() && outName.compare(m_onlyOutput, Qt::CaseInsensitive) != 0) {
            return;
        }

        auto *view = new QQuickView();
        view->setResizeMode(QQuickView::SizeRootObjectToView);
        view->setColor(QColor(QStringLiteral("#101014")));
        view->setScreen(screen);

        addQmlImportPaths(view->engine(), m_uiDir);
        QQmlContext *ctx = view->rootContext();
        ctx->setContextProperty(QStringLiteral("daemonConfig"), m_cfg);
        ctx->setContextProperty(QStringLiteral("wmWatcher"), m_wm);
        ctx->setContextProperty(QStringLiteral("rwallUiUrl"), QUrl::fromLocalFile(m_uiDir).toString());

        const bool isWayland = QGuiApplication::platformName().contains(QStringLiteral("wayland"), Qt::CaseInsensitive);
        const int screenIdx = std::max(0, static_cast<int>(QGuiApplication::screens().indexOf(screen)));

        if (m_windowed) {
            view->setTitle(QStringLiteral("RWall Daemon Preview — ") + outName);
            view->resize(1280, 720);
        } else if (m_gnomeMode && isWayland) {
            // GNOME Mutter lacks wlr-layer-shell; open a tagged click-through frameless surface
            // locked to the target monitor's exact pixel size (min==max prevents Mutter from
            // auto-maximizing or clamping the wallpaper to the primary monitor's workarea).
            view->setTitle(QStringLiteral("org.rwall.background:%1:%2").arg(screenIdx).arg(outName));
            view->setFlags(
                Qt::FramelessWindowHint
                | Qt::WindowTransparentForInput
                | Qt::WindowStaysOnBottomHint
                | Qt::WindowDoesNotAcceptFocus
            );
            const QSize sz = screen->geometry().size();
            view->setMinimumSize(sz);
            view->setMaximumSize(sz);
            view->setGeometry(screen->geometry());
        } else if (isWayland) {
#ifdef RWALL_HAVE_LAYER_SHELL_QT
            if (auto *ls = LayerShellQt::Window::get(view)) {
                ls->setLayer(LayerShellQt::Window::LayerBackground);
                ls->setAnchors(LayerShellQt::Window::Anchors(
                    LayerShellQt::Window::AnchorTop
                    | LayerShellQt::Window::AnchorBottom
                    | LayerShellQt::Window::AnchorLeft
                    | LayerShellQt::Window::AnchorRight
                ));
                ls->setExclusiveZone(-1);
                ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
                ls->setScope(QStringLiteral("rwall-wallpaper"));
                ls->setScreen(screen);
                ls->setActivateOnShow(false);
                ls->setCloseOnDismissed(false);
            }
#endif
            view->setFlags(Qt::FramelessWindowHint | Qt::WindowDoesNotAcceptFocus);
            view->setGeometry(screen->geometry());
        } else {
            // X11 native background surface: override_redirect + click-through input shape + STACK_MODE_BELOW
            // keeps it strictly behind all i3 / bspwm / AwesomeWM / Openbox windows and never steals clicks.
            view->setFlags(
                Qt::FramelessWindowHint
                | Qt::X11BypassWindowManagerHint
                | Qt::WindowTransparentForInput
                | Qt::WindowStaysOnBottomHint
                | Qt::WindowDoesNotAcceptFocus
            );
            view->setGeometry(screen->geometry());
#ifdef RWALL_HAVE_XCB
            configureX11DesktopWindow(view, screen->geometry());
#endif
        }

        view->setInitialProperties({{QStringLiteral("outputName"), outName}});
        view->setSource(QUrl(QStringLiteral("qrc:/rwall-daemon/DaemonSurface.qml")));

        if (!m_windowed) {
            const bool lockSizeForGnome = m_gnomeMode && isWayland;
            connect(screen, &QScreen::geometryChanged, view, [view, isWayland, lockSizeForGnome](const QRect &geom) {
                if (lockSizeForGnome) {
                    view->setMinimumSize(geom.size());
                    view->setMaximumSize(geom.size());
                }
                view->setGeometry(geom);
#ifdef RWALL_HAVE_XCB
                if (!isWayland) {
                    lowerX11Window(view, geom);
                }
#else
                Q_UNUSED(isWayland);
#endif
            });
        }

        view->show();
#ifdef RWALL_HAVE_XCB
        if (!m_windowed && !isWayland) {
            const QRect g = screen->geometry();
            lowerX11Window(view, g);
            QPointer<QScreen> safeScreen(screen);
            QTimer::singleShot(150, view, [view, safeScreen]() {
                if (safeScreen) {
                    lowerX11Window(view, safeScreen->geometry());
                }
            });
        }
#endif
        m_views.insert(screen, view);
    }

    void detachScreen(QScreen *screen) {
        auto it = m_views.find(screen);
        if (it == m_views.end()) {
            return;
        }
        QQuickView *view = it.value();
        m_views.erase(it);
        if (view) {
            view->close();
            view->deleteLater();
        }
    }

    DaemonConfig *m_cfg = nullptr;
    WmWatcher *m_wm = nullptr;
    QString m_uiDir;
    bool m_windowed = false;
    bool m_gnomeMode = false;
    QString m_onlyOutput;
    QHash<QScreen *, QQuickView *> m_views;
};

}  // namespace

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("rwall-daemon"));
    QGuiApplication::setDesktopFileName(QStringLiteral("rwall-daemon"));
    QCoreApplication::setApplicationVersion(QStringLiteral("0.6.0"));
    QCoreApplication::setOrganizationName(QStringLiteral("RWall"));

    QCommandLineParser parser;
    parser.setApplicationDescription(
        QStringLiteral("RWall standalone Wayland (Hyprland/Sway/Niri) & X11 GPU wallpaper daemon + Settings GUI")
    );
    parser.addHelpOption();
    parser.addVersionOption();

    QCommandLineOption settingsOpt(
        {QStringLiteral("s"), QStringLiteral("settings")},
        QStringLiteral("Open the standalone RWall Studio settings window (rwall-gui)")
    );
    QCommandLineOption windowedOpt(
        {QStringLiteral("w"), QStringLiteral("windowed")},
        QStringLiteral("Run in a normal resizable preview window instead of Wayland background layer")
    );
    QCommandLineOption gnomeOpt(
        {QStringLiteral("g"), QStringLiteral("gnome")},
        QStringLiteral("[Pre-Alpha] Use GNOME Wayland bridge mode (paired with the rwall@rwall.org GNOME Shell Extension)")
    );
    QCommandLineOption outputOpt(
        {QStringLiteral("o"), QStringLiteral("output")},
        QStringLiteral("Attach only to a specific monitor/output name (e.g. DP-1, HDMI-A-1)"),
        QStringLiteral("name")
    );
    parser.addOption(settingsOpt);
    parser.addOption(windowedOpt);
    parser.addOption(gnomeOpt);
    parser.addOption(outputOpt);
    parser.process(app);

    // Use argv[0] (NOT applicationFilePath() which resolves symlinks via /proc/self/exe),
    // so launching via symlink `rwall-gui -> rwall-daemon` opens Settings instead of a 2nd daemon!
    const QString invokedName = (argc > 0 && argv[0])
        ? QFileInfo(QString::fromLocal8Bit(argv[0])).fileName()
        : QFileInfo(QCoreApplication::applicationFilePath()).fileName();
    const bool openSettings = parser.isSet(settingsOpt)
        || invokedName.contains(QStringLiteral("gui"), Qt::CaseInsensitive)
        || invokedName.contains(QStringLiteral("settings"), Qt::CaseInsensitive);

    const QString uiDir = resolveUiDir();
    DaemonConfig daemonConfig;
    WmWatcher wmWatcher;
    const auto syncWmPolicies = [&daemonConfig, &wmWatcher]() {
        bool anyFullscreen = false;
        bool anyMaximized = false;
        const QStringList screens = connectedScreenNames();
        if (screens.isEmpty()) {
            const QVariantMap defCfg = daemonConfig.configForOutput(QString());
            anyFullscreen = defCfg.value(QStringLiteral("PauseOnFullscreen"), true).toBool();
            anyMaximized = defCfg.value(QStringLiteral("PauseOnMaximized"), false).toBool();
        } else {
            for (const QString &name : screens) {
                const QVariantMap cfg = daemonConfig.configForOutput(name);
                if (cfg.value(QStringLiteral("PauseOnFullscreen"), true).toBool()) {
                    anyFullscreen = true;
                }
                if (cfg.value(QStringLiteral("PauseOnMaximized"), false).toBool()) {
                    anyMaximized = true;
                }
            }
        }
        wmWatcher.setPauseOnFullscreen(anyFullscreen);
        wmWatcher.setPauseOnMaximized(anyMaximized);
    };
    syncWmPolicies();
    QObject::connect(&daemonConfig, &DaemonConfig::configChanged, &wmWatcher, syncWmPolicies);
    const bool gnomeMode = parser.isSet(gnomeOpt) || (wmWatcher.compositor() == QLatin1String("gnome"));

    if (openSettings) {
        QQmlApplicationEngine engine;
        addQmlImportPaths(&engine, uiDir);
        QQmlContext *ctx = engine.rootContext();
        ctx->setContextProperty(QStringLiteral("daemonConfig"), &daemonConfig);
        ctx->setContextProperty(QStringLiteral("wmWatcher"), &wmWatcher);
        ctx->setContextProperty(QStringLiteral("rwallUiUrl"), QUrl::fromLocalFile(uiDir).toString());
        ctx->setContextProperty(QStringLiteral("rwallScreens"), connectedScreenNames());

        engine.load(QUrl(QStringLiteral("qrc:/rwall-daemon/SettingsWindow.qml")));
        if (engine.rootObjects().isEmpty()) {
            return 1;
        }
        return app.exec();
    }

    // Prevent accidental duplicate wallpaper daemons on the same session (unless --windowed preview).
    std::unique_ptr<QLockFile> daemonLock;
    if (!parser.isSet(windowedOpt)) {
        QString rtDir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
        if (rtDir.isEmpty()) {
            // Avoid world-writable /tmp race: use a private per-UID 0700 directory.
            const QString privDir = QStringLiteral("/tmp/rwall-%1").arg(static_cast<qulonglong>(::geteuid()));
            const QByteArray privBytes = QFile::encodeName(privDir);
            ::mkdir(privBytes.constData(), 0700);
            struct stat st {};
            if (::lstat(privBytes.constData(), &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == ::geteuid()) {
                ::chmod(privBytes.constData(), 0700);
                rtDir = privDir;
            } else {
                qWarning("[rwall-daemon] Refusing unsafe fallback runtime dir %s", privBytes.constData());
                return 1;
            }
        }
        const QString lockPath = rtDir + QStringLiteral("/rwall-daemon.lock");
        daemonLock = std::make_unique<QLockFile>(lockPath);
        daemonLock->setStaleLockTime(0);
        if (!daemonLock->tryLock(50)) {
            qWarning("[rwall-daemon] Another rwall-daemon instance is already running; exiting.");
            return 0;
        }
        QFile::setPermissions(lockPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }

    MultiMonitorDaemon daemon(
        &daemonConfig,
        &wmWatcher,
        uiDir,
        parser.isSet(windowedOpt),
        gnomeMode,
        parser.value(outputOpt)
    );
    return app.exec();
}

#include "main.moc"
