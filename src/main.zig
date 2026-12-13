const std = @import("std");
const g = @import("win.zig");
const w = g.w;
const core = @import("core.zig");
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
const pad = rect(408, 210, 782, 294);
const source = rect(426, 333, 272, 105);
const dest = rect(872, 366, 224, 100);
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
    return mode == .learn and !recall and core.Lesson.at(index) != null;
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
    hint = !guided();
    demo = core.Lesson.at(index) != null and (!reduced or !demo);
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
    demo = false;
    auto = false;
    wait = 0;
    stroke = .{};
    refresh();
}
fn pass() void {
    endpoint = mouse;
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
    return if (hidden() or card().action.moves()) source else rect(613, 329, 300, 112);
}
fn begin(b: Action) void {
    if (held or solved or summary or menu or !pad.has(mouse)) return;
    demo = false;
    message = "";
    if (!target().has(mouse)) {
        message = if (core.Lesson.at(index)) |lesson| practice.startTip(lesson) else "Start inside the highlighted tile.";
        refresh();
        return;
    }
    hover = 0;
    wait = 0;
    auto = false;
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
    if (stroke.mods != @intFromEnum(c.mods) or mods() != stroke.mods) return fail("Check the modifier keys. Hold them through release.");
    if (!stroke.moved and stroke.clicks < c.action.count()) {
        wait = g.now() + w.GetDoubleClickTime();
        message = if (hidden()) "" else "Keep the rhythm at the same spot...";
        return;
    }
    if (!stroke.matches(c.action)) return fail(if (c.action == .shake) "Hold left and change direction three times." else if (c.action.moves()) "Check the button and hold the final press while moving." else "Check the button, click count and movement.");
    if (c.action == .auto) {
        auto = true;
        message = "Now move to B without holding a button.";
    } else if (c.action.moves() and c.action != .shake and !dest.has(mouse)) return fail("Finish inside B. Keep your keys down through the drop.") else pass();
}
fn wheel(horizontal: bool, positive: bool) void {
    if (list.has(mouse) and mode == .learn) {
        var ids: [cards.len]usize = undefined;
        const n = collect(&ids);
        first = if (positive) first -| 3 else @min(first + 3, n -| rows);
        refresh();
        return;
    }
    if (!target().has(mouse) or held or summary or solved or menu) return;
    const a: Action = if (horizontal) (if (positive) .rightTilt else .leftTilt) else if (positive) .up else .down;
    if (a == card().action and mods() == @intFromEnum(card().mods)) pass() else fail("Check wheel direction and modifier keys.");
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
            if (hover != 0 and t - hover >= 1000 and !solved and !held and mods() == 0) pass();
            if (!reduced and !summary and !solved and !hidden() and !held and (demo or core.Lesson.at(index) == null) and t - started < 4200) refresh();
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
            if (auto and dest.has(mouse)) pass();
            if (!held and !summary and !solved and target().has(mouse) and card().action == .hover and mods() == 0) {
                if (hover == 0) hover = g.now();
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
            const overText = (scene == .words or scene == .column) and !summary and !solved and target().has(mouse);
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
                browse(core.Lesson.at(index).?.next().index());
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
fn arrow(x: i32, y: i32, dx: i32, dy: i32, color: u32) void {
    line(x, y, x + dx, y + dy, 3, color);
    const ax = @as(i32, std.math.sign(dx)) * 8;
    const ay = @as(i32, std.math.sign(dy)) * 8;
    line(x + dx, y + dy, x + dx - ax + ay, y + dy - ay - ax, 3, color);
    line(x + dx, y + dy, x + dx - ax - ay, y + dy - ay + ax, 3, color);
}
fn mouseMap(x: i32, y: i32, a: Action, c: u32) void {
    const body = 0x89949f;
    const wheelColor: u32 = switch (a) {
        .middle, .middleDrag, .up, .down, .leftTilt, .rightTilt, .auto => c,
        else => ink,
    };
    g.mouseShape(rect(x - 43, y, 86, 131), 42, body);
    g.mouseShape(rect(x - 39, y + 4, 78, 123), 39, slate);
    const right = a == .right or a == .rightDrag or a == .twiceRight;
    const side = a == .back or a == .forward;
    if (!side and a != .hover and wheelColor != c) g.mouseShape(rect(if (right) x + 3 else x - 38, y + 10, 35, 57), 16, c);
    line(x, y, x, y + 67, 2, body);
    line(x - 39, y + 69, x + 39, y + 69, 2, body);
    g.mouseShape(rect(x - 10, y + 16, 20, 41), 9, paper);
    g.mouseShape(rect(x - 6, y + 19, 12, 35), 6, wheelColor);
    for (0..5) |i| line(x - 5, y + 25 + int(i) * 5, x + 6, y + 25 + int(i) * 5, 1, slate);
    box(rect(x - 49, y + 37, 8, 23), if (a == .forward) c else body);
    box(rect(x - 49, y + 65, 8, 23), if (a == .back) c else body);
    switch (a) {
        .up => arrow(x + 59, y + 66, 0, -43, c),
        .down => arrow(x + 59, y + 23, 0, 43, c),
        .leftTilt => arrow(x - 16, y + 36, -47, 0, c),
        .rightTilt => arrow(x + 16, y + 36, 47, 0, c),
        else => {},
    }
    text(rect(x - 34, y + 76, 68, 36), 18, .bold, ink, .center, fmt("x{d}", .{a.count()}));
}
fn mouseChord(mouseX: i32, path: bool, modifiers: core.Mods, c: u32) void {
    const chord = modifiers.label();
    const keyCount: i32 = if (std.mem.indexOf(u8, chord, " + ") != null) 2 else 1;
    const y: i32 = if (path) 290 else 281;
    var x = mouseX + if (path) -57 - keyCount * 72 else @as(i32, 62);
    var keys = std.mem.splitSequence(u8, chord, " + ");
    if (!path) {
        text(rect(x, y, 20, 33), 18, .bold, c, .center, "+");
        x += 24;
    }
    while (keys.next()) |key| : (x += 72) {
        g.frame(rect(x, y, 52, 35), c, c);
        g.frame(rect(x + 2, y + 1, 48, 29), c, slate);
        text(rect(x + 2, y + 1, 48, 28), 15, .bold, ink, .center, key);
        if (path or keys.peek() != null)
            text(rect(x + 52, y, 20, 33), 18, .bold, c, .center, "+");
    }
}
fn tile(r: g.Rect, name: []const u8, tag: []const u8, color: u32) void {
    const over = r.has(mouse);
    g.frame(r, color, if (over) selected else paper);
    text(rect(r.x + 8, r.y + 8, r.width - 16, 28), 14, .mono, color, .center, tag);
    if (!hidden() and example(r, color)) return;
    text(rect(r.x + 6, r.y + 38, r.width - 12, 44), if (name.len > 22) @as(usize, 16) else 19, .bold, ink, .center, name);
}
fn contains(s: []const u8, part: []const u8) bool {
    return std.ascii.indexOfIgnoreCase(s, part) != null;
}
fn chip(x: i32, y: i32, width: i32, s: []const u8, active: bool, c: u32) void {
    const r = rect(x, y, width, 22);
    if (active) box(r, c);
    text(r, 16, .mono, if (active) paper else ink, .center, s);
}
// Show the effect of a gesture, rather than just its button sequence.
fn example(r: g.Rect, c: u32) bool {
    const lesson = card();
    const a = lesson.action;
    const targetName = lesson.target;
    const endTile = r.x == dest.x;
    const progress = if (solved) 100 else if (held) std.math.clamp(@divTrunc(mouse.x - stroke.start.x, 4), 0, 100) else std.math.clamp(@divTrunc(phase - 350 - (int(a.count()) - 1) * 300, 13), 0, 100);
    const active = solved or (if (a.moves()) endTile and progress >= 80 else phase >= 650 or held);
    const mid = r.x + @divTrunc(r.width, 2);
    const y = r.y + 39;
    if (contains(targetName, "Explorer file") and a.moves()) {
        const cx = mid - 64;
        box(rect(cx - 19, y + 4, 19, 13), 0xe6ae62);
        box(rect(cx - 19, y + 9, 41, 26), 0xffd17d);
        box(rect(cx - 16, y + 14, 36, 6), paper);
        box(rect(cx - 19, y + 18, 41, 18), 0xf8bd61);
        const action = if (a == .rightDrag) "Choose..." else switch (lesson.mods) {
            .ctrl => "+ Copy",
            .alt, .both => "Shortcut",
            .shift => "Move",
            else => if (contains(lesson.goal, "Copy")) "+ Copy" else "Move",
        };
        text(rect(cx + 34, y, 117, 41), 17, .bold, if (active) c else ink, .start, if (!endTile) "Report.txt" else if (active) action else "Folder");
        return true;
    }
    if (contains(targetName, "parenthesis")) {
        chip(mid - 106, y, 211, "(defun square (x)", false, c);
        chip(mid - 54, y + 24, 108, "(* x x)", active, c);
        return true;
    }
    if (contains(targetName, "Output columns") or contains(lesson.goal, "rectangular") or a == .lines or contains(targetName, "Console row") or contains(lesson.goal, "continuous stream")) {
        const block = contains(lesson.goal, "rectangular");
        for (0..2) |i| {
            const yy = y + int(i) * 24;
            const highlight = active or (!endTile and a.moves() and progress > int(i) * 45);
            chip(mid - 100, yy, 110, if (i == 0) "worker-001" else "worker-002", highlight and (i == 0 or a != .triple), c);
            chip(mid + 12, yy, 88, if (i == 0) "ready" else "waiting", highlight and !block and (i == 0 or a == .lines), c);
        }
        return true;
    }
    if (a == .words or (a == .double and (contains(targetName, "word") or contains(targetName, "text") or contains(targetName, "Hostname")))) {
        for ([_][]const u8{ "alpha", "bravo", "delta" }, 0..) |s, i| {
            chip(mid - 102 + int(i) * 69, y + 6, 66, s, if (a == .words) progress > int(i) * 32 else active and i == 1, c);
        }
        return true;
    }
    if (contains(targetName, "Table cell")) {
        for (0..2) |i| for (0..3) |j| {
            const cell = rect(mid - 92 + int(j) * 62, y + int(i) * 23, 58, 20);
            const marked = if (a.moves()) progress > int(i + j) * 25 and j < 2 else active and i == 0 and j == 0;
            box(cell, if (marked) c else slate);
        };
        return true;
    }
    if (contains(targetName, "title bar") or contains(targetName, "maximize button") or contains(targetName, "window corner")) {
        for (0..2) |i| {
            const x = mid - 88 + int(i) * 90;
            box(rect(x, y, 85, 46), slate);
            box(rect(x + 4, y + 4, 77, 6), if (i == 0) c else muted);
            if (i == 0 and active) box(rect(x + 4, y + 13, 77, if (contains(lesson.goal, "quarter")) 14 else 29), c);
        }
        return true;
    }
    if (contains(targetName, "Browser tab") or contains(targetName, "Terminal tab") or contains(targetName, "Explorer tab")) {
        const range = contains(lesson.goal, "run of tabs");
        const close = contains(lesson.goal, "close");
        const split = contains(lesson.goal, "side by side");
        box(rect(mid - 97, y + 5, 194, 38), slate);
        for (0..3) |i| {
            if (close and active and i == 2) break;
            chip(mid - 93 + int(i) * 63, y + 8, 59, if (i == 0) "A" else if (i == 1) "B" else "C", i == 0 or (active and (range or i == 2)), c);
        }
        if (split and active) line(mid, y + 30, mid, y + 44, 3, c);
        return true;
    }
    if (lesson.mods == .ctrl and (a == .up or a == .down) and !contains(targetName, "desktop") and !contains(targetName, "folder")) {
        const size: usize = if (!active) 24 else if (a == .up) 36 else 17;
        text(rect(r.x, y, r.width, 48), size, .bold, c, .center, "Aa  123");
        return true;
    }
    return false;
}
fn stage() void {
    const a = card().action;
    const c: u32 = if (solved) success else blue;
    const from = target();
    const path = hidden() or (a.moves() and a != .shake);
    g.frame(pad, rule, 0xf6f9fc);
    box(rect(409, 211, 780, 31), if (solved) 0xe0f2e6 else 0xe9eff5);
    text(rect(418, 211, 95, 31), 14, .bold, c, .start, "Practice");
    const feedback = if (solved)
        (if (missed or hint) "Matched after help. Due again today." else "Matched. Rate your recall below.")
    else if (held)
        "Button down"
    else if (message.len != 0)
        message
    else if (hidden())
        "Start on A. Finish on B if the gesture requires a drag."
    else
        "Try it here without affecting other applications.";
    label(513, 215, 661, feedback, if (solved) success else if (message.len != 0 and !held and !auto) warning else muted);
    if (path) {
        for (0..10) |i| dot(709 + int(i) * 16, source.y + 99 + int(i) * 2, 2, if (hidden()) slate else c);
        tile(dest, if (hidden()) "If needed" else if (a == .auto) "Move here" else "Release here", if (hidden()) "B" else if (a == .auto) "B  /  MOVE" else "B  /  DROP", if (hidden()) muted else c);
    }
    tile(from, card().target, if (path or a == .shake) "A   /   START" else "TARGET", c);
    if (!hidden()) {
        const mouseX: i32 = if (path) 783 else 507;
        const mouseY: i32 = if (path) 291 else if (card().mods != .none) 281 else 321;
        mouseMap(mouseX, mouseY, a, c);
        if (card().mods != .none) mouseChord(mouseX, path, card().mods, c);
        if (!path) {
            const n = a.count();
            for (0..n) |i| {
                const x = 979 + int(i) * 46;
                dot(x, 380, 18, if (phase > 350 + int(i) * 300) c else slate);
                text(rect(x - 19, 362, 38, 36), 16, .bold, if (phase > 350 + int(i) * 300) paper else ink, .center, fmt("{d}", .{i + 1}));
            }
            label(959, 411, 180, switch (a) {
                .hover => "REST STILL",
                .shake => "SHAKE < >",
                .up, .down => "ROLL",
                .leftTilt, .rightTilt => "TILT",
                else => if (n > 1) "TAP QUICKLY" else "PRESS",
            }, muted);
        }
    }
    if (held) {
        if (pad.has(mouse)) {
            line(stroke.start.x, stroke.start.y, mouse.x, mouse.y, 3, c);
            dot(mouse.x, mouse.y, 8, c);
        }
    } else if (!hidden() and !solved and phase < 3000 and !pad.has(mouse)) {
        const hold = 350 + (int(a.count()) - 1) * 300;
        const t = std.math.clamp(phase - hold, 0, 1350);
        const shake = if (@mod(t, 400) < 200) @mod(t, 200) else 200 - @mod(t, 200);
        const x = from.x + @divTrunc(from.width, 2) + (if (path) @divTrunc(422 * t, 1350) else if (a == .shake) shake - 100 else 0);
        const y = from.y + 91 + if (path) @divTrunc(t * 24, 1350) else @as(i32, 0);
        const pressed = phase >= 350 and (if (phase < hold) @mod(phase - 350, 300) < 150 else if (a.moves() and a != .auto) t < 1350 else t < 230);
        dot(x, y, if (pressed) 14 else 10, if (pressed) c else ink);
        dot(x, y, 6, paper);
        dot(x, y, 3, c);
    }
}
fn instruction(a: Action) []const u8 {
    return switch (a) {
        .click => "Left-click the target.",
        .double => "Double-click the target.",
        .triple => "Triple-click the target.",
        .drag => "Hold the left button on A, drag to B, then release.",
        .words => "Double-click A. Hold the second press, drag to B, then release.",
        .lines => "Triple-click A. Hold the third press, drag to B, then release.",
        .right => "Right-click the target.",
        .twiceRight => "Right-click the target twice.",
        .rightDrag => "Hold the right button on A, drag to B, then release.",
        .middle => "Press and release the wheel on the target.",
        .middleDrag => "Hold the wheel down on A, drag to B, then release.",
        .back => "Press the Back thumb button over the target.",
        .forward => "Press the Forward thumb button over the target.",
        .up => "Roll the wheel up over the target.",
        .down => "Roll the wheel down over the target.",
        .leftTilt => "Tilt the wheel left over the target.",
        .rightTilt => "Tilt the wheel right over the target.",
        .hover => "Rest the pointer over the target for one second.",
        .shake => "Hold the left button on A and reverse direction sideways three times.",
        .auto => "Click and release the wheel on A, then move to B.",
    };
}
fn lessonGuide(c: core.Card) void {
    text(rect(418, 45, 760, 34), 22, .bold, ink, .start, c.goal);
    label(418, 79, 760, fmt("Target  /  {s}", .{c.target}), muted);
    g.frame(rect(408, 109, 782, 94), slate, 0xf6f9fc);
    if (hidden()) {
        text(rect(418, 115, 760, 32), 16, .bold, ink, .start, "Which keys and mouse action achieve this result?");
        label(418, 151, 760, "Try it on A, or select Show answer (F1).", muted);
        return;
    }

    label(418, 115, 82, "Keyboard", muted);
    if (c.mods == .none) {
        label(504, 115, 360, "No keys needed", ink);
    } else {
        label(504, 115, 37, "Hold", ink);
        var keys = std.mem.splitSequence(u8, c.mods.label(), " + ");
        var x: i32 = 542;
        while (keys.next()) |key| : (x += 70) {
            const keycap = rect(x, 113, 49, 26);
            g.frame(keycap, blue, paper);
            text(keycap, 14, .bold, blue, .center, key);
            if (keys.peek() != null) text(rect(x + 49, 113, 21, 26), 14, .bold, ink, .center, "+");
        }
        label(x - 10, 115, 360, "through the mouse action", ink);
    }
    label(418, 142, 82, "Mouse", muted);
    text(rect(504, 140, 674, 27), 16, .bold, blue, .start, instruction(c.action));
    text(rect(418, 168, 760, 34), 14, .normal, muted, .wrap, c.tip);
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
    text(rect(408, 548, 770, 20), 14, .bold, ink, .start, if (guided()) switch (core.Lesson.at(index).?) {
        .words => "Other ways to select text in Firefox",
        .column => "Other ways to select terminal output",
        else => "Other ways to work with this file",
    } else "Related gestures");
    g.frame(rect(408, 568, 782, 21 + int(n) * rowHeight), rule, paper);
    box(rect(409, 569, 780, 19), slate);
    label(415, 567, 251, if (hidden()) "Target" else "Gesture", ink);
    label(677, 567, 504, "Result", ink);
    for (ids[0..n], 0..) |i, k| {
        const r = comparisonRow(k);
        const item = cards[i];
        if (hot(r)) box(r, hoverFill);
        label(415, r.y, 249, if (hidden()) item.target else if (item.mods == .none) item.action.label() else fmt("{s} + {s}", .{ item.mods.label(), item.action.label() }), if (hidden()) muted else blue);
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
        if (menu) return;
        if (guided()) {
            button(recallBtn, "Try from memory", solved);
            if (solved) {
                button(demoBtn, "Practice again", false);
                button(discoverNext, switch (lesson.next()) {
                    .choose => "Try choosing on drop >",
                    .copy => "Try copying the file >",
                    .move => "Try moving the file >",
                    .words => "Try selecting whole words >",
                    .column => "Try selecting a column >",
                }, false);
                return;
            }
        }
    } else {
        lessonGuide(c);
        stage();
    }
    if (solved) {
        for ([_][]const u8{ "Again", "Hard", "Good", "Easy" }, 0..) |s, k| {
            var next = h;
            next.grade(if (missed or hint) @min(grades[k], 2) else grades[k], day);
            button(rateBtn(k), if (next.interval == 0) fmt("{s} (today)", .{s}) else fmt("{s} ({d}d)", .{ s, next.due -| day }), k == 2);
        }
    } else {
        const demoLabel: []const u8 = if (hidden()) "Show answer (F1)" else if (reduced and core.Lesson.at(index) != null)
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
