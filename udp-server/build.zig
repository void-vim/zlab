const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe_server = b.addExecutable(.{
        .name = "udp_server",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/server.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const exe_client = b.addExecutable(.{
        .name = "udp_client",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/client.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    b.installArtifact(exe_server);
    b.installArtifact(exe_client);

    const run_server_cmd = b.addRunArtifact(exe_server);
    run_server_cmd.step.dependOn(b.getInstallStep());
    run_server_cmd.addPassthruArgs();
    const run_server_step = b.step("run-server", "Run the UDP server");
    run_server_step.dependOn(&run_server_cmd.step);

    const run_client_cmd = b.addRunArtifact(exe_client);
    run_client_cmd.step.dependOn(b.getInstallStep());
    run_client_cmd.addPassthruArgs();
    const run_client_step = b.step("run-client", "Run the UDP client");
    run_client_step.dependOn(&run_client_cmd.step);

    const server_tests = b.addTest(.{
        .root_module = exe_server.root_module,
    });
    const run_server_tests = b.addRunArtifact(server_tests);

    const client_tests = b.addTest(.{
        .root_module = exe_client.root_module,
    });
    const run_client_tests = b.addRunArtifact(client_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_server_tests.step);
    test_step.dependOn(&run_client_tests.step);
}
