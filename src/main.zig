const std = @import("std");
const g = @import("win.zig");
const w = g.w;
const core = @import("core.zig");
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
const ink = 0xf1f5ff;
const muted = 0xa5b3cd;
const slate = 0x1e293d;
const panel = 0x141c2b;
const dark = 0x0c1019;
const mint = 0x68ebc5;
const coral = 0xff977e;
const accents = [_]u32{ 0x78baff, 0xc2a0ff, 0x68ebc5, 0xffab74, 0xf2d36f };
const pad = rect(376, 277, 774, 255);
const source = rect(426, 357, 272, 105);
const dest = rect(872, 390, 224, 100);
const list = rect(28, 226, 293, 495);
const rows = 9;
var tmp: [512]u8 = undefined;
fn fmt(comptime format: []const u8, args: anytype) []const u8 {
    return std.fmt.bufPrint(&tmp, format, args) catch "";
}
fn card() core.Card {
    return cards[index];
}
fn accent() u32 {
    return accents[card().section];
}
fn hidden() bool {
    return mode != .learn and !hint and !solved;
}
fn refresh() void {
    _ = w.InvalidateRect(g.window, null, 0);
}
fn release() void {
    held = false;
    if (w.GetCapture() == g.window) _ = w.ReleaseCapture();
}
fn reset(i: usize) void {
    release();
    index = i;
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
    if (!solved or summary) return;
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
    message = reason;
    missed = true;
    auto = false;
    wait = 0;
    stroke = .{};
    refresh();
}
fn pass() void {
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
    return if (hidden() or card().action.moves()) source else rect(613, 353, 300, 112);
}
fn begin(b: Action) void {
    if (held or solved or summary or !pad.has(mouse)) return;
    if (!target().has(mouse)) {
        message = "Start inside the highlighted tile.";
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
    if (stroke.mods != @intFromEnum(c.mods) or mods() != stroke.mods) return fail("Check the modifier keys. Hold them through release.");
    if (!stroke.moved and stroke.clicks < c.action.count()) {
        wait = g.now() + w.GetDoubleClickTime();
        message = "Keep the rhythm at the same spot...";
        return;
    }
    if (!stroke.matches(c.action)) return fail(if (hidden()) "Different gesture recorded. Retry or reveal the answer." else if (c.action == .shake) "Hold left and change direction three times." else if (c.action.moves()) "Check the button and hold the final press while moving." else "Check the button, click count and movement.");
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
    if (!target().has(mouse) or held or summary or solved) return;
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
            if (wait != 0 and t > wait) fail("Too few clicks. Try again at the same spot.");
            if (hover != 0 and t - hover >= 1000 and !solved and !held and mods() == 0) pass();
            if (!reduced and !summary and !solved and !hidden() and !held and t - started < 4200) refresh();
        },
        w.WM_KILLFOCUS, w.WM_CANCELMODE => {
            release();
            hover = 0;
            auto = false;
            wait = 0;
            stroke = .{};
        },
        w.WM_CAPTURECHANGED => held = false,
        w.WM_MOUSELEAVE => {
            mouse = .{ .x = -1, .y = -1 };
            hover = 0;
            refresh();
        },
        w.WM_MOUSEMOVE => {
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
            if (!held and !summary and !solved and target().has(mouse)) {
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
        w.WM_LBUTTONUP => finish(.click),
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
            _ = w.SetCursor(w.LoadCursorA(null, @ptrFromInt(if (pointer) @as(usize, 32649) else 32512)));
            return 1;
        },
        w.WM_KEYDOWN => {
            if (wp == w.VK_ESCAPE) {
                length = 0;
                first = 0;
                browse(index);
            }
            if (wp == w.VK_RIGHT and mode == .learn) step(false);
            if (wp == w.VK_LEFT and mode == .learn) step(true);
            if (wp == w.VK_RETURN and solved) grade(4);
            if (wp == w.VK_F1 and !summary and !solved) {
                hint = mode != .learn;
                started = g.now();
                refresh();
            }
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
const examBtn = rect(855, 29, 139, 45);
const reviewBtn = rect(1005, 29, 165, 45);
const prevBtn = rect(954, 707, 88, 44);
const nextBtn = rect(1052, 707, 98, 44);
const demoBtn = rect(376, 707, 148, 44);
const clearBtn = rect(276, 170, 38, 42);
const motionBtn = rect(534, 707, 174, 44);
const returnBtn = rect(53, 665, 245, 46);
const skipBtn = rect(53, 602, 245, 46);
const againBtn = rect(610, 511, 310, 53);
const tabPos = [_]i32{ 242, 379, 493, 621, 736, 842 };
fn tab(i: usize) g.Rect {
    return rect(tabPos[i], 29, tabPos[i + 1] - tabPos[i] - 7, 45);
}
fn rowRect(k: usize) g.Rect {
    return rect(list.x, list.y + int(k) * 55, 285, 52);
}
fn rateBtn(k: usize) g.Rect {
    return rect(376 + int(k) * 196, 707, 185, 44);
}
const grades = [_]u32{ 1, 3, 4, 5 };
fn controls() bool {
    if (held) return true;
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
        for (0..@min(n -| first, rows)) |k| if (rowRect(k).has(mouse)) {
            browse(ids[first + k]);
            return true;
        };
    }
    if (solved) {
        for (grades, 0..) |q, k| if (rateBtn(k).has(mouse)) {
            grade(q);
            return true;
        };
        return true;
    }
    if (demoBtn.has(mouse)) {
        if (mode != .learn) hint = true;
        started = g.now();
        message = "";
        refresh();
        return true;
    }
    if (motionBtn.has(mouse) and !hidden()) {
        reduced = !reduced;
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
fn button(r: g.Rect, s: []const u8, fill: u32) void {
    const over = hot(r);
    box(r, 11, if (over) ink else fill);
    text(r, 16, .bold, if (over or fill != slate) dark else ink, .center, s);
}
fn label(x: i32, y: i32, width: i32, s: []const u8, c: u32) void {
    text(rect(x, y, width, 25), 14, .mono, c, .start, s);
}
fn meter(x: i32, y: i32, width: i32, n: usize, all: usize, c: u32) void {
    box(rect(x, y, width, 6), 3, slate);
    if (n > 0) box(rect(x, y, @divTrunc(width * int(n), int(all)), 6), 3, c);
}
fn arrow(x: i32, y: i32, dx: i32, dy: i32, color: u32) void {
    line(x, y, x + dx, y + dy, 3, color);
    const ax = @as(i32, std.math.sign(dx)) * 8;
    const ay = @as(i32, std.math.sign(dy)) * 8;
    line(x + dx, y + dy, x + dx - ax + ay, y + dy - ay - ax, 3, color);
    line(x + dx, y + dy, x + dx - ax - ay, y + dy - ay + ax, 3, color);
}
fn mouseMap(x: i32, y: i32, a: Action, c: u32) void {
    const body = 0x34435b;
    const wheelColor: u32 = switch (a) {
        .middle, .middleDrag, .up, .down, .leftTilt, .rightTilt, .auto => c,
        else => ink,
    };
    box(rect(x - 43, y, 86, 131), 42, body);
    box(rect(x - 39, y + 4, 78, 123), 39, slate);
    const right = a == .right or a == .rightDrag or a == .twiceRight;
    const side = a == .back or a == .forward;
    if (!side and a != .hover and wheelColor != c) box(rect(if (right) x + 3 else x - 38, y + 10, 35, 57), 16, c);
    line(x, y, x, y + 67, 3, dark);
    line(x - 39, y + 69, x + 39, y + 69, 2, dark);
    box(rect(x - 10, y + 16, 20, 41), 9, dark);
    box(rect(x - 6, y + 19, 12, 35), 6, wheelColor);
    for (0..5) |i| line(x - 5, y + 25 + int(i) * 5, x + 6, y + 25 + int(i) * 5, 1, slate);
    box(rect(x - 49, y + 37, 8, 23), 4, if (a == .forward) c else body);
    box(rect(x - 49, y + 65, 8, 23), 4, if (a == .back) c else body);
    switch (a) {
        .up => arrow(x + 59, y + 66, 0, -43, c),
        .down => arrow(x + 59, y + 23, 0, 43, c),
        .leftTilt => arrow(x - 16, y + 36, -47, 0, c),
        .rightTilt => arrow(x + 16, y + 36, 47, 0, c),
        else => {},
    }
    text(rect(x - 34, y + 76, 68, 36), 18, .bold, ink, .center, fmt("x{d}", .{a.count()}));
}
fn tile(r: g.Rect, name: []const u8, tag: []const u8, color: u32) void {
    const over = r.has(mouse);
    box(r, 15, if (over) ink else color);
    box(rect(r.x + 2, r.y + 2, r.width - 4, r.height - 4), 14, if (over) 0x273954 else panel);
    text(rect(r.x + 8, r.y + 8, r.width - 16, 28), 14, .mono, color, .center, tag);
    if (!hidden() and example(r, color)) return;
    text(rect(r.x + 6, r.y + 38, r.width - 12, 44), if (name.len > 22) @as(usize, 16) else 19, .bold, ink, .center, name);
}
fn contains(s: []const u8, part: []const u8) bool {
    return std.ascii.indexOfIgnoreCase(s, part) != null;
}
fn chip(x: i32, y: i32, width: i32, s: []const u8, active: bool, c: u32) void {
    const r = rect(x, y, width, 22);
    if (active) box(r, 4, c);
    text(r, 16, .mono, if (active) dark else ink, .center, s);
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
        box(rect(cx - 19, y + 4, 19, 13), 4, 0xe6ae62);
        box(rect(cx - 19, y + 9, 41, 26), 4, 0xffd17d);
        box(rect(cx - 16, y + 14, 36, 6), 2, ink);
        box(rect(cx - 19, y + 18, 41, 18), 4, 0xf8bd61);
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
            box(cell, 3, if (marked) c else 0x394764);
        };
        return true;
    }
    if (contains(targetName, "title bar") or contains(targetName, "maximize button") or contains(targetName, "window corner")) {
        for (0..2) |i| {
            const x = mid - 88 + int(i) * 90;
            box(rect(x, y, 85, 46), 5, slate);
            box(rect(x + 4, y + 4, 77, 6), 2, if (i == 0) c else muted);
            if (i == 0 and active) box(rect(x + 4, y + 13, 77, if (contains(lesson.goal, "quarter")) 14 else 29), 3, c);
        }
        return true;
    }
    if (contains(targetName, "Browser tab") or contains(targetName, "Terminal tab") or contains(targetName, "Explorer tab")) {
        const range = contains(lesson.goal, "run of tabs");
        const close = contains(lesson.goal, "close");
        const split = contains(lesson.goal, "side by side");
        box(rect(mid - 97, y + 5, 194, 38), 7, slate);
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
    const c = if (solved) mint else accent();
    const from = target();
    const path = hidden() or (a.moves() and a != .shake);
    box(pad, 16, 0x0b1321);
    for (0..33) |i| for (0..9) |j| {
        dot(392 + int(i) * 23, 310 + int(j) * 24, 1, 0x22324a);
    };
    label(401, 291, 335, if (solved) "PRACTICE PAD   /   MATCH" else "PRACTICE PAD", c);
    label(937, 291, 205, if (held) "BUTTON DOWN" else if (auto) "MOVE WITHOUT PRESS" else "LOCAL INPUT ONLY", muted);
    if (path) {
        for (0..10) |i| dot(709 + int(i) * 16, 456 + int(i) * 2, 2, if (hidden()) slate else c);
        tile(dest, if (hidden()) "If needed" else if (a == .auto) "Move here" else "Release here", if (hidden()) "B" else if (a == .auto) "B  /  MOVE" else "B  /  DROP", if (hidden()) muted else c);
    }
    tile(from, card().target, if (path or a == .shake) "A   /   START" else "TARGET", c);
    if (!hidden()) {
        mouseMap(if (path) 783 else 507, if (path) 315 else 345, a, c);
        if (!path) {
            const n = a.count();
            for (0..n) |i| {
                const x = 979 + int(i) * 46;
                dot(x, 404, 18, if (phase > 350 + int(i) * 300) c else slate);
                text(rect(x - 19, 386, 38, 36), 16, .bold, dark, .center, fmt("{d}", .{i + 1}));
            }
            label(959, 435, 180, switch (a) {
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
        dot(x, y, 6, dark);
        dot(x, y, 3, c);
    }
}
fn draw() void {
    pointer = false;
    phase = if (reduced) 3000 else int(@min(g.now() - started, 4100));
    const c = card();
    const a = accent();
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
    box(rect(32, 31, 32, 42), 16, mint);
    line(48, 30, 48, 49, 3, dark);
    box(rect(44, 40, 8, 12), 4, dark);
    text(rect(78, 26, 164, 50), 26, .bold, ink, .start, "Mouse Atlas");
    for (core.sections, 0..) |name, i| {
        const r = tab(i);
        const over = hot(r);
        if (i == c.section or over) box(r, 12, if (over) slate else panel);
        text(r, 17, .bold, if (i == c.section) accents[i] else muted, .center, name);
        if (i == c.section) box(rect(r.x + 20, 77, r.width - 40, 3), 1, a);
    }
    button(examBtn, "Exam  /  10", if (mode == .exam) a else slate);
    button(reviewBtn, fmt("Review  /  {d}", .{dueCount}), mint);
    line(30, 99, 1170, 99, 1, slate);
    box(rect(344, 121, 838, 653), 22, panel);
    if (mode == .learn) {
        label(32, 124, 185, "GESTURE LIBRARY", muted);
        text(rect(205, 123, 109, 27), 15, .mono, a, .center, fmt("{d} / {d} learnt", .{ learned, count }));
        meter(32, 154, 278, learned, count, a);
        box(rect(28, 174, 286, 40), 10, slate);
        text(rect(42, 174, 235, 40), 16, .normal, if (length == 0) muted else ink, .start, if (length == 0) "Type to filter lessons..." else filter[0..length]);
        if (length != 0) text(clearBtn, 19, .bold, if (hot(clearBtn)) ink else muted, .center, "x");
        var ids: [cards.len]usize = undefined;
        const n = collect(&ids);
        for (0..@min(rows, n -| first)) |k| {
            const i = ids[first + k];
            const r = rowRect(k);
            const over = hot(r);
            if (index == i or over) box(r, 10, if (index == i) slate else panel);
            if (index == i) box(rect(28, r.y + 8, 4, 36), 2, a);
            const color = if (index == i) a else ink;
            text(rect(43, r.y + 3, 263, 25), 16, .bold, color, .start, cards[i].goal);
            text(rect(43, r.y + 26, 236, 22), 14, .normal, muted, .start, cards[i].target);
            if (history[i].attempts != 0) dot(293, r.y + 36, 4, if (due(i)) coral else mint);
        }
        if (n > rows) box(rect(319, 226 + int(first * 495 / n), 3, int(rows * 495 / n)), 1, slate);
        if (n == 0) label(42, 235, 265, "No match. Esc to clear.", coral);
        label(32, 737, 286, fmt("{d}-{d} of {d}   /   Scroll to browse", .{ if (n == 0) @as(usize, 0) else first + 1, @min(n, first + rows), n }), muted);
    } else {
        label(40, 142, 253, if (mode == .exam) "BLIND EXAM" else "DUE TODAY  /  ALL APPS", a);
        text(rect(40, 180, 266, 54), 40, .bold, ink, .start, fmt("{d} / {d}", .{ @min(pos + 1, total), total }));
        meter(40, 248, 255, pos, total, a);
        label(40, 276, 266, fmt("{d} clean recalls", .{score}), mint);
        text(rect(40, 349, 252, 240), 18, .normal, muted, .wrap, "Recall the gesture from the goal and context. Start on A. For a drag, finish on B.\n\nA miss or reveal keeps this lesson due. Complete the move, then rate your recall.");
        button(returnBtn, "Exit to library   /   Esc", slate);
        if (!summary and !solved) button(skipBtn, "Skip  /  mark missed", slate);
    }
    if (!saved) label(365, 774, 800, "Progress could not be saved to the Windows registry.", coral);
    if (summary) {
        text(rect(380, 250, 770, 52), 34, .bold, mint, .center, if (total == 0) "All caught up" else "Session complete");
        text(rect(380, 325, 770, 48), 25, .bold, ink, .center, if (total == 0) "No reviews are due right now." else fmt("{d} of {d} recalled without help", .{ score, total }));
        text(rect(380, 395, 770, 42), 18, .normal, muted, .center, fmt("{d} due now across all sections. Review to retry missed gestures.", .{dueCount}));
        button(againBtn, if (total == 0) "Explore the library" else if (mode == .exam) "Another exam" else "Check due lessons", mint);
        return;
    }
    label(376, 142, 550, fmt("{s}   /   {s}", .{ core.sections[c.section], c.target }), a);
    const h = history[index];
    label(946, 142, 205, if (h.attempts == 0) "SM-2   /   NEW" else fmt("SM-2   /   {d}d   x{d}", .{ h.due -| day, h.streak }), muted);
    text(rect(374, 170, 785, 51), 35, .bold, ink, .start, c.goal);
    if (hidden()) {
        text(rect(376, 223, 776, 43), 20, .normal, muted, .start, "Which gesture would you use?");
    } else {
        var x: i32 = 376;
        if (c.mods != .none) {
            const wide: i32 = if (@intFromEnum(c.mods) == 3 or c.mods == .meta) 137 else 88;
            box(rect(x, 227, wide, 36), 9, a);
            text(rect(x, 227, wide, 36), 17, .bold, dark, .center, c.mods.label());
            x += wide + 12;
        }
        text(rect(x, 221, 400, 46), 22, .bold, if (solved) mint else ink, .start, c.action.label());
        label(822, 231, 336, if (solved) "INPUT MATCHED" else if (c.action == .auto) "RELEASE, THEN MOVE TO B" else if (c.action == .shake) "REVERSE LEFT AND RIGHT" else if (c.action.moves()) "HOLD ON THE FINAL PRESS" else "TRY IT ON THE TILE BELOW", muted);
    }
    stage();
    if (solved) {
        label(376, 550, 770, if (missed or hint) "MATCHED AFTER HELP   /   DUE AGAIN TODAY" else "NICE WORK   /   HOW EASY WAS THAT?", mint);
        text(rect(376, 583, 770, 104), 18, .normal, ink, .wrap, c.tip);
        for ([_][]const u8{ "Again", "Hard", "Good", "Easy" }, 0..) |s, k| {
            var next = h;
            next.grade(if (missed or hint) 2 else grades[k], day);
            button(rateBtn(k), if (next.interval == 0) fmt("{s}  /  today", .{s}) else fmt("{s}  /  {d}d", .{ s, next.due -| day }), if (k == 2) mint else slate);
        }
    } else {
        label(376, 549, 770, if (message.len > 0) message else if (hidden()) "RECALL   /   F1 TO REVEAL" else "IN THE REAL APP", if (message.len > 0) coral else a);
        text(rect(376, 583, 770, 104), 19, .normal, ink, .wrap, if (hidden()) "Use the highlighted practice tile. Match the correct button, modifier keys and movement. The pad simulates input without controlling your other apps." else c.tip);
        button(demoBtn, if (hidden()) "Reveal   /   F1" else "Replay demo", a);
        if (!hidden()) button(motionBtn, if (reduced) "Motion: off" else "Motion: on", slate);
        if (mode == .learn) {
            button(prevBtn, "<  Prev", slate);
            button(nextBtn, "Next  >", slate);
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
    const ww = @min(w.GetSystemMetrics(0) - 40, w.MulDiv(1216, dpi, 96));
    const hh = @min(w.GetSystemMetrics(1) - 90, w.MulDiv(839, dpi, 96));
    g.window = w.CreateWindowExA(0, "MouseAtlas", "Mouse Atlas  /  Gesture trainer", w.WS_OVERLAPPEDWINDOW, @divTrunc(w.GetSystemMetrics(0) - ww, 2), @divTrunc(w.GetSystemMetrics(1) - hh, 2), ww, hh, null, null, instance, null);
    if (g.window == null) return;
    const on: i32 = 1;
    _ = w.DwmSetWindowAttribute(g.window, 20, &on, 4);
    const title = g.rgb(dark);
    _ = w.DwmSetWindowAttribute(g.window, 35, &title, 4);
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
