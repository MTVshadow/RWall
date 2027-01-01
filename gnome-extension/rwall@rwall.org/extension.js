/**
 * RWall Live Wallpaper Bridge for GNOME Shell (45–49)
 *
 * GNOME Mutter does not implement the Wayland `zwlr_layer_shell_v1` protocol,
 * so external apps cannot place themselves behind desktop windows on Wayland.
 * This thin extension catches `rwall-daemon --gnome` surfaces by their title
 * prefix (`org.rwall.background:<idx>:<connector>`), hides them from Overview
 * and Alt+Tab, fits them to their target monitor, and reparents their actors
 * into `Main.layoutManager._backgroundGroup` right on the wallpaper layer.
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

function parseMonitorIndex(title) {
    // Format: "org.rwall.background:<screenIndex>:<connectorName>"
    const rest = title.slice(RWALL_TITLE_PREFIX.length);
    const parts = rest.split(':');
    const idx = Number.parseInt(parts[0], 10);
    const count = Main.layoutManager.monitors.length;
    if (!Number.isNaN(idx) && idx >= 0 && idx < count)
        return idx;
    return Main.layoutManager.primaryIndex;
}

export default class RWallBridgeExtension extends Extension {
    enable() {
        this._signals = [];
        this._managed = new Map(); // Meta.Window -> { actor, unmanageId }
        this._pendingInspect = new Map(); // Meta.Window -> { titleId, unmanageId }
        this._pendingMap = new Map(); // Meta.Window -> { mapId, unmanageId }
        this._pausedByFullscreen = false;
        this._fsTimeoutId = 0;

        // Hide RWall surfaces from GNOME Overview
        this._origIsOverviewWindow = Workspace.Workspace.prototype._isOverviewWindow;
        const origOverview = this._origIsOverviewWindow;
        Workspace.Workspace.prototype._isOverviewWindow = function (win) {
            const metaWin = win?.metaWindow ?? win;
            if (isRWallBackgroundWindow(metaWin))
                return false;
            return origOverview.call(this, win);
        };

        // Hide RWall surfaces from Alt+Tab window switcher
        this._origGetWindowList = AltTab.WindowSwitcherPopup.prototype._getWindowList;
        const origSwitcher = this._origGetWindowList;
        AltTab.WindowSwitcherPopup.prototype._getWindowList = function () {
            const list = origSwitcher.call(this);
            return list.filter(w => !isRWallBackgroundWindow(w));
        };

        this._connect(global.display, 'window-created', (_disp, win) => {
            this._inspectWindow(win);
        });

        this._connect(Main.layoutManager, 'monitors-changed', () => {
            this._refitAll();
        });

        this._connect(global.display, 'in-fullscreen-changed', () => {
            this._scheduleFullscreenCheck();
        });

        // Adopt any already-running rwall-daemon surfaces
        for (const actor of global.get_window_actors()) {
            const win = actor?.get_meta_window?.();
            if (win)
                this._inspectWindow(win);
        }
    }

    disable() {
        if (this._fsTimeoutId) {
            GLib.source_remove(this._fsTimeoutId);
            this._fsTimeoutId = 0;
        }
        if (this._pausedByFullscreen) {
            this._sendRWallPause(false);
            this._pausedByFullscreen = false;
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

        // Disconnect global signals
        for (const {obj, id} of this._signals) {
            try {
                obj.disconnect(id);
            } catch {
                // ignore already-destroyed objects
            }
        }
        this._signals = [];

        // Disconnect pending window inspection / map signals cleanly
        for (const [win, p] of this._pendingInspect.entries()) {
            try { win.disconnect(p.titleId); } catch {}
            try { win.disconnect(p.unmanageId); } catch {}
        }
        this._pendingInspect.clear();

        for (const [win, p] of this._pendingMap.entries()) {
            try { global.window_manager.disconnect(p.mapId); } catch {}
            try { win.disconnect(p.unmanageId); } catch {}
        }
        this._pendingMap.clear();

        // Return reparented actors cleanly to global.window_group
        for (const [win, entry] of this._managed.entries()) {
            this._releaseWindow(win, entry);
        }
        this._managed.clear();
    }

    _connect(obj, signal, handler) {
        const id = obj.connect(signal, handler);
        this._signals.push({obj, id});
    }

    _inspectWindow(win) {
        if (!win || this._managed.has(win) || this._pendingInspect.has(win))
            return;

        if (isRWallBackgroundWindow(win)) {
            this._adoptWindow(win);
            return;
        }

        // Wayland clients often set their title asynchronously right after creation
        const cleanupInspect = () => {
            const p = this._pendingInspect.get(win);
            if (!p) return;
            this._pendingInspect.delete(win);
            try { win.disconnect(p.titleId); } catch {}
            try { win.disconnect(p.unmanageId); } catch {}
        };

        const titleId = win.connect('notify::title', () => {
            if (isRWallBackgroundWindow(win)) {
                cleanupInspect();
                this._adoptWindow(win);
            }
        });

        const unmanageId = win.connect('unmanaged', () => {
            cleanupInspect();
        });

        this._pendingInspect.set(win, {titleId, unmanageId});
    }

    _adoptWindow(win) {
        if (this._managed.has(win))
            return;

        const actor = win.get_compositor_private();
        if (!actor) {
            if (this._pendingMap.has(win))
                return;
            // Wait until Mutter maps the actor (cleanly tracked for unmanaged/disable)
            const cleanupMap = () => {
                const p = this._pendingMap.get(win);
                if (!p) return;
                this._pendingMap.delete(win);
                try { global.window_manager.disconnect(p.mapId); } catch {}
                try { win.disconnect(p.unmanageId); } catch {}
            };
            const mapId = global.window_manager.connect('map', (_wm, mappedActor) => {
                if (mappedActor.get_meta_window() === win) {
                    cleanupMap();
                    this._adoptWindow(win);
                }
            });
            const unmanageId = win.connect('unmanaged', () => {
                cleanupMap();
            });
            this._pendingMap.set(win, {mapId, unmanageId});
            return;
        }

        const unmanageId = win.connect('unmanaged', () => {
            const entry = this._managed.get(win);
            if (entry) {
                this._managed.delete(win);
                try {
                    win.disconnect(entry.unmanageId);
                } catch {}
            }
        });

        const entry = {actor, unmanageId};
        this._managed.set(win, entry);

        try {
            win.stick();
            win.lower();
            if (typeof win.make_below === 'function')
                win.make_below();
        } catch {}

        this._fitWindowToMonitor(win);
        this._reparentToBackground(actor);
    }

    _fitWindowToMonitor(win) {
        const title = win.get_title() || '';
        const monIdx = parseMonitorIndex(title);
        const mon = Main.layoutManager.monitors[monIdx];
        if (!mon)
            return;

        try {
            if (win.maximized_horizontally || win.maximized_vertically)
                win.unmaximize(Meta.MaximizeFlags.BOTH);
            win.move_resize_frame(false, mon.x, mon.y, mon.width, mon.height);
        } catch {}
    }

    _reparentToBackground(actor) {
        const bgGroup = Main.layoutManager._backgroundGroup;
        if (!bgGroup || !actor)
            return;

        try {
            const parent = actor.get_parent();
            if (parent && parent !== bgGroup)
                parent.remove_child(actor);
            if (actor.get_parent() !== bgGroup)
                bgGroup.add_child(actor);
            actor.set_reactive(false);
            actor.show();
        } catch {}
    }

    _releaseWindow(win, entry) {
        try {
            win.disconnect(entry.unmanageId);
        } catch {}

        const actor = entry.actor;
        if (!actor)
            return;
        try {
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
            this._fitWindowToMonitor(win);
            this._reparentToBackground(entry.actor);
        }
    }

    _scheduleFullscreenCheck() {
        if (this._fsTimeoutId)
            GLib.source_remove(this._fsTimeoutId);
        this._fsTimeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 120, () => {
            this._fsTimeoutId = 0;
            this._updateFullscreenPause();
            return GLib.SOURCE_REMOVE;
        });
    }

    _updateFullscreenPause() {
        let anyFullscreen = false;
        const count = Main.layoutManager.monitors.length;
        for (let i = 0; i < count; i++) {
            if (global.display.get_monitor_in_fullscreen(i)) {
                anyFullscreen = true;
                break;
            }
        }
        if (anyFullscreen !== this._pausedByFullscreen) {
            this._pausedByFullscreen = anyFullscreen;
            this._sendRWallPause(anyFullscreen);
        }
    }

    _sendRWallPause(paused) {
        try {
            const homeBin = GLib.build_filenamev([GLib.get_home_dir(), '.local', 'bin', 'rwall']);
            const cmd = GLib.file_test(homeBin, GLib.FileTest.IS_EXECUTABLE) ? homeBin : 'rwall';
            Gio.Subprocess.new([cmd, paused ? 'pause' : 'resume'], Gio.SubprocessFlags.NONE);
        } catch {
            // Silently ignore if CLI is unavailable
        }
    }
}
