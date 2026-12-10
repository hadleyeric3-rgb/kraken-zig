const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Main Kraken application
    const main_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const main_exe = b.addExecutable(.{
        .name = "kraken-zig",
        .root_module = main_mod,
    });

    b.installArtifact(main_exe);

    const main_run = b.addRunArtifact(main_exe);
    const run_step = b.step("run", "Run Kraken engine");
    run_step.dependOn(&main_run.step);

    // Native WebSocket test
    const ws_mod = b.createModule(.{
        .root_source_file = b.path("src/ws_test.zig"),
        .target = target,
        .optimize = optimize,
    });

    const ws_exe = b.addExecutable(.{
        .name = "ws_test",
        .root_module = ws_mod,
    });

    const ws_run = b.addRunArtifact(ws_exe);
    const ws_step = b.step("run-ws-test", "Run Kraken WebSocket test");
    ws_step.dependOn(&ws_run.step);
}
