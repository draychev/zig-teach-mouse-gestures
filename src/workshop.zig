const std = @import("std");
const core = @import("core.zig");
const examples = @import("examples.zig");
const g = @import("win.zig");
const Id = examples.Id;
const R = core.Rect;
const Point = core.Point;
const r = core.rect;
const int = g.int;
const box = g.box;
const frame = g.frame;
const text = g.text;
const ink = 0x172939;
const muted = 0x495d70;
const blue = 0x005a9e;
const white = 0xffffff;
const rule = 0xb7c5d2;
const pale = 0xeaf0f6;
const select = 0xcfe9ff;
const green = 0x087338;
const mint = 0xdaf3e4;
const amber = 0xa73510;
const surface = r(419, 216, 760, 234);
var scratch: [512]u8 = undefined;
fn fmt(comptime pattern: []const u8, args: anytype) []const u8 {
    return std.fmt.bufPrint(&scratch, pattern, args) catch "";
}
fn label(x: i32, y: i32, width: i32, s: []const u8) void {
    text(r(x, y, width, 28), 15, .normal, ink, .start, s);
}
fn title(x: i32, y: i32, width: i32, s: []const u8) void {
    text(r(x, y, width, 30), 16, .bold, ink, .start, s);
}
fn mono(x: i32, y: i32, width: i32, s: []const u8) void {
    text(r(x, y, width, 30), 17, .mono, ink, .start, s);
}
fn chip(area: R, s: []const u8, active: bool) void {
    frame(area, if (active) blue else rule, if (active) select else white);
    text(area, 14, if (active) .bold else .normal, ink, .center, s);
}
fn bar(name: []const u8) void {
    box(r(420, 217, 758, 32), pale);
    title(435, 218, 728, name);
}
fn menu(x: i32, y: i32, items: []const u8) void {
    const h = int(std.mem.count(u8, items, "|") + 1) * 30 + 8;
    const top = @min(y, 444 - h);
    box(r(x + 4, top + 4, 245, h), rule);
    frame(r(x, top, 245, h), muted, white);
    var labels = std.mem.splitScalar(u8, items, '|');
    var yy = top + 4;
    while (labels.next()) |item| : (yy += 30) {
        if (yy == top + 4) box(r(x + 4, yy, 237, 30), pale);
        label(x + 14, yy, 220, item);
    }
}
fn window(area: R, name: []const u8, active: bool) void {
    frame(area, if (active) blue else rule, white);
    box(r(area.x + 1, area.y + 1, area.width - 2, 31), if (active) select else pale);
    box(r(area.x + 10, area.y + 9, 15, 15), if (active) blue else muted);
    title(area.x + 34, area.y + 1, area.width - 119, name);
    text(r(area.x + area.width - 85, area.y + 1, 84, 30), 14, .normal, ink, .center, "_      []      x");
    for (0..3) |k| {
        const y = 45 + int(k) * 14;
        if (y + 6 < area.height) box(r(area.x + 15, area.y + y, area.width - 55 - int(k) * 27, 5), pale);
    }
}
fn outline(area: R, color: u32) void {
    const x = area.x;
    const y = area.y;
    const right = x + area.width - 2;
    const bottom = y + area.height - 2;
    for ([_]i32{ y, bottom }) |yy| box(r(x, yy, area.width, 2), color);
    for ([_]i32{ x, right }) |xx| box(r(xx, y, 2, area.height), color);
}
fn between(value: i32, low: i32, high: i32) i32 {
    return std.math.clamp(value, low, high);
}

pub const View = struct {
    example: examples.Example,
    card: core.Card,
    hidden: bool,
    solved: bool,
    message: []const u8,
    mouse: Point,
    stroke: core.Stroke,
    down: bool,
    keys: u8,
    demo: bool,
    phase: i32,
    auto: bool,
    activated: bool,
    hoverTime: i32,

    fn done(v: View) bool {
        const release: i32 = if (v.card.action.moves() or v.card.action == .hover) 2450 else 1130;
        return v.solved or (v.demo and v.phase >= release);
    }
    fn dragging(v: View) bool {
        return (v.down and v.stroke.moved and v.card.action.moves()) or v.auto;
    }
    fn progress(v: View) i32 {
        if (v.done()) return 100;
        if (!v.dragging()) return 0;
        const from = examples.center(v.example.start);
        const end = examples.center(v.example.finish orelse return 0);
        const dx = end.x - from.x;
        const dy = end.y - from.y;
        return between(@divTrunc(((v.mouse.x - from.x) * dx + (v.mouse.y - from.y) * dy) * 100, @max(1, dx * dx + dy * dy)), 0, 100);
    }
    fn animate(v: *View) void {
        const a = v.card.action;
        const t = v.phase;
        const from = examples.center(v.example.start);
        var to = examples.center(v.example.finish orelse v.example.start);
        var amount = between(t - 1150, 0, 1150);
        if (v.example.id == .activateDrop) {
            if (t < 1950) {
                to = examples.center(appTarget);
                amount = between((t - 950) * 2, 0, 1150);
            } else {
                v.activated = true;
                amount = between((t - 1950) * 3, 0, 1150);
            }
        }
        const origin = if (v.example.id == .activateDrop and v.activated) examples.center(appTarget) else from;
        v.mouse = .{ .x = origin.x + @divTrunc((to.x - origin.x) * amount, 1150), .y = origin.y + @divTrunc((to.y - origin.y) * amount, 1150) };
        if (a == .shake and t >= 900 and t < 2450) v.mouse.x += 95 - @as(i32, @intCast(@abs(@mod(t - 900, 380) - 190)));
        v.keys = if (t >= 180 and t < 2600) @intFromEnum(v.card.mods) else 0;
        const first = 970 - (int(a.count()) - 1) * 300;
        const taps = if (t < first) 0 else between(@divTrunc(t - first, 300) + 1, 1, a.count());
        v.down = t >= first and t < 2450 and (if (t < 970) @mod(t - first, 300) < 155 else if (a.moves() and a != .auto) true else t < 1130);
        if (a == .hover) {
            v.down = false;
            v.hoverTime = between(t - 1450, 0, 1000);
        }
        v.auto = a == .auto and t >= 1130 and t < 2450;
        v.stroke = .{ .button = a.button(), .mods = v.keys, .clicks = @intCast(taps), .start = from, .moved = amount > 0, .turns = @intCast(between(@divTrunc(t - 900, 190), 0, 3)) };
    }
};

pub const appTarget = r(716, 400, 117, 43);
fn actionName(a: core.Action) []const u8 {
    return switch (a) {
        .click => "Click",
        .right => "Right-click",
        .double => "Double-click",
        .triple => "Triple-click",
        .twiceRight => "Right-click twice on",
        .middle => "Click the wheel on",
        .drag => "Left-drag",
        .words => "Hold the second click and drag",
        .lines => "Hold the third click and drag",
        .middleDrag => "Hold the wheel and drag",
        .rightDrag => "Right-drag",
        .hover => "Pause for one second on",
        .shake => "Hold and shake",
        .auto => "Click the wheel on",
        .back => "Press Back over",
        .forward => "Press Forward over",
        .up => "Roll up over",
        .down => "Roll down over",
        .leftTilt => "Tilt left over",
        .rightTilt => "Tilt right over",
    };
}
fn mouseDiagram(x: i32, v: View) void {
    const a = if (v.down) v.stroke.button else v.card.action.button();
    const color: u32 = if (v.down or (v.demo and v.phase >= 970 and v.phase < 1500)) blue else 0x7dbde9;
    g.mouseShape(r(x, 125, 40, 58), 18, muted);
    g.mouseShape(r(x + 2, 127, 36, 54), 16, white);
    const mapped = thumbAction(v.example.id) != null;
    if (!mapped and (a == .click or a == .right)) g.mouseShape(r(x + (if (a == .click) @as(i32, 3) else 21), 129, 16, 25), 7, color);
    box(r(x + 2, 155, 36, 1), muted);
    const wheel = !mapped and (a == .middle or a == .up or a == .down or a == .leftTilt or a == .rightTilt);
    g.mouseShape(r(x + 16, 131, 8, 19), 4, if (wheel) color else muted);
    if (mapped) {
        g.mouseShape(r(x - 6, 150, 15, 28), 6, color);
    } else if (a == .back or a == .forward) box(r(x - 4, if (a == .back) 155 else 138, 7, 14), color);
    if (a == .up or a == .down or a == .leftTilt or a == .rightTilt) {
        const dx: i32 = if (a == .leftTilt) -9 else if (a == .rightTilt) 9 else 0;
        const dy: i32 = if (a == .up) -8 else if (a == .down) 8 else 0;
        const cx = x + 20;
        const cy: i32 = 166;
        g.line(cx - dx, cy - dy, cx + dx, cy + dy, 2, blue);
        for ([_]i32{ -1, 1 }) |side| g.line(cx + dx, cy + dy, cx + @divTrunc(dx + side * dy, 2), cy + @divTrunc(dy - side * dx, 2), 2, blue);
    }
    if (v.card.action.count() > 1) {
        for (0..v.card.action.count()) |i| g.dot(x + 14 + int(i) * 7, 166, 3, if (i < v.stroke.clicks) blue else rule);
    }
}
fn thumbAction(id: Id) ?[]const u8 {
    return switch (id) {
        .restPress => "Press the thumb rest to send a middle click",
        .sweepLeft => "Hold the thumb rest, sweep left and release to go back",
        .sweepRight => "Hold the thumb rest, sweep right and release to go forward",
        .sweepUp => "Hold the thumb rest, sweep up and release for a middle click",
        .sweepDown => "Hold the thumb rest, sweep down and release for a right click",
        else => null,
    };
}
fn guide(v: View) void {
    const c = v.card;
    const e = v.example;
    text(r(410, 46, 779, 35), 23, .bold, ink, .start, c.goal);
    text(r(411, 82, 778, 23), 14, .normal, muted, .start, fmt("{s}    /    {s}", .{ core.sections[c.section], c.target }));
    frame(r(408, 116, 782, 76), rule, 0xf3f8fd);
    if (v.hidden) {
        const subject: []const u8 = switch (e.id) {
            .copyPaste => "the highlighted name",
            .autoscroll => "the blank upper margin",
            else => e.subject,
        };
        text(r(426, 124, 747, 28), 16, .bold, ink, .start, fmt("Target    /    {s}", .{subject}));
        label(426, 153, 730, "Which gesture achieves the goal?");
        return;
    }
    var x: i32 = 424;
    for ([_]core.Mods{ .ctrl, .shift, .alt }) |key| {
        const flag = @intFromEnum(key);
        if (@intFromEnum(c.mods) & flag == 0) continue;
        const pressed = v.keys & flag != 0;
        const cap = r(x, if (pressed) 140 else 137, 49, 32);
        box(r(x, 140, 49, 32), blue);
        frame(cap, blue, if (pressed) blue else white);
        text(cap, 15, .bold, if (pressed) white else blue, .center, key.label());
        text(r(x + 49, 137, 21, 32), 17, .bold, muted, .center, "+");
        x += 70;
    }
    mouseDiagram(x + 3, v);
    x += 59;
    const instruction = thumbAction(e.id) orelse if (c.mods == .none) fmt("{s} {s}", .{ actionName(c.action), e.subject }) else fmt("Hold {s}  +  {s} {s}", .{ c.mods.label(), actionName(c.action), e.subject });
    text(r(x, 119, 1180 - x, 27), 16, .bold, blue, .start, instruction);
    text(r(x, 148, 1180 - x, 42), 14, .normal, muted, .wrap, c.tip);
}
fn feedback(v: View) []const u8 {
    const e = v.example;
    const c = v.card;
    if (v.solved) return e.outcome;
    if (v.message.len > 0) return v.message;
    if (v.demo) return if (v.done()) e.outcome else "Demonstration in progress. Start your own gesture at any time.";
    if (v.hidden) return "Try the gesture in the example. Press F1 to reveal the answer.";
    if (v.auto) return "Move below the anchor without holding a button.";
    if (v.down and v.stroke.button != c.action.button()) return fmt("Use {s} on the highlighted target.", .{c.action.label()});
    if (v.keys != @intFromEnum(c.mods) and (v.keys != 0 or v.down)) return if (c.mods == .none) "Release the keyboard keys for this gesture." else fmt("Hold {s} from the start through release.", .{c.mods.label()});
    if (v.down and v.stroke.mods != v.keys) return "Release and start again with the keys already held.";
    if (v.down and c.action == .shake) return fmt("Keep holding. Sideways reversals: {d} of 3", .{@min(v.stroke.turns, 3)});
    if (v.down and e.id == .activateDrop and !v.activated) return "Pause on the Notes taskbar button to bring its window forward.";
    if (v.down and v.stroke.clicks == c.action.count() and e.finish != null)
        return if (e.accepts(v.mouse)) "Release here." else "Keep holding and move into the outlined destination.";
    if (v.stroke.clicks > 0 and c.action.count() > 1 and v.stroke.clicks < c.action.count())
        return fmt("Press again at the same spot.  {d} of {d}", .{ v.stroke.clicks, c.action.count() });
    if (c.action == .hover) return "Keep the pointer still inside the outlined control for one second.";
    if (e.id == .activateDrop) return "Pause over Notes until the window opens, then drop the report inside.";
    if (e.surface == .device and e.finish == null) return "Point inside the test area. Only the Windows event is checked.";
    if (e.finish != null) return "Start inside the blue outline and finish inside the green outline.";
    return if (c.mods == .none) "Try the gesture inside the blue outline." else if (v.keys == @intFromEnum(c.mods))
        "Keep holding. Now use the mouse inside the blue outline."
    else
        fmt("Hold {s} first. Watch the key highlights above.", .{c.mods.label()});
}
pub fn draw(view: View) void {
    var v = view;
    if (v.demo) v.animate();
    guide(v);
    frame(r(408, 204, 782, 300), rule, 0xf6f9fc);
    frame(surface, rule, white);
    const e = v.example;
    switch (e.surface) {
        .files => files(v),
        .shell => shell(v),
        .windows => windows(v),
        .text => buffer(v),
        .scroll => scroll(v),
        .panes => panes(v),
        .tabs => tabs(v),
        .cells => cells(v),
        .device => device(v),
    }
    if (!v.done() and !v.hidden) {
        if (!v.dragging() and !v.activated) outline(e.start, blue);
        if (e.id == .activateDrop and !v.activated) {
            outline(appTarget, green);
        } else if (e.finish) |area| outline(area, green);
        if (v.hoverTime > 0) box(r(e.start.x, e.start.y + e.start.height - 4, @divTrunc(e.start.width * v.hoverTime, 1000), 4), green);
    }
    dragLabel(v);
    if (v.demo and !v.done()) {
        g.dot(v.mouse.x, v.mouse.y, if (v.down) 10 else 7, blue);
        g.dot(v.mouse.x, v.mouse.y, 4, white);
    }
    const problem = v.message.len > 0;
    box(r(409, 461, 780, 42), if (v.solved) 0xe0f3e6 else if (problem) 0xffefe6 else pale);
    text(r(421, 461, 756, 42), 15, .bold, if (v.solved) green else if (problem) amber else ink, .start, feedback(v));
}

fn file(x: i32, y: i32, name: []const u8, color: u32) void {
    frame(r(x, y + 3, 17, 22), color, white);
    box(r(x + 10, y + 3, 7, 6), color);
    for (0..3) |i| box(r(x + 3, y + 12 + int(i) * 3, 11, 1), color);
    label(x + 26, y, 210, name);
}
// Keep the dragged item above the target outline, clear of the pointer.
fn dragLabel(v: View) void {
    if (!v.dragging() or !surface.has(v.mouse)) return;
    const drop = core.Drop.preview(v.stroke.button, v.keys, v.example.id == .remoteCopy);
    const name: []const u8 = switch (v.example.id) {
        .desktopLink, .folderLink, .remoteCopy, .localMove => if (drop) |op| switch (op) {
            .copy => "+ Copy Report.txt",
            .shortcut => "Link to Report.txt",
            else => "Move Report.txt",
        } else "Report.txt",
        .recycle => "Recycle Report.txt",
        .activateDrop, .insertPath => "Report.txt",
        .pinFolder => "Pin Projects",
        .shiftColumn => "Size",
        .sortDesktops => "Desktop 1",
        .startFolder, .sendDesktop => "Notes",
        .trayPin => "Sync",
        .reorderPins => "Files",
        .moveText, .copyText => if (v.keys == 1) "+ morning train" else "morning train",
        .download, .bookmarkLink => "Station timetable",
        .searchText => "morning train",
        .sortBookmark => "Hotels",
        .copyWeb => "+ Map",
        .homePage, .detach, .sortWeb => "Map",
        .sortSession => "Build",
        .reorderFolder => "Archive",
        else => return,
    };
    const x = if (v.mouse.x > 970) v.mouse.x - 202 else v.mouse.x + 12;
    const y = if (v.mouse.y > 400) v.mouse.y - 45 else v.mouse.y + 12;
    chip(r(x, y, 190, 33), name, true);
    if (drop == .shortcut and v.example.surface == .files) {
        frame(r(x + 6, y + 8, 17, 17), blue, white);
        g.line(x + 10, y + 21, x + 19, y + 12, 2, blue);
        g.line(x + 12, y + 12, x + 19, y + 12, 2, blue);
        g.line(x + 19, y + 12, x + 19, y + 19, 2, blue);
    }
}
fn files(v: View) void {
    const e = v.example;
    const done = v.done();
    bar("File Explorer    /    Documents");
    switch (e.id) {
        .desktopLink, .folderLink, .localMove, .remoteCopy, .recycle, .emptyMenu => {
            frame(r(431, 256, 317, 179), rule, white);
            title(444, 256, 285, "Documents  (C:)");
            const removed = done and (e.id == .localMove or e.id == .recycle);
            if (!removed and e.id != .emptyMenu) file(450, 289, "Report.txt", blue);
            file(450, 330, "Notes.txt", blue);
            file(450, 369, "Budget.xlsx", green);
            const bin = e.id == .recycle or e.id == .emptyMenu;
            const dest = if (bin) r(904, 281, 192, 105) else e.finish.?;
            frame(dest, rule, if (v.dragging() and dest.has(v.mouse)) select else pale);
            title(dest.x + 12, dest.y + 6, dest.width - 20, switch (e.id) {
                .desktopLink => "Desktop",
                .remoteCopy => "Archive  (D:)",
                .recycle, .emptyMenu => "Recycle Bin",
                else => "Archive  (C:)",
            });
            if (done and e.id != .emptyMenu) {
                file(dest.x + 15, dest.y + 48, if (e.id == .desktopLink or e.id == .folderLink) "Report.txt - Shortcut" else "Report.txt", green);
            } else label(dest.x + 15, dest.y + 48, 150, if (e.id == .emptyMenu) "2 items" else "Empty");
            if (done and e.id == .emptyMenu) menu(670, 280, "Empty Recycle Bin|Open|Properties");
        },
        .marquee, .invertBox => {
            const p = if (done) examples.center(e.finish.?) else v.mouse;
            const from = if (done) examples.center(e.start) else v.stroke.start;
            if (v.dragging()) {
                const right = between(p.x, from.x + 1, 1174);
                const bottom = between(p.y, from.y + 1, 444);
                frame(r(from.x, from.y, right - from.x, bottom - from.y), blue, 0xf0f8ff);
            }
            for ([_][]const u8{ "Report.txt", "Notes.txt", "Map.png" }, 0..) |name, i| {
                const x = 547 + int(i) * 133;
                const inside = done or (v.dragging() and p.x > x and p.y > 309);
                const marked = inside != (e.id == .invertBox and i == 1);
                if (marked) box(r(x, 307, 127, 65), select);
                file(x + 6, 323, name, blue);
            }
        },
        .folderBack, .folderForward, .ancestor, .pathEdit, .history => {
            const inArchive = if (e.id == .folderBack) !done else if (e.id == .folderForward) done else false;
            chip(r(438, 254, 45, 34), "<", false);
            chip(r(485, 254, 45, 34), ">", false);
            frame(r(534, 254, 612, 34), rule, if (done and e.id == .pathEdit) select else white);
            const deep = e.id == .pathEdit or e.id == .history or (e.id == .ancestor and !done);
            label(546, 257, 588, if (done and e.id == .pathEdit) "Documents\\Projects\\Drafts" else if (deep) "Documents       >    Projects    >    Drafts" else if (inArchive) "Documents       >    Archive" else "Documents");
            file(457, 312, if (deep) "Outline.txt" else if (inArchive) "Minutes.txt" else "Projects", blue);
            file(457, 353, if (deep) "Draft.txt" else if (inArchive) "Record.txt" else "Archive", green);
            if (done and e.id == .history) menu(440, 288, "Drafts|Projects|Documents|Home");
        },
        .largerThumb, .smallerThumb, .largerDesktop, .smallerDesktop => {
            const desktop = e.id == .largerDesktop or e.id == .smallerDesktop;
            if (desktop) {
                bar("Desktop");
                box(r(420, 249, 758, 200), 0xe7f4fd);
            }
            const large = e.id == .largerThumb or e.id == .largerDesktop;
            const size: i32 = if (!done) 87 else if (large) 130 else 54;
            var x: i32 = 458;
            var n: usize = 1;
            while (x + size < 1162) : (x += size + 27) {
                frame(r(x, 281, size, size - 17), blue, 0xcfe8fc);
                g.dot(x + @divTrunc(size * 2, 3), 296, @divTrunc(size, 11), 0xe5a527);
                box(r(x + 1, 281 + @divTrunc(size - 17, 2), size - 2, @divTrunc(size - 17, 2)), 0x74b3a3);
                text(r(x, 266 + size, size, 25), 13, .normal, ink, .center, fmt("Lake {d}", .{n}));
                n += 1;
            }
        },
        .reverseSort, .fitColumn, .resizeColumn, .shiftColumn, .fieldsMenu, .secondarySort => {
            const resized = e.id == .fitColumn or e.id == .resizeColumn;
            const divider: i32 = if (resized and done) (if (e.id == .fitColumn) @as(i32, 808) else between(v.mouse.x, 791, 905)) else if (v.dragging() and e.id == .resizeColumn) between(v.mouse.x, 630, 910) else 695;
            const swap = e.id == .shiftColumn and (done or v.progress() > 65);
            const descending = e.id == .reverseSort and done;
            const byType = e.id == .secondarySort;
            chip(r(444, 264, divider - 444, 35), if (byType) "Name" else if (descending) "Name   v" else "Name   ^", false);
            chip(r(divider, 264, 178, 35), if (swap) "Type" else if (byType and done) "Size   ^  2" else "Size", false);
            chip(r(divider + 178, 264, 972 - divider, 35), if (swap) "Size" else if (byType) "Type   ^  1" else "Type", false);
            for (0..3) |i| {
                const j = if (descending) 2 - i else if (byType and done and i < 2) 1 - i else i;
                const y = 305 + int(i) * 39;
                const names = [_][]const u8{ "Agenda for the spring planning meeting.txt", "Notes.txt", "Report.xlsx" };
                const sizes = [_][]const u8{ "28 KB", "12 KB", "72 KB" };
                label(451, y, divider - 461, if (j == 0 and !resized) "Agenda.txt" else names[j]);
                label(divider + 10 + (if (swap) @as(i32, 178) else 0), y, 110, sizes[j]);
                label(divider + 10 + (if (!swap) @as(i32, 178) else 0), y, 110, if (j == 2) "Sheet" else "Text");
            }
            if (done and e.id == .fieldsMenu) menu(488, 298, "[x] Name|[x] Size|[x] Type|[ ] Date created|[ ] Dimensions");
        },
        .pinFolder => {
            box(r(430, 256, 250, 183), pale);
            title(449, 278, 210, "Quick access");
            label(463, 324, 182, "Documents");
            if (done) label(463, 358, 182, "Projects");
            chip(r(739, 302, 259, 42), "Projects", false);
        },
        else => {
            title(452, 253, 320, "Name");
            title(911, 253, 160, "Type");
            for ([_][]const u8{ "Report.txt", "Notes.txt", "Budget.xlsx", "Map.png" }, 0..) |name, i| {
                const y = 289 + 35 * int(i);
                const selected = switch (e.id) {
                    .toggleFile => i == 0 or (done and i == 2),
                    .fileRange => i == 0 or done,
                    .extendFiles => i < 2 or done,
                    .renameFile => !done and i == 0,
                    else => i == 0,
                };
                if (selected) box(r(441, y, 686, 33), select);
                if (e.id == .renameFile and done and i == 0) {
                    frame(r(473, y, 188, 33), blue, white);
                    box(r(479, y + 3, 51, 26), select);
                }
                file(452, y + 2, name, blue);
                label(911, y + 2, 185, if (i == 3) "Image" else if (i == 2) "Worksheet" else "Text document");
            }
            if (done) switch (e.id) {
                .properties => menu(750, 255, "Report.txt properties|Text document|Size   12 KB|Location   Documents|Read-only   Off"),
                .fileTip => menu(671, 316, "Report.txt|Text document    12 KB|Modified    Monday"),
                .classicMenu => menu(668, 258, "Open|Open with|Send to|Rename|Properties"),
                .compactMenu => menu(668, 258, "Cut     Copy     Rename|Open|Share|Show more options"),
                else => {},
            };
        },
    }
}

fn windows(v: View) void {
    const id = v.example.id;
    const done = v.done();
    box(r(420, 217, 758, 232), 0xe7f1f8);
    if (id == .snapDivider) {
        const x = if (done or v.dragging()) between(v.mouse.x, 589, 1003) else 799;
        window(r(426, 224, x - 430, 218), "Notes", true);
        window(r(x + 4, 224, 1169 - x, 218), "Files", false);
        box(r(x - 3, 293, 6, 67), blue);
        return;
    }
    if (!(id == .shakeOthers and done)) {
        window(r(448, 241, 310, 112), "Files", false);
        window(r(853, 248, 291, 129), "Calendar", false);
    }
    if (id == .iconClose and done) return;
    var area = r(594, 298, 387, 123);
    const moving = v.dragging();
    const p = v.mouse;
    if (done or moving) switch (id) {
        .resizeWindow => area = r(594, 298, between(p.x - 586, 205, 580), between(p.y - 290, 75, 158)),
        .shakeOthers => if (!done) {
            area.x = between(594 + p.x - v.stroke.start.x, 424, 790);
        },
        .stretch => area = r(594, 217, 387, 232),
        else => {
            if (done or v.example.accepts(p)) {
                area = switch (id) {
                    .snapHalf => r(if (p.x < 800) 420 else 799, 217, 379, 232),
                    .snapCorner => r(if (p.x < 800) 420 else 799, if (p.y < 333) 217 else 333, 379, 116),
                    .snapZone => r(673, 217, 252, 232),
                    .maximize, .snapTop => r(420, 217, 758, 232),
                    else => area,
                };
            } else if (moving) {
                area.x = between(594 + p.x - v.stroke.start.x, 420, 791);
                area.y = between(298 + p.y - v.stroke.start.y, 217, 326);
            }
        },
    };
    window(area, "Notes", true);
    if (id == .snapPreview and done) {
        frame(r(757, 330, 384, 109), rule, white);
        for ([_]i32{ 2, 3, 4 }, 0..) |count, k| {
            const x = 769 + int(k) * 124;
            const columns = if (count == 4) 2 else count;
            const width = @divTrunc(108, columns);
            const height: i32 = if (count == 4) 31 else 62;
            for (0..@intCast(count)) |j| {
                const cell = r(x + @mod(int(j), columns) * width, 340 + @divTrunc(int(j), columns) * height, width - 2, height - 2);
                frame(cell, blue, if (j == 0) select else pale);
            }
            text(r(x, 403, 108, 29), 14, .normal, ink, .center, ([_][]const u8{ "Halves", "Thirds", "Quarters" })[k]);
        }
    } else if (id == .snapZone and !done) {
        for (0..3) |i| chip(r(605 + int(i) * 129, 222, 125, 42), ([_][]const u8{ "Left", "Center", "Right" })[i], i == 1);
    }
    if (done and (id == .captionMenu or id == .iconMenu)) menu(612, 293, "Restore|Move|Size|Minimize|Maximize|Close");
    if (id == .resizeWindow) box(r(area.x + area.width - 11, area.y + area.height - 11, 11, 11), blue);
}

fn shell(v: View) void {
    const e = v.example;
    const id = e.id;
    const done = v.done();
    box(r(420, 217, 758, 232), 0xe1f1fb);
    box(r(420, 397, 758, 52), pale);
    chip(r(430, 403, 79, 39), "Start", false);
    chip(r(513, 403, 84, 39), "Task View", false);
    const reordered = id == .reorderPins and (done or v.progress() > 55);
    const apps = if (reordered) [_][]const u8{ "Notes", "Mail", "Files" } else [_][]const u8{ if (id == .adminRequest) "Terminal" else if (id == .groupMenu or id == .cycleWindows or id == .peek) "Files (2)" else "Files", "Notes", "Mail" };
    for (apps, 0..) |app, i| chip(r(600 + int(i) * 118, 403, 113, 39), app, i == 0 and id != .showDesktop);
    chip(r(950, 403, 42, 39), if (done and id == .trayPin) "Sync" else "^", false);
    chip(r(996, 403, 57, 39), "Vol", false);
    chip(r(1055, 403, 89, 39), "10:30", false);
    box(r(1152, 400, 2, 44), rule);
    switch (id) {
        .taskView, .sendDesktop, .sortDesktops => {
            if (id == .taskView and !done) {
                window(r(505, 246, 400, 128), "Notes", true);
                return;
            }
            const moved = done and id == .sendDesktop;
            const sorted = (done or v.progress() > 55) and id == .sortDesktops;
            window(r(if (moved or sorted) 845 else 480, 248, 220, 82), "Notes", true);
            window(r(if (moved or sorted) 490 else 728, 248, 202, 82), "Files", false);
            chip(r(470, 343, 288, 50), if (sorted) "Desktop 2" else if (moved) "Desktop 1    /    Files" else "Desktop 1    /    Notes, Files", true);
            chip(r(821, 343, 289, 50), if (sorted) "Desktop 1    /    Notes, Files" else if (moved) "Desktop 2    /    Notes" else "Desktop 2", false);
        },
        .startFolder, .unpinMenu => {
            frame(r(462, 232, 535, 162), rule, white);
            title(488, 241, 275, "Pinned");
            if (!done or id != .startFolder) chip(r(508, 287, 139, 69), "Notes", false);
            chip(r(686, 287, 139, 69), if (done and id == .startFolder) "Notes + Mail" else "Mail", done and id == .startFolder);
            chip(r(850, 287, 118, 69), "Photos", false);
            if (id == .unpinMenu and done) menu(649, 275, "Unpin from Start|Move to front|Uninstall");
        },
        .trayList, .trayPin => {
            if (!done or id == .trayList) {
                if (id == .trayList and !done) return;
                frame(r(750, 274, 408, 116), rule, white);
                chip(r(778, 314, 107, 50), "Audio", false);
                chip(r(905, 314, 109, 50), "Sync", false);
                chip(r(1031, 314, 105, 50), "Network", false);
            }
        },
        .activateDrop => {
            file(468, 264, "Report.txt", blue);
            if (v.activated or done) window(r(792, 228, 361, 155), if (done) "Report.txt - Notes" else "Notes", true);
        },
        .desktopMenu => if (done) menu(751, 243, "View    >|Sort by|Refresh|Display settings|Personalize"),
        .quieter, .louder => {
            const volume: i32 = if (!done) 50 else if (id == .quieter) 48 else 52;
            frame(r(690, 285, 441, 88), rule, white);
            title(709, 296, 385, fmt("Speakers     {d}%", .{volume}));
            box(r(708, 342, 398, 6), pale);
            box(r(708, 342, volume * 4, 6), blue);
            g.dot(708 + volume * 4, 345, 8, blue);
        },
        .peek, .closePreview => {
            if (id == .closePreview or done) {
                window(r(476, 291, 209, 92), "Documents", true);
                if (id != .closePreview or !done) window(r(706, 291, 201, 92), "Archive", false);
            } else window(r(572, 252, 320, 117), "Documents", true);
        },
        .cycleWindows => {
            window(r(457, 241, 367, 124), if (done) "Documents" else "Archive", false);
            window(r(696, 273, 389, 119), if (done) "Archive" else "Documents", true);
        },
        else => {
            if (!(id == .showDesktop and done)) window(r(500, 245, 360, 131), if (id == .adminRequest) "Terminal" else "Documents", true);
            if (done) switch (id) {
                .newInstance, .middleInstance => window(r(706, 273, 356, 118), "Files - Home", true),
                .adminRequest => menu(695, 259, "Allow Terminal to run?|Administrator permission|Cancel    /    Simulation"),
                .windowMenu => menu(603, 245, "Restore|Move|Size|Minimize|Close"),
                .jumpList => menu(609, 265, "Pinned    Documents|Recent    Archive|Open new window|Unpin from taskbar"),
                .powerMenu => menu(430, 241, "System|Device Manager|Terminal|Settings|Run"),
                .groupMenu => menu(604, 273, "Cascade windows|Show side by side|Minimize all|Close all windows"),
                .calendar => menu(895, 248, "Notifications|No new alerts|Monday    10:30|M    T    W    T    F    S    S|1     2     3     4    5    6    7"),
                else => {},
            };
        },
    }
}

fn panes(v: View) void {
    const id = v.example.id;
    const done = v.done();
    const terminal = id == .terminalDivider or id == .insertPath;
    bar(if (terminal) "Windows Terminal" else "Emacs    /    Workspace");
    if (id == .insertPath) {
        title(458, 256, 250, "Documents");
        file(467, 300, "Report.txt", blue);
        frame(r(789, 263, 370, 166), rule, pale);
        mono(811, 307, 337, if (done) "> \".\\Sample files\\Report.txt\"" else "> _");
        return;
    }
    if (id == .helpLink or id == .dired) {
        title(468, 254, 309, if (id == .dired) "Dired    /    Documents" else "Help    /    Text editing");
        text(r(469, 288, 238, 36), 17, .mono, blue, .start, if (id == .dired) "notes.txt" else "mouse-set-point");
        box(r(469, 318, if (id == .dired) 88 else 152, 1), blue);
        if (done) {
            frame(r(760, 267, 397, 161), rule, pale);
            title(780, 285, 357, if (id == .dired) "notes.txt" else "mouse-set-point");
            label(780, 333, 360, if (id == .dired) "Check the timetable before departure." else "Move point to the position of the click.");
        }
        return;
    }
    const split = id == .terminalDivider or id == .verticalDivider or (id == .splitFrame and done);
    if (split) {
        const divider = if (id == .splitFrame and done) between(v.mouse.x, 680, 942) else if (done or v.dragging()) between(v.mouse.x, 610, 1010) else 799;
        box(r(divider - 3, 249, 6, 199), muted);
        mono(443, 278, divider - 454, if (terminal) "> worker status" else "(defun square (x)");
        mono(443, 315, divider - 454, if (terminal) "worker-001    ready" else "  (* x x))");
        mono(divider + 17, 278, 1156 - divider, if (terminal) "> logs" else if (id == .splitFrame) "(defun square (x)" else "Travel notes");
        mono(divider + 17, 315, 1156 - divider, if (terminal) "Build OK" else if (id == .splitFrame) "  (* x x))" else "Morning train");
        chip(r(424, 412, divider - 428, 27), if (terminal) "Shell" else "square.el", true);
        chip(r(divider + 5, 412, 1169 - divider, 27), if (terminal) "Logs" else if (id == .splitFrame) "square.el" else "notes.txt", false);
    } else {
        const single = id == .splitFrame or (done and (id == .fillFrame or id == .deleteSplit));
        const y = if (single) 412 else if (id == .height and (done or v.dragging())) between(v.mouse.y, 288, 355) else @as(i32, 306);
        const deleted = id == .deleteSplit and done;
        mono(450, 264, 680, if (deleted) "Travel notes    /    Morning train" else "(defun square (x) (* x x))");
        const active = single or (id == .activeWindow and done);
        box(r(427, y, 742, 26), if (active) select else pale);
        mono(449, y - 2, 303, if (deleted) "notes.txt    Text" else "square.el    Lisp");
        if (!single) {
            mono(450, y + 28, 680, "Travel notes    /    Morning train");
            box(r(427, 415, 742, 26), if (active) pale else select);
            mono(449, 413, 320, "notes.txt    Text");
        }
        if (done and id == .modeHelp) menu(483, 314, "square.el|Mouse-1   Previous buffer|Mouse-3   Next buffer");
    }
}

fn buffer(v: View) void {
    const e = v.example;
    const id = e.id;
    const done = v.done();
    const drag = v.dragging();
    const console = v.card.section == 2 or id == .thirdPress or id == .rectangle;
    const lisp = id == .openParen or id == .closeParen or id == .modeMenu or id == .faces;
    bar(switch (v.card.section) {
        1 => if (lisp) "Emacs    /    square.el" else if (id == .stringQuote or id == .symbol) "Emacs    /    colors.c" else "Emacs    /    notes.txt",
        2 => if (id == .overrideMouse) "Windows Terminal    /    Mouse reporting on" else "Windows Terminal    /    Shell",
        3 => "Firefox    /    Travel notes",
        4 => "M720    /    Click timing",
        else => "Notes    /    Journey.txt",
    });
    // Fixed character cells keep syntax targets and selections aligned at any DPI.
    var lines = [_][]const u8{ "Take the morning train to the coast.", "By noon we could see the boats.", "A short walk took us home." };
    if (console) lines = .{ "worker-001      ready         00:12", "worker-002      waiting       00:08", "worker-003      ready         00:24" };
    if (lisp) lines = .{ "(defun square (x)", "        (* x x))", "(square 12)" };
    if (id == .symbol or id == .stringQuote) lines = .{ "item_count = 12;    \"blue\"", "total = item_count + 1;", "return total;" };
    if (id == .host) lines[0] = "atlas.example    ready         00:12";
    if (id == .terminalLink) lines[1] = "https://example.org/guide";
    if (id == .linkText) lines[0] = "Station timetable";
    if (id == .paragraph) lines[2] = "";
    if (id == .scrollRegion and (done or v.progress() > 80)) lines = .{ "By noon we could see the boats.", "A short walk took us home.", "The evening ferry was late." };
    const moved = id == .moveText or id == .copyText;
    if (moved) lines[2] = if (done) "morning train" else "|";
    if (moved or id == .killRegion) lines[0] = if (done and id != .copyText) "Take the route to the coast." else "Take the morning train route to the coast.";
    if (id == .yank and !done) lines[0] = "Take the |train to the coast.";
    if (id == .pasteOutput or id == .copyPaste) lines[2] = if (done) "> worker-001" else "> _";
    const copying = id == .copyOutput or id == .copyPaste;
    const copied = copying and (done or (id == .copyPaste and v.stroke.clicks > 0 and !v.down));
    const note: []const u8 = switch (id) {
        .yank => "Primary selection    morning",
        .killRegion => if (done) "Kill ring    morning train" else "Kill ring    empty",
        .copyOutput, .copyPaste, .pasteOutput => if (copied or id == .pasteOutput) "Sample clipboard    worker-001" else "Sample clipboard    empty",
        .stringQuote, .symbol => "C mode",
        else => if (console) "Output" else if (lisp) "Lisp interaction" else "Travel notes",
    };
    label(453, 257, 685, note);
    var left: i32 = 0;
    var right: i32 = -1;
    const selected = done or drag;
    const col = between(@divFloor(v.mouse.x - 453, 11), 0, 58);
    const row = between(@divFloor(v.mouse.y - 295, 36), 0, 2);
    const end = row * 64 + col;
    switch (id) {
        .openParen, .closeParen => if (done) {
            left = 72;
            right = 78;
        },
        .stringQuote => if (done) {
            left = 20;
            right = 25;
        },
        .symbol => if (done) {
            right = 9;
        },
        .bufferWord, .webWord, .editorWord => if (done) {
            left = 9;
            right = 15;
        },
        .editorWords, .sweepWords, .secondPress => if (v.stroke.clicks >= 2 or done) {
            left = 5;
            right = if (done or col >= 17) 21 else if (col >= 9) 15 else 7;
        },
        .editorExtend, .webExtend, .extendOutput => if (done) {
            right = end;
        },
        .copyText, .moveText => if (!done or id == .copyText) {
            left = 9;
            right = 21;
        },
        .bufferLine, .consoleRow => if (done) {
            left = 64;
            right = 63 + int(lines[1].len);
        },
        .sweepLines, .consoleLines, .thirdPress => if (done or v.stroke.clicks == 3) {
            right = row * 64 + int(lines[@intCast(row)].len) - 1;
        },
        .region, .linkText => if (selected) {
            left = if (id == .region) 9 else 0;
            right = end;
        },
        .scrollRegion => if (selected) {
            right = end;
        },
        .adjustRegion, .shiftAdjust => {
            left = 9;
            right = if (done) 21 else 15;
        },
        .markPoint => if (done) {
            left = 9;
            right = 21;
        },
        .killRegion, .context => if (!done or id == .context) {
            left = 9;
            right = 21;
        },
        .host => if (done) {
            right = 12;
        },
        .stream, .overrideMouse => if (selected) {
            left = between(@divFloor(v.stroke.start.x - 453, 11), 0, 9);
            right = end;
        },
        .consoleWords => if (done or v.stroke.clicks == 2) {
            right = if (done or col >= 16) 20 else 9;
        },
        .clearOutput, .copyOutput, .copyPaste => if (!done and !copied) {
            right = 9;
        },
        .paragraph => if (done) {
            right = 63 + int(lines[1].len);
        },
        else => {},
    }
    for (lines, 0..) |s, i| {
        for (s, 0..) |_, j| {
            const n = int(i * 64 + j);
            const marked = if (id == .rectangle and selected) int(i) <= row and int(j) <= col else n >= left and n <= right;
            const x = 453 + int(j) * 11;
            const y = 295 + int(i) * 36;
            if (marked) box(r(x, y, 11, 34), if (done) green else blue);
            const link = (id == .linkText and i == 0) or (id == .terminalLink and i == 1);
            text(r(x - 2, y, 15, 34), 18, .mono, if (marked) white else if (link or (lisp and i == 0 and j < 6)) blue else ink, .center, s[j..][0..1]);
            if (link) box(r(x, y + 28, 11, 1), blue);
        }
    }
    if (id == .setPoint or (!done and (id == .markPoint or id == .editorExtend or id == .webExtend)))
        box(r(if (done) 453 + col * 11 else if (id == .markPoint) 552 else 453, 298, 2, 28), ink);
    if (id == .scrollRegion and !done) chip(r(450, 408, 681, 37), "Continue below the buffer", false);
    if (done) switch (id) {
        .buffers => menu(664, 283, "Buffers|notes.txt|square.el|*scratch*"),
        .faces => menu(635, 277, "Text properties|Face    function-name|Inspect properties"),
        .modeMenu => menu(627, 272, "Lisp|Evaluate last expression|Indent region|Compile"),
        .defaultFace => menu(610, 258, "Default face|Font family|Height|Weight|Foreground"),
        .context => menu(627, 277, "Cut|Copy|Paste|Select all"),
        .terminalLink => window(r(725, 251, 425, 172), "Browser    /    Example guide", true),
        else => {},
    };
}

fn scroll(v: View) void {
    const id = v.example.id;
    const done = v.done();
    const terminal = v.card.section == 2;
    const emacs = v.card.section == 1;
    const web = v.card.section == 3;
    const smaller = id == .bufferDown or id == .terminalDown or id == .webSmaller;
    const zoom = smaller or id == .bufferUp or id == .terminalUp or id == .webLarger;
    const amount: usize = if (!zoom or !done) 18 else if (smaller) 14 else 24;
    const name: []const u8 = if (terminal) "Terminal    /    Output" else if (emacs) "Emacs    /    Source" else if (web) "Firefox    /    Journey" else "Notes    /    Reading list";
    const percent: i32 = if (!done) 100 else if (smaller) 80 else 125;
    bar(if (zoom) fmt("{s}         {d}%", .{ name, percent }) else name);
    if (id == .imageZoom) {
        const w: i32 = if (done) 474 else 358;
        const h: i32 = if (done) 188 else 148;
        const x = 772 - @divTrunc(w, 2);
        const y = 346 - @divTrunc(h, 2);
        frame(r(x, y, w, h), blue, 0xcfe9ff);
        g.dot(x + @divTrunc(w * 3, 4), y + @divTrunc(h, 4), @divTrunc(h, 8), 0xf6af45);
        box(r(x + 1, y + @divTrunc(h, 2), w - 2, @divTrunc(h, 2) - 1), 0x76b7a8);
        for (0..5) |i| box(r(x + @divTrunc(w, 4) + int(i) * 8, y + @divTrunc(h, 2) + 12 * int(i), @divTrunc(w, 5), 2), white);
        return;
    }
    if (id == .moreOpaque or id == .translucent) {
        const level: i32 = if (!done) 80 else if (id == .moreOpaque) 90 else 70;
        box(r(435, 259, 727, 177), if (level == 80) 0xe4eef7 else if (level == 90) 0xf1f7fb else 0xd2e6f1);
        text(r(739, 281, 396, 118), 42, .bold, if (level == 80) 0xd1dfeb else if (level == 90) 0xeaf1f7 else 0xb2cedf, .center, "Desktop");
        mono(453, 284, 590, "> worker status");
        mono(453, 325, 590, "worker-001    ready");
        title(453, 386, 590, fmt("Pane opacity    {d}%", .{level}));
        return;
    }
    const sideways = id == .codeScroll or id == .codeTilt or id == .widePage;
    const inactive = id == .inactiveScroll;
    if (inactive) {
        window(r(431, 262, 348, 169), "Notes    /    Active", true);
        box(r(456, 364, 2, 20), ink);
    }
    const x: i32 = if (inactive) 822 else 453;
    const pos: i32 = switch (id) {
        .scrub, .autoscroll => v.progress(),
        .older => if (done) 0 else 100,
        .newer, .scrollJump => if (done) 100 else 0,
        .pageDown, .inactiveScroll => if (done) 84 else 0,
        else => 0,
    };
    const rowHeight = int(amount) + 14;
    const lines = [_][]const u8{ "The morning train", "Leave the city just after sunrise.", "The line follows the river north.", "Look for the old stone bridge.", "Change at the next station.", "The last stop is by the sea.", "Walk west along the coast.", "Follow the path to the pier.", "The ferry leaves at noon.", "Return before sunset.", "Evening departures", "The final train leaves at nine." };
    for (0..6) |i| {
        if (id == .autoscroll and i < 2) continue;
        const y = 261 + int(i) * rowHeight;
        if (y + rowHeight > 439) break;
        const n = @as(usize, @intCast(@divTrunc(pos * 6, 100))) + i + @as(usize, if (sideways and done) 4 else 0);
        const code = [_][]const u8{
            "(defun routes (stops)                       ; departure board",
            "  (mapcar (lambda (stop)                    ; format a row",
            "    (format \"%s leaves at %s\"                ; name and time",
            "            (station-name stop)              ; local station",
            "            (departure-time stop)))          ; next service",
            "    stops))                                 ; all stations",
        };
        const schedule = [_][]const u8{ "Express", "Local", "Coastal", "Valley", "Harbour", "Shuttle" };
        const s: []const u8 = if (sideways and web)
            fmt("{s}      {d}:10        {d}:25        {d}:40        {d}:55", .{ schedule[i], n + 8, n + 9, n + 10, n + 11 })
        else if (sideways)
            (if (done) code[i][20..] else code[i][0..42])
        else if (terminal)
            (if (n >= 10) "> _" else fmt("worker-{d:0>3}       ready       00:{d}", .{ n + 1, n + 10 }))
        else if (emacs)
            ([_][]const u8{ "(defun square (x)", "  (* x x))", "", "(square 12)", ";; result", "144" })[i]
        else
            lines[n];
        text(r(x, y, 1110 - x, rowHeight), amount, if (terminal or emacs or sideways) .mono else .normal, ink, .start, s);
    }
    if (sideways) {
        box(r(443, 427, 699, 12), pale);
        box(r(if (done) 854 else 443, 427, 286, 12), muted);
    } else {
        box(r(1121, 259, 36, 175), pale);
        const top = if (id == .scrollJump and done) between(v.mouse.y - 20, 263, 390) else 263 + @divTrunc(pos * 126, 100);
        box(r(1127, top, 24, 42), muted);
    }
    if (id == .autoscroll and v.auto) {
        g.dot(v.stroke.start.x, v.stroke.start.y, 12, blue);
        g.dot(v.stroke.start.x, v.stroke.start.y, 6, white);
    }
}

fn tabs(v: View) void {
    const id = v.example.id;
    const done = v.done();
    const web = v.card.section == 3;
    const terminal = v.card.section == 2;
    const folder = v.card.section == 0;
    const shift = done or v.progress() > 60;
    var names = if (web) [_][]const u8{ "Guide", "Map", "Tickets", "" } else if (terminal) [_][]const u8{ "Shell", "Build", "Logs", "" } else [_][]const u8{ "Documents", "Archive", "Pictures", "" };
    var active: usize = switch (id) {
        .closeSession, .closeFolder, .closeWeb, .sortWeb, .sortSession, .reorderFolder, .copyWeb, .detach, .homePage, .tabMenu, .sessionMenu, .sessionName, .splitMenu => 1,
        else => 0,
    };
    if (id == .folderTabs) names[2] = "";
    if (id == .folderTab) names = .{ "Documents", "", "", "" };
    if (id == .tabOverflow) names = if (done) .{ "Travel", "Food", "Hotels", "Weather" } else .{ "Guide", "Map", "Tickets", "Travel" };
    if (id == .splitMenu) names = .{ "Tickets", "Guide | Map", "", "" };
    if ((id == .sortWeb or id == .sortSession or id == .reorderFolder) and shift) {
        std.mem.swap([]const u8, &names[1], &names[2]);
        active = 2;
    }
    if (done) switch (id) {
        .closeSession, .closeFolder, .closeWeb, .detach => {
            names[1] = names[2];
            names[2] = "";
            active = 0;
        },
        .copyWeb => {
            names[3] = "Map";
            active = 3;
        },
        .folderTab => {
            names[1] = "Archive";
            active = 1;
        },
        .defaultTab => {
            names[3] = "Shell 2";
            active = 3;
        },
        .previousTab => names[3] = "Welcome",
        .forwardTab => names[3] = "Station",
        .duplicate, .duplicateBehind => {
            names[3] = "Guide";
            if (id == .duplicate) active = 3;
        },
        .background, .controlLink, .focusLink, .middleFocus => {
            names[3] = "Timetable";
            if (id == .focusLink or id == .middleFocus) active = 3;
        },
        .searchText => {
            names[3] = "Search";
            active = 3;
        },
        .webBack, .wheelBack => names[0] = "Welcome",
        .webForward, .wheelForward => names[0] = "Station",
        .folderTabs => {
            names[2] = "Hotels";
            names[3] = "Timetable";
        },
        .savedPage => names[3] = "Hotels",
        .splitWeb => {
            names = .{ "Guide | Map", "Tickets", "", "" };
            active = 0;
        },
        else => {},
    };
    box(r(420, 217, 758, 48), pale);
    for (names, 0..) |name, i| {
        if (name.len == 0) continue;
        const x = 447 + 157 * int(i);
        const selected = i == active or (done and ((id == .toggleTab and i == 2) or (id == .rangeTab and i <= 2)));
        chip(r(x, 226, 150, 34), name, selected and id != .tabOverflow);
        if (done and id == .sessionName and i == 1) {
            frame(r(x + 5, 228, 140, 30), blue, white);
            box(r(x + 10, 230, 41, 25), select);
            label(x + 12, 229, 125, "Build");
        }
    }
    chip(r(1071, 226, 44, 34), "+", false);
    if (terminal) chip(r(1118, 226, 47, 34), "v", false);
    if (folder) {
        title(457, 279, 659, names[active]);
        if (active == 0) {
            chip(r(461, 332, 222, 43), "Archive", false);
            file(712, 338, "Report.txt", blue);
        } else file(462, 338, "Minutes.txt", blue);
    } else if (terminal) {
        const split = done and (id == .defaultPane or id == .profilePane);
        mono(446, 281, 343, names[active]);
        mono(446, 322, 344, if (active == 1) "> build complete" else "> _");
        if (split) {
            box(r(795, 265, 3, 184), rule);
            mono(818, 281, 326, if (id == .profilePane) "Command Prompt" else "Shell");
            mono(818, 322, 326, "> _");
        }
        if ((id == .profilePane or id == .profileWindow) and !done) {
            frame(r(909, 264, 236, 117), rule, white);
            label(924, 270, 207, "PowerShell");
            chip(r(914, 300, 223, 35), "Command Prompt", false);
            label(924, 339, 207, "Settings");
        }
        if (done and id == .profileWindow) window(r(756, 269, 403, 163), "Command Prompt", true);
        if (done and id == .sessionMenu) menu(604, 263, "Duplicate Tab|Rename Tab|Color|Close Tab");
    } else {
        chip(r(437, 269, 53, 34), "<", false);
        chip(r(494, 269, 53, 34), ">", false);
        chip(r(551, 269, 71, 34), "Reload", false);
        chip(r(632, 269, 77, 34), "Home", false);
        frame(r(712, 269, 309, 34), rule, white);
        label(721, 272, 236, if (id == .tabOverflow) "Guide" else names[active]);
        chip(r(961, 269, 58, 34), if (done and id == .savePage) "Saved" else "*", done and id == .savePage);
        chip(r(1028, 269, 134, 34), "Downloads", false);
        chip(r(447, 305, 141, 33), if (done and id == .sortBookmark) "Trips (3)" else "Trips", false);
        if (id != .sortBookmark or !done) chip(r(596, 305, 155, 33), "Hotels", false);
        if (id == .bookmarkLink) chip(r(761, 305, 217, 33), if (done) "Timetable" else "Bookmarks", done);
        if (id == .detach and !done) box(r(420, 377, 758, 72), pale);
        const split = id == .splitMenu or (id == .splitWeb and done);
        title(465, 339, 483, if (split or id == .tabOverflow) "Guide" else names[active]);
        if (split) {
            box(r(784, 343, 2, 104), rule);
            title(815, 339, 309, "Map");
            for (0..4) |i| g.line(823 + int(i) * 82, 387, 861 + int(i) * 82, 437, 4, 0xafd0e4);
        }
        if (id != .detach or done) {
            const page = names[active];
            const s: []const u8 = switch (id) {
                .searchText => if (done) "Results for morning train" else "morning train",
                .refreshPage => if (done) "Next train     11:45    Updated" else "Next train     11:30    Cached",
                else => if (std.mem.eql(u8, page, "Timetable") or std.mem.eql(u8, page, "Station"))
                    "Northbound    10:40     Platform 2"
                else if (std.mem.eql(u8, page, "Welcome"))
                    "Plan a journey"
                else if (std.mem.eql(u8, page, "Map"))
                    "Coast line     /     Station map"
                else
                    "Station timetable",
            };
            if (id == .searchText and !done) box(r(465, 369, 240, 38), select);
            text(r(465, 369, 318, 38), 16, .normal, blue, .start, s);
            if (std.mem.eql(u8, s, "Station timetable")) box(r(465, 399, 126, 1), blue);
            if (done and (id == .toggleTab or id == .rangeTab)) label(469, 410, 496, if (id == .toggleTab) "2 tabs selected" else "3 tabs selected");
        }
        if (done) switch (id) {
            .linkWindow, .detach => window(r(750, 284, 408, 151), if (id == .detach) "Map" else "Station timetable", true),
            .download => menu(897, 306, "Downloads|Timetable.pdf|Complete"),
            .splitMenu => menu(639, 264, "Separate Split View|Close split view"),
            .tabMenu => menu(615, 265, "Pin Tab|Mute Tab|Duplicate Tab|Close Tab"),
            .webHistory => menu(441, 303, "Guide|Station|Welcome"),
            .homePage => menu(646, 312, "Set Map as home page?|Yes|Cancel"),
            .savePage => menu(890, 310, "Bookmark saved|Guide|Bookmarks toolbar"),
            else => {},
        };
    }
}
fn cells(v: View) void {
    bar("Firefox    /    Train timetable");
    const grid = [_][3][]const u8{ .{ "08:10", "08:55", "Direct" }, .{ "09:15", "10:05", "Local" }, .{ "10:30", "11:15", "Direct" } };
    for ([_][]const u8{ "Departure", "Arrival", "Service" }, 0..) |s, i| title(487 + int(i) * 200, 266, 184, s);
    for (grid, 0..) |row, i| for (row, 0..) |value, j| {
        const area = r(471 + int(j) * 200, 306 + int(i) * 39, 197, 37);
        const one = v.example.id == .oneCell;
        const mark = if (v.done()) (if (one) i == 0 and j == 0 else i < 2 and j < 2) else v.down and area.x <= v.mouse.x and area.y <= v.mouse.y;
        frame(area, rule, if (mark) (if (v.done()) mint else select) else white);
        label(area.x + 16, area.y + 4, 173, value);
    };
}
fn device(v: View) void {
    const id = v.example.id;
    const done = v.done();
    bar("M720    /    Windows input");
    const target = if (id == .pan) r(470, 266, 656, 159) else v.example.start;
    frame(target, rule, if (done) mint else 0xf6f9fc);
    switch (id) {
        .detent, .freeSpin => {
            const start: usize = if (id == .detent) (if (done) 42 else 41) else if (done) 12 else 61;
            for (0..4) |i| mono(506, 275 + int(i) * 34, 541, fmt("{d}    {s}", .{ start + i, ([_][]const u8{ "Route notes", "Transfer times", "Station map", "Platform guide" })[(start + i) % 4] }));
            box(r(1098, 273, 12, 142), pale);
            box(r(1098, 274 + int(start) * 2, 12, 20), blue);
        },
        .tiltLeft, .tiltRight => {
            const first: usize = if (!done) 1 else if (id == .tiltLeft) 0 else 2;
            for (0..3) |i| {
                const x = 488 + int(i) * 206;
                chip(r(x, 285, 196, 37), ([_][]const u8{ "Mon", "Tue", "Wed", "Thu", "Fri" })[first + i], false);
                mono(x + 38, 343, 134, fmt("{d}:30", .{first + i + 8}));
            }
        },
        .rearButton, .frontButton, .sweepLeft, .sweepRight => {
            const current: usize = if (!done) 1 else if (id == .rearButton or id == .sweepLeft) 0 else 2;
            for ([_][]const u8{ "Home", "Guide", "Map" }, 0..) |s, i| chip(r(501 + int(i) * 196, 280, 187, 35), s, i == current);
            title(506, 346, 539, ([_][]const u8{ "Welcome back", "Travel guide", "Station map" })[current]);
        },
        .pan => {
            const dx = @divTrunc(v.progress() * 265, 100);
            for (0..3) |i| g.line(503 + dx + int(i) * 115, 277, 589 + dx + int(i) * 115, 407, 5, 0xa7c6da);
            g.line(480, 388, 1111, 301, 5, 0x9ac1ad);
            g.dot(624 + dx, 364, 9, blue);
            title(640 + dx, 354, 174, "Station");
        },
        else => {
            const mapped = id == .restPress or id == .sweepUp or id == .sweepDown;
            text(r(490, 282, 610, 51), 18, .bold, ink, .center, if (v.hidden) "Input monitor" else if (mapped) "Custom thumb control" else if (id == .steady) "Double-click timing" else "Wheel button");
            if (done and id == .sweepDown) menu(699, 326, "Open|Copy|Properties") else {
                const count = if (id == .steady) @as(usize, 2) else 1;
                for (0..count) |i| g.dot(786 + int(i) * 38, 356, 12, if (done) green else if (i < v.stroke.clicks) blue else rule);
                text(r(487, 381, 618, 31), 15, .mono, ink, .center, if (done) v.card.action.label() else if (v.down) "Pressed" else "Waiting for input");
            }
        },
    }
}
