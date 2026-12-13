const std = @import("std");
const core = @import("core.zig");
const g = @import("win.zig");
const Lesson = core.Lesson;
const Drop = core.Drop;
const Block = core.Block;
const Point = core.Point;
const rect = g.rect;
const frame = g.frame;
const box = g.box;
const text = g.text;
const int = g.int;

const ink = 0x162536;
const muted = 0x4e6070;
const blue = 0x005a9e;
const pale = 0xe7f3ff;
const white = 0xffffff;
const rule = 0xb7c5d2;
const green = 0x087338;
const warning = 0xa73510;
const report = rect(425, 280, 337, 36);
const archive = rect(829, 216, 350, 234);
const sentence = [_][]const u8{ "We", "took", "the", "morning", "train", "to", "the", "coast." };
var words = [_]g.Rect{rect(0, 0, 0, 0)} ** sentence.len;

pub fn startArea(lesson: Lesson) g.Rect {
    return switch (lesson) {
        .column => Block.grid,
        .words => rect(words[0].x, words[0].y, words[7].x + words[7].width - words[0].x, words[0].height),
        else => report,
    };
}
pub fn startTip(lesson: Lesson) []const u8 {
    return switch (lesson) {
        .column => "Start at a corner of the worker names.",
        .words => "Start on a word in the first sentence.",
        else => "Start on Report.txt in Documents.",
    };
}
fn wordAt(p: Point) i32 {
    for (words, 0..) |r, i| if (p.x < r.x + r.width) return int(i);
    return int(words.len - 1);
}
pub fn checkEnd(lesson: Lesson, from: Point, to: Point) ?[]const u8 {
    switch (lesson) {
        .column => {
            if (!core.spans(Block.line(from), Block.line(to), 0, 2)) return "Include all three workers, from the first row to the last.";
            if (!Block.matches(from, to)) return "Include every letter from w to the last digit. Leave out the status and spaces.";
        },
        .words => {
            if (!startArea(lesson).has(to) or !core.spans(wordAt(from), wordAt(to), 2, 4))
                return "Select just the three words from \"the\" through \"train\". You can drag either way.";
        },
        else => if (!archive.has(to)) return "Drop Report.txt inside Archive. The file is still in Documents.",
    }
    return null;
}
pub fn menuRow(i: usize) g.Rect {
    return rect(899, 281 + int(i) * 32, 226, 32);
}
pub fn menuItem(p: Point) ?Drop {
    for (std.enums.values(Drop), 0..) |choice, i| if (menuRow(i).has(p)) return choice;
    return null;
}

pub const View = struct {
    lesson: Lesson,
    hidden: bool,
    solved: bool,
    menu: bool,
    result: ?Drop,
    message: []const u8,
    mouse: Point,
    stroke: core.Stroke,
    down: bool,
    keys: u8,
    demo: bool,
    phase: i32,

    fn outcome(v: View) []const u8 {
        return switch (v.lesson) {
            .column => "Only the worker names are selected. The status and time columns are untouched.",
            .words => if (v.mouse.x < v.stroke.start.x)
                "You selected the same three words in reverse, from \"train\" back to \"the\"."
            else
                "Three whole words selected. Try it again from right to left.",
            else => switch (v.result.?) {
                .copy => "Copied. Report.txt is in both folders. The original stayed in Documents.",
                .move => "Moved. Report.txt is now in Archive and has left Documents.",
                .shortcut => "Archive now has a shortcut. The original file stayed in Documents.",
                .cancel => "You chose Cancel. Report.txt stayed in Documents.",
            },
        };
    }
    fn cue(v: View) []const u8 {
        if (v.solved) return v.outcome();
        if (v.message.len > 0) return v.message;
        if (v.demo) return if (v.phase >= 2350) "Example result. Start your own gesture to try it yourself." else "Demonstration in progress. Start your own gesture at any time.";
        if (v.menu) return "Choose what happens to Report.txt. Cancel leaves the file in place.";
        if (v.hidden) return "Try from memory. Press F1 if you need the answer.";
        const c = core.cards[v.lesson.index()];
        if (v.down and v.stroke.button != (if (v.lesson == .choose) core.Action.right else core.Action.click))
            return if (v.lesson == .choose) "Use the right button to see the drop menu." else "Use the left mouse button.";
        if (v.keys != @intFromEnum(c.mods) and (v.down or v.keys != 0)) return switch (c.mods) {
            .ctrl => "Hold Ctrl before and through the drop to copy the file.",
            .shift => "Hold Shift before and through the drop to move the file.",
            .alt => "Hold Alt to isolate a column. An ordinary drag also selects the rest of the line.",
            else => "Release the keyboard keys for this gesture.",
        };
        if (v.down and v.stroke.mods != @intFromEnum(c.mods)) return "Release and start again with the key already held.";
        return switch (v.lesson) {
            .copy, .move, .choose => if (v.down)
                (if (archive.has(v.mouse)) "Release the mouse button here." else "Drag Report.txt into Archive.")
            else if (v.keys != 0) "Key held. Now drag Report.txt to Archive." else switch (v.lesson) {
                .copy => "Both folders are on one drive. Dragging without Ctrl would move the file.",
                .move => "These folders are on different drives. Dragging without Shift would copy the file.",
                else => "Practice with the sample file. You can choose Copy, Move, Create shortcut or Cancel.",
            },
            .words => if (v.down and v.stroke.clicks == 2)
                "Drag across the phrase. Reverse direction to adjust the selection."
            else if (v.down and v.stroke.moved)
                "One press selects characters. Double-click and hold to select whole words."
            else
                "Try starting in the middle of a word. The entire word will be selected.",
            .column => "Drag diagonally from the first w to the last digit in the third row.",
        };
    }
    fn animate(v: *View) void {
        const c = core.cards[v.lesson.index()];
        const t = v.phase;
        const start: Point = switch (v.lesson) {
            .column => .{ .x = Block.grid.x + 5, .y = Block.grid.y + 18 },
            .words => .{ .x = words[2].x + 10, .y = words[2].y + 18 },
            else => .{ .x = report.x + 95, .y = report.y + 18 },
        };
        const end: Point = switch (v.lesson) {
            .column => .{ .x = Block.grid.x + 104, .y = Block.grid.y + 90 },
            .words => .{ .x = words[4].x + 22, .y = start.y },
            else => .{ .x = archive.x + 124, .y = archive.y + 135 },
        };
        const elapsed = std.math.clamp(t - 900, 0, 1350);
        // Ease into the drag and slow down as the pointer settles on the destination.
        const fraction = @divTrunc(elapsed * 1000, 1350);
        const progress = @divTrunc(fraction * fraction * (3000 - 2 * fraction), 1000000);
        v.mouse = .{ .x = start.x + @divTrunc((end.x - start.x) * progress, 1000), .y = start.y + @divTrunc((end.y - start.y) * progress, 1000) };
        v.keys = if (t > 200 and t < 2600) @intFromEnum(c.mods) else 0;
        v.down = (t >= 650 and t < 2350) or (v.lesson == .words and t >= 390 and t < 510);
        v.stroke = .{ .button = if (v.lesson == .choose) .right else .click, .start = start, .clicks = if (t >= 650) c.action.count() else 1, .moved = progress > 0 };
        if (t >= 2350) switch (v.lesson) {
            .copy => v.result = .copy,
            .move => v.result = .move,
            .choose => v.menu = true,
            else => {},
        };
    }
};

fn guide(v: View) void {
    const title: []const u8 = switch (v.lesson) {
        .choose => "Choose what happens when you drop a file",
        .copy => "Copy Report.txt and keep the original",
        .move => "Move Report.txt out of Documents",
        .words => "Select \"the morning train\" in whole words",
        .column => "Select only the three worker names",
    };
    text(rect(410, 46, 780, 35), 23, .bold, ink, .start, title);
    text(rect(411, 82, 775, 23), 14, .normal, muted, .start, switch (v.lesson) {
        .choose, .move, .copy => "File Explorer    /    Sample files",
        .words => "Firefox    /    Page text",
        .column => "Windows Terminal    /    Rectangular selection",
    });
    frame(rect(408, 116, 782, 76), rule, 0xf3f8fd);
    if (v.hidden) {
        text(rect(426, 128, 740, 48), 17, .bold, ink, .start, "Which gesture achieves this? Try it in the example below.");
        return;
    }
    const c = core.cards[v.lesson.index()];
    const key: u8 = @intFromEnum(c.mods);
    const keyDown = key != 0 and v.keys & key != 0;
    const x: i32 = if (key != 0) 527 else 448;
    if (key != 0) {
        const y: i32 = if (keyDown) 139 else 136;
        box(rect(423, 139, 57, 34), blue);
        frame(rect(423, y, 57, 34), blue, if (keyDown) blue else white);
        text(rect(423, y, 57, 34), 16, .bold, if (keyDown) white else blue, .center, c.mods.label());
        text(rect(482, 133, 23, 42), 19, .bold, muted, .center, "+");
    }
    g.mouseShape(rect(x - 19, 125, 38, 58), 18, 0x748597);
    g.mouseShape(rect(x - 17, 127, 34, 54), 16, white);
    const right = if (v.down) v.stroke.button == .right else v.lesson == .choose;
    const pressed: u32 = if (v.down) blue else 0xaad7fe;
    g.mouseShape(rect(if (right) x + 1 else x - 16, 129, 15, 25), 7, pressed);
    box(rect(x - 17, 155, 34, 1), 0x748597);
    g.mouseShape(rect(x - 3, 133, 6, 15), 3, 0x42556b);
    text(rect(x + 39, 125, 1129 - x, 28), 17, .bold, blue, .start, switch (v.lesson) {
        .copy => "Hold Ctrl and drag Report.txt to Archive with the left button.",
        .move => "Hold Shift and drag Report.txt to Archive with the left button.",
        .choose => "Drag Report.txt to Archive with the right mouse button.",
        .words => "Double-click \"the\" and hold the second press. Drag through \"train\".",
        .column => "Hold Alt and drag diagonally across the names with the left button.",
    });
    text(rect(x + 39, 154, 1129 - x, 25), 14, .normal, muted, .start, switch (v.lesson) {
        .choose => "Release over the folder, then choose an action from the menu.",
        .copy => "Release the mouse first, then Ctrl. Look for the plus sign as you drag.",
        .move => "Release the mouse first, then Shift. Watch the file leave Documents.",
        .words => "The selection snaps to word boundaries. Try starting at either end.",
        .column => "Release the mouse first, then Alt. Leave the Status and Time columns out.",
    });
}

fn document(x: i32, y: i32, color: u32) void {
    frame(rect(x, y, 17, 22), color, white);
    box(rect(x + 11, y, 6, 6), color);
    for (0..3) |i| box(rect(x + 3, y + 8 + int(i) * 4, 10, 1), color);
}
fn fileRow(r: g.Rect, name: []const u8, detail: []const u8, color: u32, fill: u32) void {
    box(r, fill);
    document(r.x + 10, r.y + 7, color);
    text(rect(r.x + 37, r.y, 197, r.height), 15, .normal, ink, .start, name);
    text(rect(r.x + 239, r.y, 92, r.height), 14, .normal, muted, .start, detail);
}
fn folder(x: i32, name: []const u8, over: bool) void {
    frame(rect(x, 216, 350, 234), if (over) blue else rule, if (over) 0xf0f8ff else white);
    box(rect(x + 1, 217, 348, 34), if (over) 0xcde9ff else 0xeaf0f6);
    box(rect(x + 14, 225, 11, 5), 0xd99225);
    box(rect(x + 14, 228, 22, 14), 0xffc55a);
    box(rect(x + 14, 231, 22, 2), white);
    text(rect(x + 46, 217, 280, 34), 16, .bold, ink, .start, name);
    text(rect(x + 16, 252, 203, 26), 13, .normal, muted, .start, "Name");
    text(rect(x + 245, 252, 92, 26), 13, .normal, muted, .start, "Type");
    box(rect(x + 1, 278, 348, 1), 0xe1e6ec);
}
fn explorer(v: View) void {
    const dragging = v.down and v.stroke.moved;
    folder(419, "Documents  (C:)", false);
    folder(archive.x, if (v.lesson == .move) "Archive  (D:)" else "Archive  (C:)", (dragging and archive.has(v.mouse)) or v.menu);
    const moved = v.result == .move;
    if (!moved) fileRow(report, "Report.txt", "Text", blue, if (v.down or report.has(v.mouse)) 0xcde9ff else pale);
    const y: i32 = if (moved) report.y else report.y + 36;
    fileRow(rect(report.x, y, 337, 36), "Notes.txt", "Text", blue, white);
    fileRow(rect(report.x, y + 36, 337, 36), "Budget.xlsx", "Worksheet", green, white);
    if (v.result != null and v.result != .cancel) {
        const link = v.result == .shortcut;
        fileRow(rect(835, 280, 337, 36), if (link) "Report.txt - Shortcut" else "Report.txt", if (link) "Shortcut" else "Text", green, 0xdff5e7);
    } else if (!v.menu) {
        text(rect(835, 309, 337, 39), 15, .normal, muted, .center, if (dragging and archive.has(v.mouse)) "Release here" else "This folder is empty.");
    }
    if (dragging and !v.hidden and rect(408, 204, 782, 300).has(v.mouse)) {
        const x = std.math.clamp(v.mouse.x + 12, 419, 990);
        const top = std.math.clamp(v.mouse.y + 12, 214, 408);
        frame(rect(x, top, 189, 39), blue, 0xf6fbff);
        document(x + 9, top + 8, blue);
        text(rect(x + 34, top, 150, 39), 14, .bold, blue, .start, if (v.stroke.button == .right) "Choose on drop" else if (Drop.preview(v.stroke.button, v.keys, v.lesson == .move)) |op| switch (op) {
            .copy => "+ Copy Report.txt",
            .move => "Move Report.txt",
            .shortcut => "Link to Report.txt",
            .cancel => unreachable,
        } else "Report.txt");
    }
    if (v.menu) {
        box(rect(901, 283, 230, 132), 0xd8dfe6);
        frame(rect(897, 279, 230, 132), 0x798897, white);
        for ([_][]const u8{ "Copy here", "Move here", "Create shortcut here", "Cancel" }, 0..) |s, i| {
            const r = menuRow(i);
            if (r.has(v.mouse)) box(r, pale);
            if (i == 3) box(rect(r.x + 6, r.y, 214, 1), rule);
            text(rect(r.x + 13, r.y, 208, 32), 15, .normal, ink, .start, s);
        }
    }
}
fn article(v: View) void {
    frame(rect(419, 216, 760, 234), rule, white);
    box(rect(420, 217, 758, 30), 0xeaf0f6);
    text(rect(434, 217, 690, 30), 14, .normal, muted, .start, "Reading view    /    Travel notes");
    text(rect(456, 264, 673, 37), 24, .bold, ink, .start, "A day by the sea");
    var x: i32 = 456;
    const space = g.textWidth(21, .normal, " ");
    for (sentence, 0..) |word, i| {
        const width = g.textWidth(21, .normal, word);
        words[i] = rect(x, 311, width + space, 35);
        x += width + space;
    }
    const selecting = v.solved or (v.demo and v.phase >= 2350) or (v.down and v.stroke.button == .click and v.stroke.clicks == 2);
    const first = wordAt(v.stroke.start);
    const last = wordAt(v.mouse);
    const characters = v.down and v.stroke.moved and v.stroke.button == .click and v.stroke.clicks == 1;
    if (characters) {
        const left = std.math.clamp(v.mouse.x, words[0].x, x - space);
        box(rect(@min(left, v.stroke.start.x), words[0].y, @intCast(@abs(left - v.stroke.start.x)), words[0].height), 0xb8defe);
    }
    for (sentence, 0..) |word, i| {
        const r = words[i];
        const mark = selecting and int(i) >= @min(first, last) and int(i) <= @max(first, last);
        if (mark) box(rect(r.x, r.y, r.width - (if (int(i) == @max(first, last)) space else 0), r.height), if (v.solved) green else blue);
        text(r, 21, .normal, if (mark) white else ink, .start, word);
    }
    text(rect(456, 347, 700, 35), 21, .normal, ink, .start, "By noon we could see the boats from the station.");
    box(rect(456, 402, 681, 1), 0xe1e6ec);
    text(rect(456, 408, 670, 32), 14, .normal, muted, .start, if (selecting) "Whole words" else if (characters) "Individual characters" else "Practice in the first sentence");
}
fn terminal(v: View) void {
    frame(rect(419, 216, 760, 234), rule, white);
    box(rect(420, 217, 758, 33), 0xeaf0f6);
    text(rect(437, 217, 714, 33), 15, .mono, ink, .start, "> worker status");
    const rows = [_][]const u8{
        "worker-001        ready             00:12",
        "worker-002        waiting           00:08",
        "worker-003        ready             00:24",
    };
    const grid = Block.grid;
    const a = v.stroke.start;
    const b = v.mouse;
    const active = v.solved or (v.demo and v.phase >= 2350) or (v.down and v.stroke.button == .click);
    const block = v.solved or v.keys == 4 or v.demo;
    const first = Block.line(a) * 60 + Block.col(a);
    const last = Block.line(b) * 60 + Block.col(b);
    for ([_][]const u8{ "Worker", "Status", "Time" }, 0..) |s, i| {
        text(rect(grid.x + int(i) * 18 * Block.cell, 264, 160, 34), 15, .bold, muted, .start, s);
    }
    box(rect(grid.x, 301, grid.width, 1), rule);
    for (rows, 0..) |row, i| {
        const y = grid.y + int(i) * Block.row;
        const inRows = int(i) >= @min(Block.line(a), Block.line(b)) and int(i) <= @max(Block.line(a), Block.line(b));
        for (0..60) |j| {
            const number = int(i * 60 + j);
            const mark = active and if (block)
                inRows and int(j) >= @min(Block.col(a), Block.col(b)) and int(j) <= @max(Block.col(a), Block.col(b))
            else
                number >= @min(first, last) and number <= @max(first, last);
            const x = grid.x + int(j) * Block.cell;
            if (mark) box(rect(x, y, Block.cell, Block.row), if (v.solved) green else blue);
            if (j < row.len and row[j] != ' ') text(rect(x - 2, y, Block.cell + 4, Block.row), 18, .mono, if (mark) white else ink, .center, row[j..][0..1]);
        }
    }
}

pub fn draw(view: View) void {
    var v = view;
    if (v.demo) v.animate();
    guide(v);
    frame(rect(408, 204, 782, 300), rule, 0xf6f9fc);
    switch (v.lesson) {
        .words => article(v),
        .column => terminal(v),
        else => explorer(v),
    }
    const problem = v.message.len > 0;
    box(rect(409, 461, 780, 42), if (v.solved) 0xe0f3e6 else if (problem) 0xffefe6 else 0xeaf0f6);
    text(rect(421, 461, 756, 42), 15, .bold, if (v.solved) green else if (problem) warning else ink, .start, v.cue());
    if (v.demo and v.phase < 2350) {
        g.dot(v.mouse.x, v.mouse.y, if (v.down) 10 else 7, blue);
        g.dot(v.mouse.x, v.mouse.y, 4, white);
    }
}
