const std = @import("std");
const g = @import("win.zig");
const w = g.w;
const core = @import("core.zig");
const examples = @import("examples.zig");
const workshop = @import("workshop.zig");
const practice = @import("practice.zig");
const rect = g.rect;
const box = g.box;
const text = g.text;
const dot = g.dot;
const line = g.line;
const int = g.int;
const cards = core.cards;
const Point = g.Point;
const Action = core.Action;
const Mode = enum { learn, exam, review };
var history = [_]core.Review{.{}} ** cards.len;
var saved = true;
var index: usize = 0;
var mode: Mode = .learn;
var queue: [cards.len]usize = undefined;
var total: usize = 0;
var pos: usize = 0;
var score: usize = 0;
var summary = false;
var first: usize = 0;
var filter: [32]u8 = undefined;
var length: usize = 0;
var mouse = Point{ .x = -1, .y = -1 };
var stroke = core.Stroke{};
var held = false;
var wait: u64 = 0;
var hover: u64 = 0;
var auto = false;
var solved = false;
var hint = false;
var missed = false;
var message: []const u8 = "";
var started: u64 = 0;
var phase: i32 = 0;
var pointer = false;
var reduced = false;
var recall = false;
var demo = false;
var menu = false;
var result: ?core.Drop = null;
var endpoint = Point{ .x = 0, .y = 0 };
var details = false;
var activateSince: u64 = 0;
var activated = false;
const ink = 0x171717;
const muted = 0x505963;
const slate = 0xe5e9ee;
const paper = 0xffffff;
const rule = 0xb7bdc4;
const blue = 0x005a9e;
const hoverFill = 0xe4f3ff;
const selected = 0xcce8ff;
const success = 0x087338;
const warning = 0xa73510;
const pad = rect(408, 204, 782, 300);
const rowHeight = 22;
var list = rect(8, 108, 386, 660);
var rows: usize = 30;
var scrolling = false;
var thumbOffset: i32 = 0;
fn thumb(n: usize) g.Rect {
    return rect(383, list.y + int(first * rows * rowHeight / n), 9, int(rows * rows * rowHeight / n));
}
fn scrollToPointer() void {
    var ids: [cards.len]usize = undefined;
    const n = collect(&ids);
    if (n > rows) {
        const pixels = list.height - thumb(n).height;
        const y = std.math.clamp(mouse.y - list.y - thumbOffset, 0, pixels);
        first = @intCast(w.MulDiv(y, int(n - rows), pixels));
    }
    refresh();
}
var tmp: [512]u8 = undefined;
fn fmt(comptime format: []const u8, args: anytype) []const u8 {
    return std.fmt.bufPrint(&tmp, format, args) catch "";
}
fn card() core.Card {
    return cards[index];
}
fn hidden() bool {
    return !guided() and !hint and !solved;
}
fn guided() bool {
    return mode == .learn and !recall;
}
fn refresh() void {
    _ = w.InvalidateRect(g.window, null, 0);
}
fn release() void {
    held = false;
    if (w.GetCapture() == g.window) _ = w.ReleaseCapture();
}
fn showAnswer() void {
    if (summary or solved or held or menu) return;
    hover = 0;
    hint = !guided();
    demo = !reduced or !demo;
    wait = 0;
    auto = false;
    stroke = .{};
    message = "";
    started = g.now();
    refresh();
}
fn reset(i: usize) void {
    release();
    index = i;
    activated = false;
    activateSince = 0;
    recall = false;
    demo = false;
    menu = false;
    result = null;
    started = g.now();
    wait = 0;
    hover = 0;
    auto = false;
    solved = false;
    hint = false;
    missed = false;
    message = "";
    stroke = .{};
    refresh();
}
fn due(i: usize) bool {
    return history[i].attempts > 0 and history[i].due <= day;
}
var day: u32 = 0;
fn visible(i: usize) bool {
    const c = cards[i];
    if (c.section != card().section) return false;
    if (length == 0) return true;
    for ([_][]const u8{ c.goal, c.target, c.tip, c.action.label(), c.mods.label() }) |s| if (std.ascii.indexOfIgnoreCase(s, filter[0..length]) != null) return true;
    return false;
}
fn collect(out: *[cards.len]usize) usize {
    var n: usize = 0;
    for (0..cards.len) |i| if (visible(i)) {
        out[n] = i;
        n += 1;
    };
    return n;
}
fn browse(i: usize) void {
    mode = .learn;
    summary = false;
    reset(i);
    var ids: [cards.len]usize = undefined;
    const n = collect(&ids);
    for (ids[0..n], 0..) |id, k| if (id == i) {
        if (k < first or k >= first + rows) first = @min(k, n -| rows);
        break;
    };
}
fn step(back: bool) void {
    var ids: [cards.len]usize = undefined;
    const n = collect(&ids);
    if (n == 0) return;
    for (ids[0..n], 0..) |id, k| if (id == index) {
        browse(ids[if (back) (k + n - 1) % n else (k + 1) % n]);
        return;
    };
    browse(ids[0]);
}
fn session(m: Mode) void {
    length = 0;
    mode = m;
    total = 0;
    pos = 0;
    score = 0;
    first = 0;
    day = g.today();
    for (cards, 0..) |c, i| {
        if (if (m == .exam) c.section == card().section else due(i)) {
            queue[total] = i;
            total += 1;
        }
    }
    var random = std.Random.DefaultPrng.init(g.now());
    random.random().shuffle(usize, queue[0..total]);
    if (m == .exam) total = @min(total, 10);
    summary = total == 0;
    reset(if (summary) index else queue[0]);
}
fn grade(q: u32) void {
    if (guided() or summary or (!solved and (!hint or q != 1))) return;
    day = g.today();
    history[index].id = card().id;
    history[index].grade(if (missed or hint) @min(q, 2) else q, day);
    saved = g.save(&history);
    if (mode == .learn) {
        step(false);
        return;
    }
    if (!missed and !hint and q >= 3) score += 1;
    pos += 1;
    if (pos == total) {
        summary = true;
        refresh();
    } else reset(queue[pos]);
}
fn fail(reason: []const u8) void {
    message = if (hidden()) "That did not match. Try again or show the answer." else reason;
    missed = true;
    activated = false;
    activateSince = 0;
    demo = false;
    hover = 0;
    auto = false;
    wait = 0;
    stroke = .{};
    refresh();
}
fn pass() void {
    endpoint = mouse;
    demo = false;
    hover = 0;
    wait = 0;
    auto = false;
    solved = true;
    message = "";
    refresh();
}
fn mods() u8 {
    var m: u8 = 0;
    if (w.GetKeyState(w.VK_CONTROL) < 0) m |= 1;
    if (w.GetKeyState(w.VK_SHIFT) < 0) m |= 2;
    if (w.GetKeyState(w.VK_MENU) < 0) m |= 4;
    return m;
}
fn target() g.Rect {
    if (core.Lesson.at(index)) |lesson| return practice.startArea(lesson);
    return examples.get(index).?.start;
}
fn begin(b: Action) void {
    if (held or solved or summary or menu or !pad.has(mouse)) return;
    demo = false;
    message = "";
    if (!target().has(mouse)) {
        message = if (core.Lesson.at(index)) |lesson| practice.startTip(lesson) else if (hidden()) "Try the target named above." else "Start on the control outlined in blue.";
        refresh();
        return;
    }
    hover = 0;
    wait = 0;
    auto = false;
    activated = false;
    activateSince = 0;
    stroke.begin(b, mods(), mouse, g.now(), w.GetDoubleClickTime());
    held = true;
    _ = w.SetCapture(g.window);
    refresh();
}
fn finish(b: Action) void {
    if (!held or b != stroke.button) return;
    stroke.move(mouse);
    release();
    const c = card();
    if (core.Lesson.at(index)) |lesson| {
        if (stroke.button != (if (lesson == .choose) Action.right else Action.click))
            return fail(if (lesson == .choose) "Use the right mouse button to open the menu on drop." else "Try again with the left mouse button.");
        if (stroke.mods != @intFromEnum(c.mods) or mods() != @intFromEnum(c.mods)) {
            return fail(switch (lesson) {
                .copy => "Hold Ctrl before pressing the left button. Release the mouse first, then Ctrl.",
                .move => "Hold Shift before pressing the left button. Release the mouse first, then Shift.",
                .column => "Hold Alt from the start of the selection until you release the mouse.",
                else => "Release the keyboard keys and try again.",
            });
        }
        if (lesson == .words and stroke.clicks == 1 and !stroke.moved) {
            wait = g.now() + w.GetDoubleClickTime();
            message = "";
            return;
        }
        if (!stroke.matches(c.action)) return fail(if (lesson == .words)
            "Click twice on the same word. Keep the second press down while dragging."
        else
            "Keep the button down while moving, then release at the destination.");
        if (practice.checkEnd(lesson, stroke.start, mouse)) |reason| return fail(reason);
        switch (lesson) {
            .choose => {
                menu = true;
                refresh();
                return;
            },
            .copy => result = .copy,
            .move => result = .move,
            else => {},
        }
        return pass();
    }
    const e = examples.get(index).?;
    if (b != c.action.button()) return fail("Check the highlighted mouse control and try again.");
    if (stroke.mods != @intFromEnum(c.mods) or mods() != stroke.mods)
        return fail(if (c.mods == .none) "Release the keyboard keys before starting this gesture." else "Hold the indicated keys before pressing the button and through release.");
    if (!stroke.moved and stroke.clicks < c.action.count()) {
        wait = g.now() + w.GetDoubleClickTime();
        message = "";
        refresh();
        return;
    }
    if (!stroke.matches(c.action)) return fail(if (c.action == .shake) "Hold left and change direction three times." else if (c.action.moves()) "Hold the final press while moving." else "Keep the pointer still and check the click count.");
    if (c.action == .auto) {
        auto = true;
        refresh();
        return;
    }
    if (e.id == .activateDrop and !activated) return fail("Hold the file over Notes until its window appears, then drop inside it.");
    if (!e.accepts(mouse)) return fail("Finish inside the green outline. Keep the button down until you get there.");
    pass();
}
fn wheel(horizontal: bool, positive: bool) void {
    if (list.has(mouse) and mode == .learn) {
        var ids: [cards.len]usize = undefined;
        const n = collect(&ids);
        first = if (positive) first -| 3 else @min(first + 3, n -| rows);
        refresh();
        return;
    }
    if (held or summary or solved or menu) return;
    if (!target().has(mouse)) {
        if (pad.has(mouse)) {
            demo = false;
            message = if (hidden()) "Try the target named above." else "Point inside the blue outline before scrolling.";
            refresh();
        }
        return;
    }
    demo = false;
    const a: Action = if (horizontal) (if (positive) .rightTilt else .leftTilt) else if (positive) .up else .down;
    if (a != card().action) return fail("Check the wheel direction. Rolling and tilting send different inputs.");
    if (mods() != @intFromEnum(card().mods)) return fail(if (card().mods == .none) "Release the keys before using the wheel." else "Hold the highlighted keys while using the wheel.");
    pass();
}
fn proc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
    const high: i16 = @bitCast(@as(u16, @truncate(wp >> 16)));
    if (msg >= w.WM_MOUSEFIRST and msg <= w.WM_MOUSELAST) {
        const bits: usize = @bitCast(lp);
        var p = w.POINT{ .x = @as(i16, @bitCast(@as(u16, @truncate(bits)))), .y = @as(i16, @bitCast(@as(u16, @truncate(bits >> 16)))) };
        if (msg == w.WM_MOUSEWHEEL or msg == w.WM_MOUSEHWHEEL) _ = w.ScreenToClient(hwnd, &p);
        mouse = g.logical(.{ .x = p.x, .y = p.y });
    }
    switch (msg) {
        w.WM_DESTROY => w.PostQuitMessage(0),
        w.WM_GETMINMAXINFO => {
            const info: *w.MINMAXINFO = @ptrFromInt(@as(usize, @bitCast(lp)));
            info.ptMinTrackSize = .{ .x = 850, .y = 600 };
        },
        w.WM_DPICHANGED => {
            const r: *w.RECT = @ptrFromInt(@as(usize, @bitCast(lp)));
            _ = w.SetWindowPos(hwnd, null, r.left, r.top, r.right - r.left, r.bottom - r.top, w.SWP_NOZORDER | w.SWP_NOACTIVATE);
        },
        w.WM_SIZE => refresh(),
        w.WM_ERASEBKGND => return 1,
        w.WM_PAINT => {
            var ps: w.PAINTSTRUCT = undefined;
            const out = w.BeginPaint(hwnd, &ps);
            if (g.start(out)) {
                draw();
                g.end(out);
            }
            _ = w.EndPaint(hwnd, &ps);
        },
        w.WM_TIMER => {
            const t = g.now();
            if (wait != 0 and t > wait) fail(if (card().action == .words) "Press again sooner on the same word and hold the second press." else "Too few clicks. Try again at the same spot.");
            if (demo and !reduced and t - started >= 3600) {
                demo = false;
                refresh();
            }
            if (hover != 0 and !solved and !held) {
                if (t - hover >= 1000 and mods() == 0) pass();
                refresh();
            }
            if (activateSince != 0 and held and t - activateSince >= 450) {
                activated = true;
                activateSince = 0;
                refresh();
            }
            if (!reduced and !summary and !solved and !hidden() and !held and demo and t - started < 4200) refresh();
        },
        w.WM_KILLFOCUS, w.WM_CANCELMODE => {
            release();
            demo = false;
            menu = false;
            hover = 0;
            auto = false;
            wait = 0;
            if (!solved) stroke = .{};
            refresh();
        },
        w.WM_CAPTURECHANGED => {
            held = false;
            scrolling = false;
        },
        w.WM_MOUSELEAVE => {
            mouse = .{ .x = -1, .y = -1 };
            hover = 0;
            refresh();
        },
        w.WM_MOUSEMOVE => {
            if (scrolling) {
                scrollToPointer();
                return 0;
            }
            var tracker = w.TRACKMOUSEEVENT{ .cbSize = @sizeOf(w.TRACKMOUSEEVENT), .dwFlags = w.TME_LEAVE, .hwndTrack = hwnd, .dwHoverTime = 0 };
            _ = w.TrackMouseEvent(&tracker);
            if (held) stroke.move(mouse);
            if (examples.get(index)) |e| {
                if (held and !activated and e.id == .activateDrop) {
                    if (workshop.appTarget.has(mouse)) {
                        if (activateSince == 0) activateSince = g.now();
                    } else activateSince = 0;
                }
                if (auto and e.accepts(mouse)) pass();
            }
            if (!held and !summary and !solved and target().has(mouse) and card().action == .hover and mods() == 0) {
                if (hover == 0) {
                    demo = false;
                    message = "";
                    hover = g.now();
                }
            } else hover = 0;
            refresh();
        },
        w.WM_MOUSEWHEEL, w.WM_MOUSEHWHEEL => wheel(msg == w.WM_MOUSEHWHEEL, high > 0),
        w.WM_APPCOMMAND => {
            // Some thumb-button drivers send navigation commands instead of XBUTTON.
            const command = (@as(usize, @bitCast(lp)) >> 16) & 0xfff;
            if (command != w.APPCOMMAND_BROWSER_BACKWARD and command != w.APPCOMMAND_BROWSER_FORWARD)
                return w.DefWindowProcA(hwnd, msg, wp, lp);
            if (!held and !summary and !solved and !menu and target().has(mouse)) {
                demo = false;
                const action: Action = if (command == w.APPCOMMAND_BROWSER_BACKWARD) .back else .forward;
                if (card().action == action and mods() == 0) pass() else fail("Check the navigation button and modifiers.");
            }
            return 1;
        },
        w.WM_LBUTTONDOWN => if (!controls()) begin(.click),
        w.WM_RBUTTONDOWN => begin(.right),
        w.WM_MBUTTONDOWN => begin(.middle),
        w.WM_XBUTTONDOWN => {
            begin(if (high == 1) .back else .forward);
            return 1;
        },
        w.WM_LBUTTONUP => if (scrolling) release() else finish(.click),
        w.WM_RBUTTONUP => finish(.right),
        w.WM_MBUTTONUP => finish(.middle),
        w.WM_XBUTTONUP => {
            finish(if (high == 1) .back else .forward);
            return 1;
        },
        w.WM_CONTEXTMENU => return 0,
        w.WM_SYSCOMMAND => if ((wp & 0xfff0) != w.SC_KEYMENU) return w.DefWindowProcA(hwnd, msg, wp, lp),
        w.WM_SETCURSOR => {
            if ((lp & 0xffff) != w.HTCLIENT) return w.DefWindowProcA(hwnd, msg, wp, lp);
            const scene = core.Lesson.at(index);
            const example = examples.get(index);
            const overText = (scene == .words or scene == .column or (example != null and example.?.surface == .text)) and !summary and !solved and target().has(mouse);
            const cursor: usize = if (overText) 32513 else if (pointer) 32649 else 32512;
            _ = w.SetCursor(w.LoadCursorA(null, @ptrFromInt(cursor)));
            return 1;
        },
        w.WM_KEYUP, w.WM_SYSKEYDOWN, w.WM_SYSKEYUP => {
            if (wp == w.VK_CONTROL or wp == w.VK_SHIFT or wp == w.VK_MENU) {
                demo = false;
                refresh();
            }
            return w.DefWindowProcA(hwnd, msg, wp, lp);
        },
        w.WM_KEYDOWN => {
            if (wp == w.VK_CONTROL or wp == w.VK_SHIFT) {
                demo = false;
                refresh();
            }
            if (menu and wp == w.VK_ESCAPE) {
                chooseDrop(.cancel);
                return 0;
            }
            if (wp == w.VK_ESCAPE) {
                length = 0;
                first = 0;
                browse(index);
            }
            if ((wp == w.VK_RIGHT or wp == w.VK_DOWN) and mode == .learn) step(false);
            if ((wp == w.VK_LEFT or wp == w.VK_UP) and mode == .learn) step(true);
            if (wp == w.VK_RETURN and solved) {
                if (guided()) tryRecall() else grade(4);
            }
            if (wp == w.VK_F1) showAnswer();
        },
        w.WM_CHAR => {
            if (mode == .learn) {
                if (wp == 8) length -|= 1 else if (wp >= 32 and wp < 127 and length < filter.len) {
                    filter[length] = @intCast(wp);
                    length += 1;
                }
                first = 0;
                refresh();
            }
        },
        else => return w.DefWindowProcA(hwnd, msg, wp, lp),
    }
    return 0;
}
const examBtn = rect(929, 6, 125, 27);
const reviewBtn = rect(1061, 6, 129, 27);
const prevBtn = rect(1000, 514, 92, 29);
const nextBtn = rect(1098, 514, 92, 29);
const demoBtn = rect(408, 514, 140, 29);
const clearBtn = rect(337, 48, 57, 27);
const motionBtn = rect(555, 514, 115, 29);
const againRecallBtn = rect(677, 514, 115, 29);
const recallBtn = rect(680, 514, 177, 29);
const discoverNext = rect(901, 514, 289, 29);
fn tryRecall() void {
    reset(index);
    recall = true;
}
fn chooseDrop(choice: core.Drop) void {
    menu = false;
    result = choice;
    pass();
}
const returnBtn = rect(207, 310, 175, 29);
const skipBtn = rect(20, 310, 175, 29);
const againBtn = rect(670, 322, 248, 31);
const tabPos = [_]i32{ 8, 119, 215, 324, 424, 519 };
fn tab(i: usize) g.Rect {
    return rect(g.left + tabPos[i], 6, tabPos[i + 1] - tabPos[i] + 1, 32);
}
fn rowRect(k: usize) g.Rect {
    return rect(list.x + 1, list.y + int(k) * rowHeight, list.width - 13, rowHeight);
}
fn rateBtn(k: usize) g.Rect {
    return rect(408 + int(k) * 197, 514, 190, 29);
}
const grades = [_]u32{ 1, 3, 4, 5 };
fn controls() bool {
    if (held) return true;
    if (menu) {
        if (practice.menuItem(mouse)) |choice| chooseDrop(choice) else {
            menu = false;
            stroke = .{};
            refresh();
        }
        return true;
    }
    if (rect(408, g.bottom - 28, 782, 28).has(mouse)) {
        details = !details;
        refresh();
        return true;
    }
    for (0..5) |s| if (tab(s).has(mouse)) {
        for (cards, 0..) |c, i| if (c.section == s) {
            length = 0;
            first = 0;
            browse(i);
            return true;
        };
    };
    if (examBtn.has(mouse)) {
        session(.exam);
        return true;
    }
    if (reviewBtn.has(mouse)) {
        session(.review);
        return true;
    }
    if (mode != .learn and returnBtn.has(mouse)) {
        browse(index);
        return true;
    }
    if (summary) {
        if (againBtn.has(mouse)) {
            if (total == 0) browse(index) else session(mode);
        }
        return true;
    }
    if (mode != .learn and !solved and skipBtn.has(mouse)) {
        missed = true;
        solved = true;
        grade(0);
        return true;
    }
    if (mode == .learn) {
        if (clearBtn.has(mouse)) {
            length = 0;
            first = 0;
            refresh();
            return true;
        }
        var ids: [cards.len]usize = undefined;
        const n = collect(&ids);
        if (n > rows and list.has(mouse) and mouse.x >= 382) {
            const handle = thumb(n);
            thumbOffset = if (handle.has(mouse)) mouse.y - handle.y else @divTrunc(handle.height, 2);
            scrolling = true;
            _ = w.SetCapture(g.window);
            scrollToPointer();
            return true;
        }
        if (relatedAt(mouse)) |i| {
            length = 0;
            browse(i);
            return true;
        }
        for (0..@min(n -| first, rows)) |k| if (rowRect(k).has(mouse)) {
            browse(ids[first + k]);
            return true;
        };
    }
    if (guided()) {
        if (recallBtn.has(mouse)) {
            tryRecall();
            return true;
        }
        if (solved) {
            if (demoBtn.has(mouse)) reset(index);
            if (discoverNext.has(mouse)) {
                length = 0;
                browse(core.suggestedAfter(index));
            }
            return true;
        }
    }
    if (solved) {
        for (grades, 0..) |q, k| if (rateBtn(k).has(mouse)) {
            grade(q);
            return true;
        };
        return true;
    }
    if (demoBtn.has(mouse)) {
        showAnswer();
        return true;
    }
    if (hint and againRecallBtn.has(mouse)) {
        grade(1);
        return true;
    }
    if (motionBtn.has(mouse) and !hidden()) {
        reduced = !reduced;
        demo = false;
        started = g.now();
        refresh();
        return true;
    }
    if (mode == .learn and (prevBtn.has(mouse) or nextBtn.has(mouse))) {
        step(prevBtn.has(mouse));
        return true;
    }
    return false;
}
fn hot(r: g.Rect) bool {
    if (!r.has(mouse)) return false;
    pointer = true;
    return true;
}
fn button(r: g.Rect, s: []const u8, primary: bool) void {
    const over = hot(r);
    g.frame(r, if (over or primary) blue else 0x999999, if (over) hoverFill else 0xe9e9e9);
    if (primary) g.frame(rect(r.x + 1, r.y + 1, r.width - 2, r.height - 2), blue, if (over) hoverFill else 0xf5f5f5);
    text(r, 14, .normal, ink, .center, s);
}
fn label(x: i32, y: i32, width: i32, s: []const u8, c: u32) void {
    text(rect(x, y, width, 23), 14, .normal, c, .start, s);
}
fn meter(x: i32, y: i32, width: i32, n: usize, all: usize, c: u32) void {
    box(rect(x, y, width, 6), slate);
    if (n > 0) box(rect(x, y, @divTrunc(width * int(n), int(all)), 6), c);
}
fn related(out: *[cards.len]usize) usize {
    var n: usize = 0;
    const scene = if (guided()) core.Lesson.at(index) else null;
    for (cards, 0..) |other, i| {
        if (i == index or other.section != card().section) continue;
        const include = if (scene == .words)
            std.mem.eql(u8, other.target, "Page text") or std.mem.eql(u8, other.target, "Page paragraph")
        else if (scene == .column)
            (other.action.moves() or other.action == .triple) and
                (std.mem.eql(u8, other.target, "Console output") or std.mem.eql(u8, other.target, "Console row"))
        else
            std.mem.eql(u8, other.target, card().target);
        if (!include) continue;
        out[n] = i;
        n += 1;
    }
    // A unique target can still teach a familiar gesture in another context.
    if (guided() and n == 0) {
        for (cards, 0..) |other, i| {
            if (i == index or other.action != card().action or other.mods != card().mods) continue;
            out[n] = i;
            n += 1;
        }
    }
    return @min(n, @as(usize, @intCast(@divTrunc(g.bottom - 615, rowHeight))));
}
fn comparisonRow(k: usize) g.Rect {
    return rect(409, 588 + int(k) * rowHeight, 780, rowHeight);
}
fn relatedAt(p: Point) ?usize {
    if (p.y < 588) return null;
    var ids: [cards.len]usize = undefined;
    for (ids[0..related(&ids)], 0..) |i, k| if (comparisonRow(k).has(p)) return i;
    return null;
}
fn comparison() void {
    var ids: [cards.len]usize = undefined;
    const n = related(&ids);
    text(rect(408, 548, 770, 20), 14, .bold, ink, .start, if (guided() and core.Lesson.at(index) != null) switch (core.Lesson.at(index).?) {
        .words => "Other ways to select text in Firefox",
        .column => "Other ways to select terminal output",
        else => "Other ways to work with this file",
    } else "Related gestures");
    g.frame(rect(408, 568, 782, 21 + int(n) * rowHeight), rule, paper);
    box(rect(409, 569, 780, 19), slate);
    const otherTargets = n != 0 and !std.mem.eql(u8, cards[ids[0]].target, card().target) and core.Lesson.at(index) == null;
    label(415, 567, 251, if (otherTargets) "Section / Target" else if (hidden()) "Target" else "Gesture", ink);
    label(677, 567, 504, "Result", ink);
    for (ids[0..n], 0..) |i, k| {
        const r = comparisonRow(k);
        const item = cards[i];
        if (hot(r)) box(r, hoverFill);
        const input = if (otherTargets)
            fmt("{s} / {s}", .{ core.sections[item.section], item.target })
        else if (hidden()) item.target else if (item.mods == .none) item.action.label() else fmt("{s} + {s}", .{ item.mods.label(), item.action.label() });
        label(415, r.y, 249, input, if (hidden()) muted else blue);
        label(677, r.y, 504, item.goal, ink);
    }
    line(670, 569, 670, 588 + int(n) * rowHeight, 1, slate);
    if (n == 0) label(415, 590, 700, "No other lessons use this target.", muted);
}
fn library() void {
    const x = g.left + 8;
    rows = @intCast(@divTrunc(g.bottom - 139, rowHeight));
    list = rect(x, 108, 394 - x, int(rows) * rowHeight);
    var ids: [cards.len]usize = undefined;
    const n = collect(&ids);
    first = @min(first, n -| rows);
    g.frame(rect(x, 48, 331 - x, 27), rule, paper);
    label(x + 7, 50, 319 - x, if (length == 0) "Type to filter lessons..." else filter[0..length], if (length == 0) muted else ink);
    button(clearBtn, "Clear", false);
    g.frame(rect(x, 82, 394 - x, g.bottom - 113), rule, paper);
    box(rect(x + 1, 83, 392 - x, 25), 0xf1f3f5);
    const col = @max(175, 242 + @divTrunc(g.left, 2));
    const goalX = x + 8;
    label(goalX, 84, col - goalX - 4, "Lesson", ink);
    const targetWidth = 370 - col - 10;
    label(col + 7, 84, targetWidth, "Target", ink);
    for (0..@min(rows, n - first)) |k| {
        const i = ids[first + k];
        const r = rowRect(k);
        const over = hot(r);
        if (index == i or over) box(r, if (index == i) selected else hoverFill);
        label(goalX, r.y, col - goalX - 2, cards[i].goal, ink);
        label(col + 7, r.y, targetWidth, cards[i].target, muted);
        if (history[i].attempts > 0) dot(374, r.y + 11, 4, if (due(i)) warning else success);
    }
    line(col, 83, col, g.bottom - 32, 1, slate);
    if (n > rows) {
        box(rect(382, list.y, 11, list.height), 0xf2f2f2);
        box(thumb(n), if (scrolling or (mouse.x >= 382 and list.has(mouse))) muted else 0xbcbcbc);
    }
    if (n == 0) label(goalX, 111, 350, "No matches. Press Esc to clear the filter.", warning);
    label(x, g.bottom - 25, list.width, fmt("{d}-{d} of {d} lessons     |     Scroll to browse", .{ if (n == 0) @as(usize, 0) else first + 1, @min(n, first + rows), n }), muted);
}
fn draw() void {
    pointer = false;
    phase = if (reduced) 3000 else int(@min(g.now() - started, 4100));
    const c = card();
    var count: usize = 0;
    var learned: usize = 0;
    var dueCount: usize = 0;
    for (cards, 0..) |v, i| {
        if (due(i)) dueCount += 1;
        if (v.section == c.section) {
            count += 1;
            if (history[i].streak > 0) learned += 1;
        }
    }
    box(rect(g.left, 37, 1200 - g.left, g.bottom - 65), paper);
    line(g.left, 37, 1200, 37, 1, rule);
    line(g.left, g.bottom - 28, 1200, g.bottom - 28, 1, rule);
    line(401, 38, 401, g.bottom - 28, 1, rule);
    for (core.sections, 0..) |name, i| {
        const r = tab(i);
        const over = hot(r);
        g.frame(r, rule, if (i == c.section) paper else if (over) hoverFill else 0xe7e7e7);
        if (i == c.section) {
            box(rect(r.x + 1, 37, r.width - 2, 2), paper);
            box(rect(r.x, 6, r.width, 2), blue);
        }
        text(r, 14, if (i == c.section) .bold else .normal, ink, .center, name);
    }
    label(546, 7, 240, fmt("{s}: {d} of {d} learned", .{ core.sections[c.section], learned, count }), ink);
    meter(786, 17, 124, learned, count, success);
    button(examBtn, "Exam (10)", mode == .exam);
    button(reviewBtn, fmt("Review ({d} due)", .{dueCount}), mode == .review);
    if (mode == .learn) {
        library();
        comparison();
    } else {
        const x = g.left + 18;
        text(rect(x, 48, 380 - x, 30), 18, .bold, ink, .start, if (mode == .exam) "Blind exam" else "Due today - all sections");
        label(x, 85, 380 - x, fmt("Question {d} of {d}     |     {d} clean recalls", .{ @min(pos + 1, total), total, score }), ink);
        meter(x, 115, 380 - x, pos, total, blue);
        text(rect(x, 139, 380 - x, 143), 15, .normal, muted, .wrap, "Recall the gesture from its goal. Try it in the practice area.\n\nA miss, skip or reveal keeps the lesson due. Complete the gesture, then rate your recall.");
        button(returnBtn, "Exit to library (Esc)", false);
        if (!summary and !solved) button(skipBtn, "Skip and mark missed", false);
    }
    const h = history[index];
    const overDetails = hot(rect(408, g.bottom - 28, 782, 28));
    const status: []const u8 = if (h.attempts == 0) "New lesson" else if (due(index)) "Due now" else "Scheduled";
    label(412, g.bottom - 25, 775, if (!saved) "Progress could not be saved to the Windows registry." else if (details)
        fmt("SM-2     |     Attempts: {d}     |     Streak: {d}     |     Ease: {d}%     |     Interval: {d}d     |     {s}", .{ h.attempts, h.streak, h.ease, h.interval, status })
    else
        fmt("{s}    |    {s}    |    Review details", .{ if (guided()) @as([]const u8, "Guided practice") else "Recall", status }), if (!saved) warning else if (overDetails) blue else muted);
    if (summary) {
        text(rect(408, 165, 782, 42), 23, .bold, success, .center, if (total == 0) "All caught up" else "Session complete");
        text(rect(408, 214, 782, 30), 17, .bold, ink, .center, if (total == 0) "No reviews are due right now." else fmt("{d} of {d} recalled without help", .{ score, total }));
        text(rect(408, 254, 782, 30), 15, .normal, muted, .center, fmt("{d} due now across all sections. Review to retry missed gestures.", .{dueCount}));
        button(againBtn, if (total == 0) "Explore the library" else if (mode == .exam) "Another exam" else "Check due lessons", true);
        return;
    }
    if (core.Lesson.at(index)) |lesson| {
        practice.draw(.{
            .lesson = lesson,
            .hidden = hidden(),
            .solved = solved,
            .menu = menu,
            .result = result,
            .message = message,
            .mouse = if (solved) endpoint else mouse,
            .stroke = stroke,
            .down = held,
            .keys = mods(),
            .demo = demo,
            .phase = phase,
        });
    } else {
        workshop.draw(.{
            .example = examples.get(index).?,
            .card = c,
            .hidden = hidden(),
            .solved = solved,
            .message = message,
            .mouse = if (solved) endpoint else mouse,
            .stroke = stroke,
            .down = held,
            .keys = mods(),
            .demo = demo,
            .phase = phase,
            .activated = activated,
            .auto = auto,
            .hoverTime = if (hover == 0) 0 else int(@min(1000, g.now() - hover)),
        });
    }
    if (menu) return;
    if (guided()) {
        button(recallBtn, "Try from memory", solved);
        if (solved) {
            button(demoBtn, "Practice again", false);
            const title = cards[core.suggestedAfter(index)].goal;
            const next = fmt("Try  {s}  >", .{title});
            button(discoverNext, if (g.textWidth(14, .normal, next) < discoverNext.width - 8) next else title, false);
            return;
        }
    }
    if (solved) {
        for ([_][]const u8{ "Again", "Hard", "Good", "Easy" }, 0..) |s, k| {
            var next = h;
            next.grade(if (missed or hint) @min(grades[k], 2) else grades[k], day);
            button(rateBtn(k), if (next.interval == 0) fmt("{s} (today)", .{s}) else fmt("{s} ({d}d)", .{ s, next.due -| day }), k == 2);
        }
    } else {
        const demoLabel: []const u8 = if (hidden()) "Show answer (F1)" else if (reduced)
            (if (demo) "Practice (F1)" else "Show result (F1)")
        else
            "Watch demo (F1)";
        button(demoBtn, demoLabel, true);
        if (!hidden()) button(motionBtn, if (reduced) "Motion: off" else "Motion: on", false);
        if (hint) button(againRecallBtn, "Again (today)", false);
        if (mode == .learn) {
            button(prevBtn, "< Previous", false);
            button(nextBtn, "Next >", false);
        }
    }
}
pub fn main() void {
    _ = w.SetProcessDpiAwarenessContext(@ptrFromInt(~@as(usize, 3)));
    g.load(&history);
    day = g.today();
    started = g.now();
    const instance = w.GetModuleHandleA(null);
    var cls = std.mem.zeroes(w.WNDCLASSA);
    cls.hInstance = instance;
    cls.hIcon = w.LoadIconA(instance, @ptrFromInt(1));
    cls.lpfnWndProc = proc;
    cls.lpszClassName = "MouseAtlas";
    cls.hCursor = w.LoadCursorA(null, @ptrFromInt(32512));
    if (w.RegisterClassA(&cls) == 0) return;
    const dpi = int(w.GetDpiForSystem());
    const ww = @min(w.GetSystemMetrics(0) - 40, w.MulDiv(1516, dpi, 96));
    const hh = @min(w.GetSystemMetrics(1) - 90, w.MulDiv(839, dpi, 96));
    g.window = w.CreateWindowExA(0, "MouseAtlas", "Mouse Atlas - Gesture trainer", w.WS_OVERLAPPEDWINDOW, @divTrunc(w.GetSystemMetrics(0) - ww, 2), @divTrunc(w.GetSystemMetrics(1) - hh, 2), ww, hh, null, null, instance, null);
    if (g.window == null) return;
    const square: i32 = 1; // DWMWCP_DONOTROUND
    _ = w.DwmSetWindowAttribute(g.window, 33, &square, 4);
    const title = g.rgb(0xf0f0f0);
    _ = w.DwmSetWindowAttribute(g.window, 35, &title, 4);
    const caption = g.rgb(ink);
    _ = w.DwmSetWindowAttribute(g.window, 36, &caption, 4);
    var enabled: w.BOOL = 1;
    _ = w.SystemParametersInfoA(w.SPI_GETCLIENTAREAANIMATION, 0, &enabled, 0);
    reduced = enabled == 0;
    _ = w.ShowWindow(g.window, w.SW_SHOW);
    _ = w.SetTimer(g.window, 1, 40, null);
    var msg: w.MSG = undefined;
    while (w.GetMessageA(&msg, null, 0, 0) > 0) {
        _ = w.TranslateMessage(&msg);
        _ = w.DispatchMessageA(&msg);
    }
}
