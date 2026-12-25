const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sdl_lib = b.option([]const u8, "sdl-lib", "Folder containing the SDL3 library (if not installed system-wide)");

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    if (sdl_lib) |dir| {
        exe_mod.addLibraryPath(.{ .cwd_relative = dir });
        exe_mod.addRPath(.{ .cwd_relative = dir });
    }
    exe_mod.linkSystemLibrary("SDL3", .{});

    const exe = b.addExecutable(.{ .name = "brickshot", .root_module = exe_mod });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
    b.step("run", "Play the game").dependOn(&run_cmd.step);

    // Game rules have no SDL dependency, so they can be tested on their own.
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/game.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    b.step("test", "Run game logic tests").dependOn(&b.addRunArtifact(tests).step);
}
