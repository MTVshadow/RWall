/**
 * RWall Live Wallpaper Bridge for GNOME Shell (45–51)
 *
 * GNOME Mutter does not implement the Wayland `zwlr_layer_shell_v1` protocol.
 * Each `rwall-daemon --gnome` window actor stays inside `global.window_group`
 * with `opacity = 0` and `reactive = false`, while a live GPU `Clutter.Clone`
 * of its `MetaSurfaceActor` child is placed directly inside
 * `Main.layoutManager._backgroundGroup` at exact physical monitor bounds
 * `(mon.x, mon.y, mon.width, mon.height)`.
 */

import Clutter from 'gi://Clutter';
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

function isWindowTrulyMaximized(win, mon) {
    try {
        const flagged = typeof win.is_maximized === 'function'
            ? win.is_maximized()
            : (typeof win.get_maximized === 'function'
                ? win.get_maximized() === Meta.MaximizeFlags.BOTH
                : !!(win.maximized_horizontally && win.maximized_vertically));
        if (!flagged)
            return false;
        // Require the window to actually cover the monitor (ignore half-tiled / narrow windows)
        if (mon) {
            const r = win.get_frame_rect();
            if (r.width < mon.width * 0.92 || r.height < mon.height * 0.85)
                return false;
        }
        return true;
    } catch {
        return false;
    }
}

function safeUnmaximize(win) {
    try {
        const flagged = typeof win.is_maximized === 'function'
            ? win.is_maximized()
            : (typeof win.get_maximized === 'function'
                ? win.get_maximized() !== 0
                : !!(win.maximized_horizontally || win.maximized_vertically));
        if (!flagged || typeof win.unmaximize !== 'function')
            return;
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
        this._managed = new Map(); // Meta.Window -> { actor, surfaceActor, clone, unmanageId, childAddedId, surfaceDestroyId, refitId, connector, monIdx }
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

        if (Main.layoutManager._backgroundGroup) {
            this._connect(Main.layoutManager._backgroundGroup, 'child-added', (_grp, child) => {
                // Re-raise our clones whenever GNOME adds a fresh MetaBackgroundActor
                if (child?.name !== 'rwall-wallpaper-clone')
                    this._raiseAllClones();
            });
        }

        this._connect(global.display, 'window-created', (_disp, win) => {
            this._inspectWindow(win);
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.layoutManager, 'monitors-changed', () => {
            this._refitAll();
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'in-fullscreen-changed', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'restacked', () => {
            this._enforceSourceHidden();
            this._raiseAllClones();
            this._scheduleOcclusionCheck();
        });

        this._connect(global.display, 'notify::focus-window', () => {
            this._scheduleOcclusionCheck();
        });

        this._connect(global.workspace_manager, 'active-workspace-changed', () => {
            this._raiseAllClones();
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.overview, 'showing', () => {
            this._raiseAllClones();
            this._scheduleOcclusionCheck();
        });

        this._connect(Main.overview, 'hidden', () => {
            this._raiseAllClones();
            this._enforceSourceHidden();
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

    _placeCloneAboveBackground(clone) {
        const bgGroup = Main.layoutManager._backgroundGroup;
        const container = bgGroup?.get_parent?.() ?? global.window_group;
        if (!container || !clone)
            return;
        try {
            const oldParent = clone.get_parent();
            if (oldParent !== container) {
                if (oldParent)
                    oldParent.remove_child(clone);
                if (bgGroup && bgGroup.get_parent() === container)
                    container.insert_child_above(clone, bgGroup);
                else
                    container.insert_child_at_index(clone, 0);
            } else if (bgGroup && bgGroup.get_parent() === container) {
                container.set_child_above_sibling(clone, bgGroup);
            }
        } catch {}
    }

    _raiseAllClones() {
        for (const entry of this._managed.values()) {
            if (entry.clone)
                this._placeCloneAboveBackground(entry.clone);
        }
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

    _waitUntilReadyAndAdopt(win) {
        if (this._managed.has(win) || this._pendingReady.has(win))
            return;

        const existingActor = win.get_compositor_private();
        const existingRect = windowRect(win);
        if (existingActor && existingRect.width > 0 && existingRect.height > 0 && existingActor.get_first_child()) {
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
                const actor = win.get_compositor_private() || pending.actor;
                const r = windowRect(win);
                if (actor && actor.get_first_child() && r.width > 0 && r.height > 0) {
                    finish();
                    return GLib.SOURCE_REMOVE;
                }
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
            surfaceActor: null,
            clone: null,
            unmanageId: 0,
            childAddedId: 0,
            sizeId: 0,
            firstFrameId: 0,
            surfaceDestroyId: 0,
            refitId: 0,
            connector,
            monIdx,
        };

        entry.unmanageId = win.connect('unmanaged', () => {
            const e = this._managed.get(win);
            if (!e)
                return;
            this._managed.delete(win);
            this._cleanupEntry(win, e, false);
        });

        entry.childAddedId = actor.connect('child-added', () => {
            if (this._managed.has(win))
                this._attachClone(win, entry);
        });

        // Re-fit clone as soon as Mutter commits the first non-zero buffer (fixes 2nd monitor starting at 0x0)
        entry.sizeId = win.connect('size-changed', () => {
            if (this._managed.has(win)) {
                this._hideSourceActor(entry.actor);
                this._attachClone(win, entry);
                this._fitCloneToMonitor(win, entry);
            }
        });
        try {
            entry.firstFrameId = actor.connect('first-frame', () => {
                if (this._managed.has(win)) {
                    this._hideSourceActor(entry.actor);
                    this._attachClone(win, entry);
                    this._fitCloneToMonitor(win, entry);
                }
            });
        } catch {}

        this._managed.set(win, entry);

        try {
            win.stick();
            win.lower();
            if (typeof win.make_below === 'function')
                win.make_below();
            safeUnmaximize(win);
            if (typeof win.move_to_monitor === 'function' && win.get_monitor() !== monIdx)
                win.move_to_monitor(monIdx);
        } catch {}

        this._hideSourceActor(actor);
        this._attachClone(win, entry);

        // Re-verify once after 450ms once Mutter finishes monitor transfer & buffer commit
        entry.refitId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 450, () => {
            entry.refitId = 0;
            if (this._managed.has(win)) {
                try {
                    safeUnmaximize(win);
                    if (typeof win.move_to_monitor === 'function' && win.get_monitor() !== entry.monIdx)
                        win.move_to_monitor(entry.monIdx);
                } catch {}
                this._hideSourceActor(entry.actor);
                this._attachClone(win, entry);
                this._fitCloneToMonitor(win, entry);
            }
            return GLib.SOURCE_REMOVE;
        });

        this._scheduleOcclusionCheck();
    }

    _hideSourceActor(actor) {
        if (!actor)
            return;
        try {
            actor.remove_all_transitions();
            actor.set_opacity(0);
            actor.set_reactive(false);
        } catch {}
    }

    _enforceSourceHidden() {
        for (const entry of this._managed.values())
            this._hideSourceActor(entry.actor);
    }

    _attachClone(win, entry) {
        const bgGroup = Main.layoutManager._backgroundGroup;
        if (!bgGroup || !entry?.actor)
            return;

        const surfaceActor = entry.actor.get_first_child();
        if (!surfaceActor)
            return;

        if (entry.clone && entry.surfaceActor === surfaceActor) {
            this._fitCloneToMonitor(win, entry);
            return;
        }

        if (entry.surfaceDestroyId && entry.surfaceActor) {
            try { entry.surfaceActor.disconnect(entry.surfaceDestroyId); } catch {}
            entry.surfaceDestroyId = 0;
        }

        if (entry.clone) {
            try {
                const p = entry.clone.get_parent();
                if (p)
                    p.remove_child(entry.clone);
                entry.clone.destroy();
            } catch {}
            entry.clone = null;
        }

        entry.surfaceActor = surfaceActor;
        try {
            entry.surfaceDestroyId = surfaceActor.connect('destroy', () => {
                entry.surfaceActor = null;
                entry.surfaceDestroyId = 0;
            });
        } catch {}

        try {
            surfaceActor.set_opacity(255);
            const clone = new Clutter.Clone({
                name: 'rwall-wallpaper-clone',
                source: surfaceActor,
                reactive: false,
            });
            entry.clone = clone;
            this._placeCloneAboveBackground(clone);
            this._fitCloneToMonitor(win, entry);
        } catch (err) {
            console.error(`[RWallBridge] clone failed: ${err}`);
        }
    }

    _fitCloneToMonitor(win, entry) {
        if (!entry?.clone)
            return;
        const mon = Main.layoutManager.monitors[entry.monIdx];
        if (!mon)
            return;
        try {
            // Keep clone in global.window_group directly above _backgroundGroup (NOT inside
            // Meta.BackgroundGroup, whose partial-damage C culling lets GNOME's background
            // bleed through window drop-shadows and bottom margins).
            this._placeCloneAboveBackground(entry.clone);

            entry.clone.set_position(mon.x, mon.y);
            entry.clone.set_size(mon.width, mon.height);
            entry.clone.set_opacity(255);
            entry.clone.show();

            const sr = entry.surfaceActor;
            const wr = windowRect(win);
            console.log(
                `[RWallBridge] clone ${entry.connector || '?'} -> mon=${entry.monIdx} ` +
                `target=(${mon.x},${mon.y} ${mon.width}x${mon.height}) ` +
                `winMon=${win.get_monitor()} winRect=(${wr.x},${wr.y} ${wr.width}x${wr.height}) ` +
                `src=(${sr?.width}x${sr?.height}) cloneMapped=${entry.clone.mapped}`
            );
        } catch {}
    }

    _cleanupEntry(win, entry, restoreActor) {
        if (entry.refitId) {
            GLib.source_remove(entry.refitId);
            entry.refitId = 0;
        }
        try { win.disconnect(entry.unmanageId); } catch {}
        if (entry.sizeId) {
            try { win.disconnect(entry.sizeId); } catch {}
        }
        if (entry.childAddedId && entry.actor) {
            try { entry.actor.disconnect(entry.childAddedId); } catch {}
        }
        if (entry.firstFrameId && entry.actor) {
            try { entry.actor.disconnect(entry.firstFrameId); } catch {}
        }
        if (entry.surfaceDestroyId && entry.surfaceActor) {
            try { entry.surfaceActor.disconnect(entry.surfaceDestroyId); } catch {}
        }
        if (entry.clone) {
            try {
                const parent = entry.clone.get_parent();
                if (parent)
                    parent.remove_child(entry.clone);
                entry.clone.destroy();
            } catch {}
            entry.clone = null;
        }
        if (restoreActor && entry.actor) {
            try {
                entry.actor.set_opacity(255);
                entry.actor.set_reactive(true);
            } catch {}
        }
    }

    _releaseWindow(win, entry) {
        this._cleanupEntry(win, entry, true);
    }

    _refitAll() {
        for (const [win, entry] of this._managed.entries()) {
            const title = win.get_title() || '';
            entry.monIdx = resolveMonitorIndex(title);
            this._hideSourceActor(entry.actor);
            this._attachClone(win, entry);
            this._fitCloneToMonitor(win, entry);
        }
        this._raiseAllClones();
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
        const pauseByWin = new Map();

        // While GNOME Overview is open, all wallpapers are visible as previews — resume cleanly.
        if ((this._pauseOnFullscreen || this._pauseOnMaximized) && !Main.overview.visible) {
            const count = Main.layoutManager.monitors.length;
            const activeWs = global.workspace_manager.get_active_workspace();

            for (const actor of global.get_window_actors()) {
                const w = actor?.get_meta_window?.();
                if (!w || isRWallBackgroundWindow(w))
                    continue;
                if (w.minimized)
                    continue;
                if (typeof w.is_override_redirect === 'function' && w.is_override_redirect())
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
                const mon = Main.layoutManager.monitors[monIdx];

                const isFs = typeof w.is_fullscreen === 'function' && w.is_fullscreen();
                const isMax = isWindowTrulyMaximized(w, mon);
                if ((this._pauseOnFullscreen && isFs) || (this._pauseOnMaximized && isMax)) {
                    const conn = this._connectorForMonitor(monIdx);
                    if (conn && !nextPaused.has(conn)) {
                        nextPaused.add(conn);
                        const r = w.get_frame_rect();
                        pauseByWin.set(conn, `${w.get_wm_class() || w.get_title() || '?'} (fs=${isFs} max=${isMax} ${r.width}x${r.height})`);
                    }
                }
            }
        }

        for (const oldOut of this._pausedOutputs) {
            if (!nextPaused.has(oldOut)) {
                console.log(`[RWallBridge] resume fullscreen:${oldOut}`);
                this._sendRWallPause(false, `fullscreen:${oldOut}`);
            }
        }
        for (const out of nextPaused) {
            if (!this._pausedOutputs.has(out)) {
                console.log(`[RWallBridge] pause fullscreen:${out} by ${pauseByWin.get(out)}`);
                this._sendRWallPause(true, `fullscreen:${out}`);
            }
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
