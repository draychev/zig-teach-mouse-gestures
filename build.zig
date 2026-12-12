const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{ .default_target = .{ .cpu_arch = .x86_64, .os_tag = .windows, .abi = .gnu } });
    const module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = b.standardOptimizeOption(.{}),
        .link_libc = true,
    });
    for ([_][]const u8{ "user32", "gdi32", "dwmapi", "advapi32" }) |lib| module.linkSystemLibrary(lib, .{});
    module.addWin32ResourceFile(.{ .file = b.path("atlas.rc") });
    const exe = b.addExecutable(.{ .name = "MouseAtlas", .root_module = module });
    // Zig 0.14 uses .Windows; newer Zig uses .windows.
    exe.subsystem = if (@hasField(@TypeOf(exe.subsystem.?), "windows")) .windows else .Windows;
    b.installArtifact(exe);
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/core.zig"),
        .target = b.graph.host,
    }) });
    b.step("test", "Test curriculum, gestures and SM-2 on the host").dependOn(&b.addRunArtifact(tests).step);
}
