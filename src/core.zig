const std = @import("std");

pub const sections = [_][]const u8{ "Windows", "Emacs", "Terminal", "Firefox", "M720" };
pub const Action = enum {
    click,
    double,
    triple,
    drag,
    words,
    lines,
    right,
    twiceRight,
    rightDrag,
    middle,
    middleDrag,
    back,
    forward,
    up,
    down,
    leftTilt,
    rightTilt,
    hover,
    shake,
    auto,

    pub fn label(a: Action) []const u8 {
        return switch (a) {
            .click => "Left click",
            .double => "Double-click",
            .triple => "Triple-click",
            .drag => "Left drag",
            .words => "Double-click + drag",
            .lines => "Triple-click + drag",
            .right => "Right click",
            .twiceRight => "Right click twice",
            .rightDrag => "Right drag",
            .middle => "Wheel click",
            .middleDrag => "Wheel drag",
            .back => "Thumb back",
            .forward => "Thumb forward",
            .up => "Wheel up",
            .down => "Wheel down",
            .leftTilt => "Tilt left",
            .rightTilt => "Tilt right",
            .hover => "Hover for 1 second",
            .shake => "Drag + shake",
            .auto => "Wheel click + move",
        };
    }
    pub fn moves(a: Action) bool {
        return switch (a) {
            .drag, .words, .lines, .rightDrag, .middleDrag, .shake, .auto => true,
            else => false,
        };
    }
    pub fn button(a: Action) Action {
        return switch (a) {
            .rightDrag, .twiceRight => .right,
            .middleDrag, .auto => .middle,
            .words, .lines, .double, .triple, .drag, .shake => .click,
            else => a,
        };
    }
    pub fn count(a: Action) u8 {
        return switch (a) {
            .double, .words, .twiceRight => 2,
            .triple, .lines => 3,
            else => 1,
        };
    }
};
pub const Mods = enum(u8) {
    none,
    ctrl,
    shift,
    both,
    alt,
    meta,
    pub fn label(m: Mods) []const u8 {
        return switch (m) {
            .none => "",
            .ctrl => "Ctrl",
            .shift => "Shift",
            .both => "Ctrl + Shift",
            .alt => "Alt",
            .meta => "Ctrl + Alt",
        };
    }
};
pub const Card = struct {
    section: usize,
    target: []const u8,
    goal: []const u8,
    tip: []const u8,
    mods: Mods,
    action: Action,
    id: u32,
};
const data = @embedFile("lessons.txt");
pub const cards = blk: {
    @setEvalBranchQuota(2000000);
    var result: [std.mem.count(u8, data, "|") / 4]Card = undefined;
    var it = std.mem.tokenizeAny(u8, data, "\r\n");
    var i: usize = 0;
    var section: usize = 0;
    while (it.next()) |row| {
        if (row[0] == '#') {
            section = row[1] - '0';
            continue;
        }
        var f = std.mem.splitScalar(u8, row, '|');
        const target = f.next().?;
        const goal = f.next().?;
        const mods = std.meta.stringToEnum(Mods, f.next().?).?;
        const action = std.meta.stringToEnum(Action, f.next().?).?;
        const tip = f.next().?;
        var h: u32 = 2166136261;
        for (sections[section] ++ goal) |b| h = (h ^ b) *% 16777619;
        result[i] = .{ .section = section, .target = target, .goal = goal, .mods = mods, .action = action, .tip = tip, .id = h };
        i += 1;
    }
    break :blk result;
};

// SM-2, ease in hundredths. Keep failed recalls in today's queue.
pub const Review = extern struct {
    id: u32 = 0,
    due: u32 = 0,
    interval: u32 = 0,
    ease: u32 = 250,
    streak: u32 = 0,
    attempts: u32 = 0,
    pub fn grade(r: *Review, q: u32, day: u32) void {
        r.attempts +|= 1;
        // Extra practice before the due date must not inflate the interval.
        if (q >= 3 and r.due > day) return;
        if (q < 3) {
            r.streak = 0;
            r.interval = 0;
        } else {
            r.interval = switch (r.streak) {
                0 => 1,
                1 => 6,
                else => @intCast(@min(36500, (@as(u64, r.interval) * r.ease + 99) / 100)),
            };
            r.streak +|= 1;
        }
        const d = 5 - q;
        r.ease = @max(130, (r.ease +| 10) -| d * (8 + d * 2));
        r.due = day +| r.interval;
    }
};
pub const Point = struct {
    x: i32,
    y: i32,
    pub fn far(p: Point, b: Point, n: u32) bool {
        return @abs(p.x - b.x) > n or @abs(p.y - b.y) > n;
    }
};

pub const Rect = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    pub fn has(r: Rect, p: Point) bool {
        return p.x >= r.x and p.x < r.x + r.width and p.y >= r.y and p.y < r.y + r.height;
    }
};
pub fn rect(x: i32, y: i32, wide: i32, tall: i32) Rect {
    return .{ .x = x, .y = y, .width = wide, .height = tall };
}

pub const Lesson = enum {
    choose,
    copy,
    move,
    words,
    column,

    // Look up the existing curriculum by its stable identity, independent of row order.
    pub fn index(lesson: Lesson) usize {
        const ids = comptime blk: {
            @setEvalBranchQuota(50000);
            var result: [5]usize = undefined;
            for ([_][]const u8{ "Choose what happens on drop", "Force a copy", "Force a move", "Select by whole words", "Select a rectangular block" }, 0..) |goal, k| {
                const section = [_]usize{ 0, 0, 0, 3, 2 };
                for (cards, 0..) |c, i| {
                    if (c.section == section[k] and std.mem.eql(u8, c.goal, goal)) {
                        result[k] = i;
                        break;
                    }
                } else @compileError("Missing practice lesson: " ++ goal);
            }
            break :blk result;
        };
        return ids[@intFromEnum(lesson)];
    }
    pub fn at(i: usize) ?Lesson {
        for (std.enums.values(Lesson)) |lesson| if (i == lesson.index()) return lesson;
        return null;
    }
};

// Start with the five introductory lessons, then follow the library in order.
pub fn suggestedAfter(i: usize) usize {
    const intro = std.enums.values(Lesson);
    if (Lesson.at(i)) |lesson| {
        const next = @intFromEnum(lesson) + 1;
        if (next < intro.len) return intro[next].index();
    }
    var next = if (Lesson.at(i) == null) i + 1 else 0;
    while (next < cards.len) : (next += 1) {
        if (Lesson.at(next) == null) return next;
    }
    return intro[0].index();
}

pub const Drop = enum {
    copy,
    move,
    shortcut,
    cancel,

    pub fn preview(button: Action, keys: u8, across_drives: bool) ?Drop {
        if (button != .click) return null;
        return switch (keys) {
            0 => if (across_drives) .copy else .move,
            1 => .copy,
            2 => .move,
            3, 4 => .shortcut,
            else => null,
        };
    }
};

pub fn spans(first: i32, last: i32, low: i32, high: i32) bool {
    return @min(first, last) == low and @max(first, last) == high;
}

// Terminal selection is inclusive, in cells. The status column starts after the names.
pub const Block = struct {
    pub const grid = rect(461, 305, 660, 108);
    pub const cell = 11;
    pub const row = 36;
    pub const nameLen = 10;
    pub fn col(p: Point) i32 {
        return @divFloor(p.x - grid.x, cell);
    }
    pub fn line(p: Point) i32 {
        return @divFloor(p.y - grid.y, row);
    }
    pub fn matches(a: Point, b: Point) bool {
        return spans(line(a), line(b), 0, 2) and spans(col(a), col(b), 0, nameLen - 1);
    }
};
pub const Stroke = struct {
    button: Action = .click,
    mods: u8 = 0,
    clicks: u8 = 0,
    start: Point = .{ .x = 0, .y = 0 },
    last: u64 = 0,
    moved: bool = false,
    turns: u8 = 0,
    peak: i32 = 0,
    direction: i32 = 0,
    pub fn begin(s: *Stroke, b: Action, m: u8, p: Point, time: u64, limit: u32) void {
        const repeat = s.button == b and s.mods == m and !s.moved and time - s.last <= limit and !p.far(s.start, 5);
        s.* = .{ .button = b, .mods = m, .start = p, .peak = p.x, .last = time, .clicks = if (repeat) s.clicks +| 1 else 1 };
    }
    pub fn move(s: *Stroke, p: Point) void {
        if (p.far(s.start, 6)) s.moved = true;
        if (@abs(p.x - s.peak) > 22) {
            const dir: i32 = if (p.x > s.peak) 1 else -1;
            if (dir == -s.direction) s.turns +|= 1;
            s.direction = dir;
            s.peak = p.x;
        }
    }
    pub fn matches(s: Stroke, a: Action) bool {
        return s.button == a.button() and s.clicks == a.count() and s.moved == (a.moves() and a != .auto) and (a != .shake or s.turns >= 3);
    }
};
test "classic intervals, failure and ease floor" {
    var r = Review{};
    r.grade(5, 100);
    try std.testing.expectEqual(101, r.due);
    r.grade(5, 100);
    try std.testing.expectEqual(1, r.streak);
    try std.testing.expectEqual(260, r.ease);
    r.grade(4, 101);
    try std.testing.expectEqual(107, r.due);
    r.grade(3, 107);
    try std.testing.expectEqual(16, r.interval);
    for (0..5) |_| r.grade(0, 123);
    try std.testing.expectEqual(130, r.ease);
    try std.testing.expectEqual(123, r.due);
    r.grade(4, 123);
    try std.testing.expectEqual(1, r.interval);
}
test "guided route starts with the five introductory lessons and visits each lesson once" {
    var i = Lesson.choose.index();
    var seen = [_]bool{false} ** cards.len;
    const actions = [_]Action{ .rightDrag, .drag, .drag, .words, .drag };
    const keys = [_]Mods{ .none, .ctrl, .shift, .none, .alt };
    for (0..cards.len) |step| {
        try std.testing.expect(!seen[i]);
        if (step < actions.len) {
            try std.testing.expect(Lesson.at(i) == std.enums.values(Lesson)[step]);
            try std.testing.expect(cards[i].action == actions[step] and cards[i].mods == keys[step]);
        }
        seen[i] = true;
        i = suggestedAfter(i);
    }
    try std.testing.expectEqual(Lesson.choose.index(), i);
}
test "drop preview follows held keys and drive boundaries" {
    try std.testing.expect(Drop.preview(.click, 1, false) == .copy);
    try std.testing.expect(Drop.preview(.click, 0, false) == .move);
    try std.testing.expect(Drop.preview(.click, 2, true) == .move);
    try std.testing.expect(Drop.preview(.click, 0, true) == .copy);
    try std.testing.expect(Drop.preview(.right, 0, false) == null);
}
test "rectangular selection accepts either diagonal but excludes trailing spaces" {
    const start = Point{ .x = Block.grid.x, .y = Block.grid.y };
    const end = Point{ .x = start.x + Block.cell * Block.nameLen - 1, .y = start.y + Block.grid.height - 1 };
    try std.testing.expect(Block.matches(start, end) and Block.matches(end, start));
    try std.testing.expect(Block.matches(.{ .x = end.x, .y = start.y }, .{ .x = start.x, .y = end.y }));
    try std.testing.expect(!Block.matches(start, .{ .x = end.x + 1, .y = end.y }));
    try std.testing.expect(!Block.matches(start, .{ .x = end.x, .y = end.y - Block.row }));
}
test "unique curriculum keys and coverage" {
    var counts = [_]usize{0} ** sections.len;
    for (cards, 0..) |c, i| {
        counts[c.section] += 1;
        for (cards[0..i]) |prev| try std.testing.expect(c.id != prev.id);
        try std.testing.expect(c.tip.len > 0 and c.goal.len <= 40 and c.target.len <= 30);
    }
    for (counts) |n| try std.testing.expect(n >= 8);
}
test "every lesson has a reachable practice control and a valid replay path" {
    const examples = @import("examples.zig");
    const scene = rect(419, 216, 760, 234);
    var count: usize = 0;
    for (cards, 0..) |card, i| {
        const example = examples.get(i) orelse {
            try std.testing.expect(Lesson.at(i) != null);
            continue;
        };
        count += 1;
        try std.testing.expect(example.subject.len > 0 and example.outcome.len > 0);
        try std.testing.expectEqual(card.action.moves() and card.action != .shake, example.finish != null);
        const start = examples.center(example.start);
        for ([_]?Rect{ example.start, example.finish }) |maybe| {
            const area = maybe orelse continue;
            try std.testing.expect(scene.has(.{ .x = area.x, .y = area.y }));
            try std.testing.expect(scene.has(.{ .x = area.x + area.width - 1, .y = area.y + area.height - 1 }));
            try std.testing.expect(area.has(examples.center(area)));
        }
        if (example.finish) |dest| {
            try std.testing.expect(examples.center(dest).far(start, 6));
            try std.testing.expect(example.accepts(examples.center(dest)));
            try std.testing.expect(!example.accepts(start));
        }
    }
    try std.testing.expectEqual(cards.len - std.enums.values(Lesson).len, count);
}
test "hold on final click, timeout and shake" {
    var s = Stroke{};
    for (1..4) |i| s.begin(.click, 0, .{ .x = 10, .y = 10 }, i * 100, 400);
    s.move(.{ .x = 80, .y = 10 });
    try std.testing.expect(s.matches(.lines) and !s.matches(.words));
    s.begin(.click, 0, .{ .x = 10, .y = 10 }, 1000, 400);
    for ([_]i32{ 60, 10, 60, 10 }) |x| s.move(.{ .x = x, .y = 10 });
    try std.testing.expect(s.matches(.shake));
    s.begin(.click, 0, .{ .x = 10, .y = 10 }, 1800, 400);
    try std.testing.expect(s.matches(.click));
}
