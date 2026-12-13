const std = @import("std");
const core = @import("core.zig");
pub const w = @cImport({
    @cDefine("WIN32_LEAN_AND_MEAN", "1");
    @cDefine("_WIN32_WINNT", "0x0A00");
    @cInclude("windows.h");
    @cInclude("dwmapi.h");
});
pub const Point = core.Point;
pub const Rect = core.Rect;
pub const rect = core.rect;
pub fn int(n: anytype) i32 {
    return @intCast(n);
}
pub fn rgb(color: u32) u32 {
    return @byteSwap(color) >> 8;
}
pub var window: w.HWND = null;
var dc: w.HDC = null;
var mem: w.HDC = null;
var bitmap: w.HBITMAP = null;
var original: w.HGDIOBJ = null;
var width: i32 = 0;
var height: i32 = 0;
var zoom: i32 = 1000;
var ox: i32 = 0;
var oy: i32 = 0;
// The practice pane stays anchored at the right edge. Extra space goes to
// the lesson table instead of magnifying the entire UI on large monitors.
pub var left: i32 = 0;
pub var bottom: i32 = 800;
var fonts = [_][3]w.HFONT{.{ null, null, null }} ** 48;
pub fn logical(p: Point) Point {
    return .{ .x = @divFloor((p.x - ox) * 1000, zoom), .y = @divFloor((p.y - oy) * 1000, zoom) };
}
pub fn start(out: w.HDC) bool {
    var r: w.RECT = undefined;
    _ = w.GetClientRect(window, &r);
    if (r.right <= 0 or r.bottom <= 0) return false;
    if (width != r.right or height != r.bottom) {
        if (mem != null) {
            _ = w.SelectObject(mem, original);
            _ = w.DeleteObject(bitmap);
            _ = w.DeleteDC(mem);
            for (&fonts) |*row| for (row) |*font| {
                if (font.* != null) _ = w.DeleteObject(font.*);
                font.* = null;
            };
        }
        width = r.right;
        height = r.bottom;
        zoom = @max(1, @min(w.MulDiv(int(w.GetDpiForWindow(window)), 1000, 96), @divTrunc(width * 1000, 1200), @divTrunc(height * 1000, 800)));
        ox = width - w.MulDiv(1200, zoom, 1000);
        left = -w.MulDiv(ox, 1000, zoom);
        bottom = w.MulDiv(height, 1000, zoom);
        mem = w.CreateCompatibleDC(out);
        bitmap = w.CreateCompatibleBitmap(out, width, height);
        original = w.SelectObject(mem, bitmap);
    }
    dc = mem;
    _ = w.SaveDC(dc);
    _ = w.SetDCBrushColor(dc, rgb(0xf0f0f0));
    _ = w.FillRect(dc, &r, @ptrCast(@alignCast(w.GetStockObject(w.DC_BRUSH))));
    _ = w.SetMapMode(dc, w.MM_ANISOTROPIC);
    _ = w.SetWindowExtEx(dc, 1000, 1000, null);
    _ = w.SetViewportExtEx(dc, zoom, zoom, null);
    _ = w.SetViewportOrgEx(dc, ox, oy, null);
    _ = w.SetBkMode(dc, w.TRANSPARENT);
    _ = w.SelectObject(dc, w.GetStockObject(w.NULL_PEN));
    _ = w.SelectObject(dc, w.GetStockObject(w.DC_BRUSH));
    return true;
}
pub fn end(out: w.HDC) void {
    _ = w.RestoreDC(dc, -1);
    _ = w.BitBlt(out, 0, 0, width, height, dc, 0, 0, w.SRCCOPY);
}
pub fn box(r: Rect, color: u32) void {
    _ = w.SetDCBrushColor(dc, rgb(color));
    _ = w.Rectangle(dc, r.x, r.y, r.x + r.width + 1, r.y + r.height + 1);
}
pub fn frame(r: Rect, border: u32, fill: u32) void {
    box(r, border);
    box(rect(r.x + 1, r.y + 1, r.width - 2, r.height - 2), fill);
}
pub fn mouseShape(r: Rect, radius: i32, color: u32) void {
    _ = w.SetDCBrushColor(dc, rgb(color));
    _ = w.RoundRect(dc, r.x, r.y, r.x + r.width + 1, r.y + r.height + 1, radius * 2, radius * 2);
}
pub fn dot(x: i32, y: i32, r: i32, c: u32) void {
    _ = w.SetDCBrushColor(dc, rgb(c));
    _ = w.Ellipse(dc, x - r, y - r, x + r + 1, y + r + 1);
}
pub fn line(x: i32, y: i32, xx: i32, yy: i32, weight: i32, color: u32) void {
    const pen = w.CreatePen(w.PS_SOLID, weight, rgb(color));
    const old = w.SelectObject(dc, pen);
    _ = w.MoveToEx(dc, x, y, null);
    _ = w.LineTo(dc, xx, yy);
    _ = w.SelectObject(dc, old);
    _ = w.DeleteObject(pen);
}
pub const Face = enum { normal, bold, mono };
pub const Align = enum { start, center, wrap };
fn selectFont(size: usize, face: Face) void {
    const font = &fonts[size][@intFromEnum(face)];
    if (font.* == null) font.* = w.CreateFontA(-int(size), 0, 0, 0, if (face == .bold) 650 else 400, 0, 0, 0, w.DEFAULT_CHARSET, 0, 0, w.CLEARTYPE_QUALITY, 0, if (face == .mono) "Consolas" else "Segoe UI");
    _ = w.SelectObject(dc, font.*);
}
pub fn textWidth(size: usize, face: Face, s: []const u8) i32 {
    selectFont(size, face);
    var extent: w.SIZE = undefined;
    if (w.GetTextExtentPoint32A(dc, s.ptr, int(s.len), &extent) == 0) return 0;
    return extent.cx;
}
pub fn text(r: Rect, size: usize, face: Face, color: u32, align_: Align, s: []const u8) void {
    selectFont(size, face);
    _ = w.SetTextColor(dc, rgb(color));
    var area = w.RECT{ .left = r.x, .top = r.y, .right = r.x + r.width, .bottom = r.y + r.height };
    const flags: u32 = switch (align_) {
        .start => w.DT_SINGLELINE | w.DT_VCENTER | w.DT_END_ELLIPSIS,
        .center => w.DT_SINGLELINE | w.DT_CENTER | w.DT_VCENTER,
        .wrap => w.DT_WORDBREAK,
    };
    _ = w.DrawTextA(dc, s.ptr, int(s.len), &area, flags | w.DT_NOPREFIX);
}
pub fn now() u64 {
    return w.GetTickCount64();
}
pub fn today() u32 {
    var ft: w.FILETIME = undefined;
    w.GetSystemTimeAsFileTime(&ft);
    return @intCast(((@as(u64, ft.dwHighDateTime) << 32) | ft.dwLowDateTime) / 864000000000);
}
const path = "Software\\MouseAtlas";
pub const History = [core.cards.len]core.Review;
pub fn load(history: *History) void {
    var buf: [1024]core.Review = undefined;
    var bytes: u32 = @sizeOf(@TypeOf(buf));
    var key: w.HKEY = null;
    if (w.RegOpenCurrentUser(w.KEY_READ, &key) != 0) return;
    defer _ = w.RegCloseKey(key);
    if (w.RegGetValueA(key, path, "SM2v1", w.RRF_RT_REG_BINARY, null, &buf, &bytes) != 0) return;
    for (buf[0 .. bytes / @sizeOf(core.Review)]) |review| {
        for (core.cards, 0..) |card, i| if (card.id == review.id) {
            history[i] = review;
            break;
        };
    }
}
pub fn save(history: *const History) bool {
    var key: w.HKEY = null;
    if (w.RegOpenCurrentUser(w.KEY_WRITE, &key) != 0) return false;
    defer _ = w.RegCloseKey(key);
    return w.RegSetKeyValueA(key, path, "SM2v1", w.REG_BINARY, history, @sizeOf(History)) == 0;
}
