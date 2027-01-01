/**
 * RWall Live Wallpaper Bridge for GNOME Shell (45–51)
 *
 * GNOME Mutter does not implement the Wayland `zwlr_layer_shell_v1` protocol,
 * so external apps cannot place themselves behind desktop windows on Wayland.
 * This extension waits until `rwall-daemon --gnome` surfaces finish mapping
 * (`first-frame` / non-zero buffer), hides them from Overview and Alt+Tab,
 * moves each surface to its exact physical monitor by connector name, cancels
 * Mutter's map fade-in transition so opacity stays 255, reparents the actor
 * into `Main.layoutManager._backgroundGroup` above the static wallpaper,
 * translates out any top-bar workarea offset, and pauses each monitor
 * individually when covered by a fullscreen or maximized window.
 */

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Workspace from 'resource:///org/gnome/shell/ui/workspace.js';
import * as AltTab from 'resource:///org/gnome/shell/ui/altTab.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const RWALL_TITLE_PREFIX = 'org.rwall.background:';

function isRWallBackgroundWindow(metaWindow) {
    if (!metaWindow)
        return false;
    try {
        const title = metaWindow.get_title() || '';
        if (!title.startsWith(RWALL_TITLE_PREFIX))
            return false;
        const wmClass = (metaWindow.get_wm_class() || '').toLowerCase();
        const wmInst = (metaWindow.get_wm_class_instance() || '').toLowerCase();
        const appId = (typeof metaWindow.get_gtk_application_id === 'function'
            ? (metaWindow.get_gtk_application_id() || '') : '').toLowerCase();
        return wmClass.includes('rwall') || wmInst.includes('rwall') || appId.includes('rwall');
    } catch {
        return false;
    }
}

function parseTitleInfo(title) {
    // Format: "org.rwall.background:<screenIndex>:<connectorName>"
    const rest = title.slice(RWALL_TITLE_PREFIX.length);
    const firstColon = rest.indexOf(':');
    if (firstColon === -1)
        return {idx: Number.parseInt(rest, 10), connector: ''};
    const idx = Number.parseInt(rest.slice(0, firstColon), 10);
    const connector = rest.slice(firstColon + 1).trim();
    return {idx, connector};
}

function resolveMonitorIndex(title) {
    const {idx, connector} = parseTitleInfo(title);
    const count = Main.layoutManager.monitors.length;

    // Prefer exact Mutter connector lookup so Qt screen ordering differences never swap monitors
    if (connector) {
        try {
            const monMgr = global.backend?.get_monitor_manager?.();
            if (monMgr && typeof monMgr.get_monitor_for_connector === 'function') {
                const matched = monMgr.get_monitor_for_connector(connector);
                if (matched >= 0 && matched < count)
                    return matched;
            }
        } catch {}
    }

    if (!Number.isNaN(idx) && idx >= 0 && idx < count)
        return idx;
    return Main.layoutManager.primaryIndex;
}

function isWindowMaximizedBoth(win) {
    try {
        if (typeof win.is_maximized === 'function')
            return win.is_maximized();
        if (typeof win.get_maximized === 'function')
            return win.get_maximized() === Meta.MaximizeFlags.BOTH;
        return !!(win.maximized_horizontally && win.maximized_vertically);
    } catch {
        return false;
    }
}

function safeUnmaximize(win) {
    if (!isWindowMaximizedBoth(win) || typeof win.unmaximize !== 'function')
        return;
    try {
        if (win.unmaximize.length === 0)
            win.unmaximize();
        else
            win.unmaximize(Meta.MaximizeFlags.BOTH);
    } catch {
        try {
            win.unmaximize();
        } catch {}
    }
}

function windowRect(win) {
    try {
        if (typeof win.get_buffer_rect === 'function') {
            const br = win.get_buffer_rect();
            if (br && br.width > 0 && br.height > 0)
                return br;
        }
        return win.get_frame_rect();
    } catch {
        return {x: 0, y: 0, width: 0, height: 0};
    }
}

export default class RWallBridgeExtension extends Extension {
    enable() {
        this._signals = [];
        this._managed = new Map(); // Meta.Window -> { actor, unmanageId, posId, sizeId, refitId, connector, monIdx }
        this._pendingInspect = new Map(); // Meta.Window -> { titleId, wmClassId, unmanageId }
        this._pendingReady = new Map(); // Meta.Window -> { mapId, firstFrameId, timerId, actor, unmanageId }
        this._pausedOutputs = new Set(); // connector names currently paused via fullscreen:<out>
        this._occludeTimeoutId = 0;
        this._pauseOnFullscreen = true;
        this._pauseOnMaximized = false;
        this._cfgMonitor = null;
        this._cfgMonitorId = 0;

        this._loadPausePolicies();
        this._watchConfigFile();

        // Hide RWall surfaces from GNOME Overview
        this._origIsOverviewWindow = Workspace.Workspace.prototype._isOverviewWindow;
        const origOverview = this._origIsOverviewWindow;
        Workspace.Workspace.prototype._isOverviewWindow = function (win) {
            const metaWin = win?.metaWindow ?? win;
            if (isRWallBackgroundWindow(metaWin))
                return false;
            return origOverview.call(this, win);
        };

        // Hide RWall surfaces from Alt+~ Window Switcher
        this._origGetWindowList = AltTab.WindowSwitcherPopup.prototype._getWindowList;
        const origSwitcher = this._origGetWindowList;
        AltTab.WindowSwitcherPopup.prototype._getWindowList = function () {
            const list = origSwitcher.call(this);
            return list.filter(w => !isRWallBackgroundWindow(w));
        };

        // Hide headless rwall-daemon from default Alt+Tab App Switcher while keeping rwall-gui visible
        if (typeof AltTab.AppSwitcherPopup?.prototype?._getAppList === 'function') {
            this._origGetAppList = AltTab.AppSwitcherPopup.prototype._getAppList;
            const origApps = this._origGetAppList;
            AltTab.AppSwitcherPopup.prototype._getAppList = function () {
                const apps = origApps.call(this);
                return apps.filter(app => {
                    try {
                        const wins = app.get_windows();
                        if (!wins || wins.length === 0)
                            return true;
                        return wins.some(w => !isRWallBackgroundWindow(w));
                    } catch {
                        return true;
                    }
                });
            };
        }

        this._connect(global.display, 'window-created', (_disp, win) => {
            this._inspectWindow(win);
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.layoutManager, 'monitors-changed', () => {
            this._refitAll();
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'workareas-changed', () => {
            this._refitAll();
        });

        this._connect(global.display, 'in-fullscreen-changed', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'restacked', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'notify::focus-window', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(global.workspace_manager, 'active-workspace-changed', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.overview, 'showing', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.overview, 'hidden', () => {
            this._scheduleOcclusionCheck();
        });

        // Adopt any already-running rwall-daemon surfaces
        for (const actor of global.get_window_actors()) {
            const win = actor?.get_meta_window?.();
            if (win)
                this._inspectWindow(win);
        }

        this._scheduleOcclusionCheck();
    }

    disable() {
        if (this._occludeTimeoutId) {
            GLib.source_remove(this._occludeTimeoutId);
            this._occludeTimeoutId = 0;
        }
        for (const out of this._pausedOutputs)
            this._sendRWallPause(false, `fullscreen:${out}`);
        this._pausedOutputs.clear();

        if (this._cfgMonitor) {
            try {
                if (this._cfgMonitorId)
                    this._cfgMonitor.disconnect(this._cfgMonitorId);
                this._cfgMonitor.cancel();
            } catch {}
            this._cfgMonitor = null;
            this._cfgMonitorId = 0;
        }

        // Restore patched prototypes
        if (this._origIsOverviewWindow) {
            Workspace.Workspace.prototype._isOverviewWindow = this._origIsOverviewWindow;
            this._origIsOverviewWindow = null;
        }
        if (this._origGetWindowList) {
            AltTab.WindowSwitcherPopup.prototype._getWindowList = this._origGetWindowList;
            this._origGetWindowList = null;
        }
        if (this._origGetAppList && AltTab.AppSwitcherPopup?.prototype) {
            AltTab.AppSwitcherPopup.prototype._getAppList = this._origGetAppList;
            this._origGetAppList = null;
        }

        for (const {obj, id} of this._signals) {
            try { obj.disconnect(id); } catch {}
        }
        this._signals = [];

        for (const [win, p] of this._pendingInspect.entries()) {
            try { win.disconnect(p.titleId); } catch {}
            try { win.disconnect(p.wmClassId); } catch {}
            try { win.disconnect(p.unmanageId); } catch {}
        }
        this._pendingInspect.clear();

        for (const [win, p] of this._pendingReady.entries())
            this._cleanupPendingReady(win, p);
        this._pendingReady.clear();

        for (const [win, entry] of this._managed.entries())
            this._releaseWindow(win, entry);
        this._managed.clear();
    }

    _connect(obj, signal, handler) {
        const id = obj.connect(signal, handler);
        this._signals.push({obj, id});
    }

    _daemonConfigPath() {
        const cfgBase = GLib.get_user_config_dir();
        return GLib.build_filenamev([cfgBase, 'rwall', 'daemon.json']);
    }

    _loadPausePolicies() {
        let pauseFs = true;
        let pauseMax = false;
        try {
            const file = Gio.File.new_for_path(this._daemonConfigPath());
            if (file.query_exists(null)) {
                const [ok, bytes] = file.load_contents(null);
                if (ok && bytes) {
                    const text = new TextDecoder('utf-8').decode(bytes);
                    const root = JSON.parse(text);
                    const def = root?.default ?? {};
                    if (typeof def.PauseOnFullscreen === 'boolean')
                        pauseFs = def.PauseOnFullscreen;
                    if (typeof def.PauseOnMaximized === 'boolean')
                        pauseMax = def.PauseOnMaximized;
                    const outputs = root?.outputs ?? {};
                    for (const key of Object.keys(outputs)) {
                        const o = outputs[key];
                        if (o?.PauseOnFullscreen === true)
                            pauseFs = true;
                        if (o?.PauseOnMaximized === true)
                            pauseMax = true;
                    }
                }
            }
        } catch {}
        this._pauseOnFullscreen = pauseFs;
        this._pauseOnMaximized = pauseMax;
    }

    _watchConfigFile() {
        try {
            const file = Gio.File.new_for_path(this._daemonConfigPath());
            this._cfgMonitor = file.monitor_file(Gio.FileMonitorFlags.NONE, null);
            this._cfgMonitorId = this._cfgMonitor.connect('changed', () => {
                this._loadPausePolicies();
                this._scheduleOcclusionCheck();
            });
        } catch {}
    }

    _inspectWindow(win) {
        if (!win || this._managed.has(win) || this._pendingInspect.has(win) || this._pendingReady.has(win))
            return;

        if (isRWallBackgroundWindow(win)) {
            this._waitUntilReadyAndAdopt(win);
            return;
        }

        const cleanupInspect = () => {
            const p = this._pendingInspect.get(win);
            if (!p) return;
            this._pendingInspect.delete(win);
            try { win.disconnect(p.titleId); } catch {}
            try { win.disconnect(p.wmClassId); } catch {}
            try { win.disconnect(p.unmanageId); } catch {}
        };

        const checkNow = () => {
            if (isRWallBackgroundWindow(win)) {
                cleanupInspect();
                this._waitUntilReadyAndAdopt(win);
            }
        };

        const titleId = win.connect('notify::title', checkNow);
        const wmClassId = win.connect('notify::wm-class', checkNow);
        const unmanageId = win.connect('unmanaged', cleanupInspect);

        this._pendingInspect.set(win, {titleId, wmClassId, unmanageId});
    }

    _cleanupPendingReady(win, p) {
        if (p.mapId) {
            try { global.window_manager.disconnect(p.mapId); } catch {}
            p.mapId = 0;
        }
        if (p.firstFrameId && p.actor) {
            try { p.actor.disconnect(p.firstFrameId); } catch {}
            p.firstFrameId = 0;
        }
        if (p.timerId) {
            GLib.source_remove(p.timerId);
            p.timerId = 0;
        }
        if (p.unmanageId) {
            try { win.disconnect(p.unmanageId); } catch {}
            p.unmanageId = 0;
        }
    }

    /**
     * Never touch `move_resize_frame` or reparent `MetaWindowActor` before Mutter has
     * finished mapping & committing the first Wayland frame (`priv->is_ready`), otherwise
     * Mutter rejects placement and leaves the actor hidden at opacity 0!
     */
    _waitUntilReadyAndAdopt(win) {
        if (this._managed.has(win) || this._pendingReady.has(win))
            return;

        const existingActor = win.get_compositor_private();
        const existingRect = windowRect(win);
        if (existingActor && existingRect.width > 0 && existingRect.height > 0) {
            this._adoptReadyWindow(win, existingActor);
            return;
        }

        const pending = {
            mapId: 0,
            firstFrameId: 0,
            timerId: 0,
            actor: existingActor || null,
            unmanageId: 0,
        };
        this._pendingReady.set(win, pending);

        const finish = () => {
            const p = this._pendingReady.get(win);
            if (!p)
                return;
            const actor = win.get_compositor_private() || p.actor;
            if (!actor)
                return;
            this._pendingReady.delete(win);
            this._cleanupPendingReady(win, p);
            this._adoptReadyWindow(win, actor);
        };

        const scheduleSoon = (delayMs) => {
            if (pending.timerId)
                GLib.source_remove(pending.timerId);
            pending.timerId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, delayMs, () => {
                pending.timerId = 0;
                const r = windowRect(win);
                if (win.get_compositor_private() && r.width > 0 && r.height > 0) {
                    finish();
                    return GLib.SOURCE_REMOVE;
                }
                // Retry once more if Wayland buffer commit is still in flight
                if (this._pendingReady.has(win)) {
                    pending.timerId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 250, () => {
                        pending.timerId = 0;
                        finish();
                        return GLib.SOURCE_REMOVE;
                    });
                }
                return GLib.SOURCE_REMOVE;
            });
        };

        pending.unmanageId = win.connect('unmanaged', () => {
            const p = this._pendingReady.get(win);
            if (p) {
                this._pendingReady.delete(win);
                this._cleanupPendingReady(win, p);
            }
        });

        pending.mapId = global.window_manager.connect('map', (_wm, mappedActor) => {
            if (mappedActor?.get_meta_window?.() === win) {
                pending.actor = mappedActor;
                // Wait 120ms so WindowManager._mapWindow completes and priv->is_ready is true
                scheduleSoon(120);
            }
        });

        if (existingActor) {
            try {
                pending.firstFrameId = existingActor.connect('first-frame', () => {
                    scheduleSoon(80);
                });
            } catch {}
            scheduleSoon(200);
        }
    }

    _adoptReadyWindow(win, actor) {
        if (this._managed.has(win) || !actor)
            return;

        const title = win.get_title() || '';
        const {connector} = parseTitleInfo(title);
        const monIdx = resolveMonitorIndex(title);

        const entry = {
            actor,
            unmanageId: 0,
            posId: 0,
            sizeId: 0,
            refitId: 0,
            connector,
            monIdx,
        };

        entry.unmanageId = win.connect('unmanaged', () => {
            const e = this._managed.get(win);
            if (!e)
                return;
            this._managed.delete(win);
            if (e.refitId) {
                GLib.source_remove(e.refitId);
                e.refitId = 0;
            }
            try { win.disconnect(e.unmanageId); } catch {}
            try { win.disconnect(e.posId); } catch {}
            try { win.disconnect(e.sizeId); } catch {}
        });

        entry.posId = win.connect('position-changed', () => {
            this._syncActorTransform(win, entry);
        });
        entry.sizeId = win.connect('size-changed', () => {
            this._syncActorTransform(win, entry);
        });

        this._managed.set(win, entry);

        try {
            win.stick();
            win.lower();
            if (typeof win.make_below === 'function')
                win.make_below();
        } catch {}

        this._fitWindowToMonitor(win, entry);
        this._reparentToBackground(actor);
        this._syncActorTransform(win, entry);

        // One more pass after Mutter finishes any post-map configure/animation
        entry.refitId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 400, () => {
            entry.refitId = 0;
            if (this._managed.has(win)) {
                this._fitWindowToMonitor(win, entry);
                this._reparentToBackground(entry.actor);
                this._syncActorTransform(win, entry);
            }
            return GLib.SOURCE_REMOVE;
        });

        this._scheduleOcclusionCheck();
    }

    _fitWindowToMonitor(win, entry) {
        const title = win.get_title() || '';
        const monIdx = resolveMonitorIndex(title);
        if (entry)
            entry.monIdx = monIdx;
        const mon = Main.layoutManager.monitors[monIdx];
        if (!mon)
            return;

        const rect = windowRect(win);
        if (rect.width <= 0 || rect.height <= 0)
            return;

        try {
            safeUnmaximize(win);
            if (typeof win.move_to_monitor === 'function' && win.get_monitor() !== monIdx)
                win.move_to_monitor(monIdx);
            win.move_resize_frame(false, mon.x, mon.y, mon.width, mon.height);
        } catch {}
        this._syncActorTransform(win, entry);
    }

    _syncActorTransform(win, entry) {
        const actor = entry?.actor;
        const mon = Main.layoutManager.monitors[entry?.monIdx];
        if (!actor || !mon)
            return;
        const rect = windowRect(win);
        if (rect.width <= 0 || rect.height <= 0)
            return;
        try {
            // Cancel any leftover Mutter map fade/scale tween so actor is always 100% opaque
            actor.remove_all_transitions();
            actor.set_opacity(255);
            actor.set_scale(1.0, 1.0);
            // Offset any Mutter top-bar workarea clamp so wallpaper aligns to exact (mon.x, mon.y)
            const dx = mon.x - rect.x;
            const dy = mon.y - rect.y;
            actor.set_translation(dx, dy, 0);
            actor.show();
            console.log(`[RWallBridge] ${entry.connector || '?'} -> mon=${entry.monIdx} target=(${mon.x},${mon.y} ${mon.width}x${mon.height}) rect=(${rect.x},${rect.y} ${rect.width}x${rect.height}) trans=(${dx},${dy}) visible=${actor.visible} opacity=${actor.opacity}`);
        } catch {}
    }

    _reparentToBackground(actor) {
        const bgGroup = Main.layoutManager._backgroundGroup;
        if (!bgGroup || !actor)
            return;

        try {
            actor.remove_all_transitions();
            const parent = actor.get_parent();
            if (parent && parent !== bgGroup)
                parent.remove_child(actor);
            if (actor.get_parent() !== bgGroup)
                bgGroup.add_child(actor);
            // Keep live wallpaper strictly ABOVE GNOME's static MetaBackgroundActor children
            bgGroup.set_child_above_sibling(actor, null);
            actor.set_reactive(false);
            actor.set_opacity(255);
            actor.set_scale(1.0, 1.0);
            actor.show();
        } catch {}
    }

    _releaseWindow(win, entry) {
        if (entry.refitId) {
            GLib.source_remove(entry.refitId);
            entry.refitId = 0;
        }
        try { win.disconnect(entry.unmanageId); } catch {}
        try { win.disconnect(entry.posId); } catch {}
        try { win.disconnect(entry.sizeId); } catch {}

        const actor = entry.actor;
        if (!actor)
            return;
        try {
            actor.set_translation(0, 0, 0);
            const parent = actor.get_parent();
            if (parent && parent !== global.window_group) {
                parent.remove_child(actor);
                global.window_group.add_child(actor);
            }
            actor.set_reactive(true);
        } catch {}
    }

    _refitAll() {
        for (const [win, entry] of this._managed.entries()) {
            this._fitWindowToMonitor(win, entry);
            this._reparentToBackground(entry.actor);
        }
    }

    _connectorForMonitor(monIdx) {
        for (const entry of this._managed.values()) {
            if (entry.monIdx === monIdx && entry.connector)
                return entry.connector;
        }
        return null;
    }

    _scheduleOcclusionCheck() {
        if (this._occludeTimeoutId)
            GLib.source_remove(this._occludeTimeoutId);
        this._occludeTimeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 120, () => {
            this._occludeTimeoutId = 0;
            this._updateOccludedMonitors();
            return GLib.SOURCE_REMOVE;
        });
    }

    _updateOccludedMonitors() {
        const nextPaused = new Set();

        // While GNOME Overview is open, all wallpapers are visible as previews — resume cleanly.
        if ((this._pauseOnFullscreen || this._pauseOnMaximized) && !Main.overview.visible) {
            const count = Main.layoutManager.monitors.length;

            if (this._pauseOnFullscreen) {
                for (let i = 0; i < count; i++) {
                    if (global.display.get_monitor_in_fullscreen(i)) {
                        const conn = this._connectorForMonitor(i);
                        if (conn)
                            nextPaused.add(conn);
                    }
                }
            }

            const activeWs = global.workspace_manager.get_active_workspace();
            for (const actor of global.get_window_actors()) {
                const w = actor?.get_meta_window?.();
                if (!w || isRWallBackgroundWindow(w))
                    continue;
                if (w.minimized)
                    continue;
                if (typeof w.get_window_type === 'function' && w.get_window_type() !== Meta.WindowType.NORMAL)
                    continue;
                if (activeWs && !w.is_on_all_workspaces() && w.get_workspace() !== activeWs)
                    continue;
                if (typeof w.showing_on_its_workspace === 'function' && !w.showing_on_its_workspace())
                    continue;

                const monIdx = w.get_monitor();
                if (monIdx < 0 || monIdx >= count)
                    continue;

                const isFs = typeof w.is_fullscreen === 'function' && w.is_fullscreen();
                const isMax = isWindowMaximizedBoth(w);
                if ((this._pauseOnFullscreen && isFs) || (this._pauseOnMaximized && isMax)) {
                    const conn = this._connectorForMonitor(monIdx);
                    if (conn)
                        nextPaused.add(conn);
                }
            }
        }

        for (const oldOut of this._pausedOutputs) {
            if (!nextPaused.has(oldOut))
                this._sendRWallPause(false, `fullscreen:${oldOut}`);
        }
        for (const out of nextPaused) {
            if (!this._pausedOutputs.has(out))
                this._sendRWallPause(true, `fullscreen:${out}`);
        }
        this._pausedOutputs = nextPaused;
    }

    _sendRWallPause(paused, reason) {
        try {
            const homeBin = GLib.build_filenamev([GLib.get_home_dir(), '.local', 'bin', 'rwall']);
            const cmd = GLib.file_test(homeBin, GLib.FileTest.IS_EXECUTABLE) ? homeBin : 'rwall';
            const args = [cmd, paused ? 'pause' : 'resume'];
            if (reason)
                args.push('--reason', reason);
            Gio.Subprocess.new(args, Gio.SubprocessFlags.NONE);
        } catch {
            // Silently ignore if CLI is unavailable
        }
    }
}
