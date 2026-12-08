const std = @import("std");
const Io = std.Io;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const alloc = init.arena.allocator();

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    while (true) {
        var cwd_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
        const cwd_len = std.process.currentPath(io, &cwd_buf) catch blk: {
            const fallback = "zshell";
            @memcpy(cwd_buf[0..fallback.len], fallback);
            break :blk fallback.len;
        };
        const cwd = cwd_buf[0..cwd_len];
        var short_buf: [256]u8 = undefined;
        const prompt_path = formatShortPath(cwd, &short_buf);

        try stdout_writer.print("~{s} > ", .{prompt_path});
        try stdout_writer.flush();

        var stdin_buffer: [4096]u8 = undefined;
        var stdin_reader = std.Io.File.stdin().reader(io, &stdin_buffer);
        const stdin_interface = &stdin_reader.interface;
        const input: ?[]const u8 = stdin_interface.takeDelimiter('\n') catch |err| {
            std.debug.print("Failed to read input: {}\n", .{err});
            continue;
        };

        var list_path: std.ArrayList([]const u8) = .empty;
        defer list_path.deinit(alloc);

        if (input) |value| {
            var iterator = std.mem.tokenizeAny(u8, value, " \t");
            var cmd: std.ArrayList([]const u8) = .empty;
            defer cmd.deinit(alloc);

            while (iterator.next()) |arg| {
                try cmd.append(alloc, arg);
            }

            if (cmd.items.len > 0) {
                const program = cmd.items[0];

                if (std.mem.eql(u8, program, "cd")) {
                    if (cmd.items.len < 2) {
                        try stdout_writer.writeAll("cd: missing argument\n");
                        try stdout_writer.flush();
                        continue;
                    }
                    const target_path = cmd.items[1];
                    // chdir need a sentinal value type [*:0]
                    const path_dir: [:0]u8 = try alloc.dupeSentinel(u8, target_path, 0);
                    defer alloc.free(path_dir);

                    const rc = std.posix.system.chdir(path_dir);
                    if (rc != 0) {
                        try stdout_writer.print("cd: no such file or directory: {s}\n", .{target_path});
                        try stdout_writer.flush();
                    }
                } else if (std.mem.eql(u8, program, "exit")) {
                    std.process.cleanExit(io);
                    break;
                } else {
                    var child = std.process.spawn(io, .{ .argv = cmd.items }) catch {
                        try stdout_writer.writeAll("unkwnon command!\n");
                        try stdout_writer.flush();
                        continue;
                    };
                    defer child.kill(io);
                    _ = child.wait(io) catch |err| {
                        std.debug.print("process wait failed: {}", .{err});
                    };
                }
            }
        }
    }
}

fn formatShortPath(path: []const u8, buf: []u8) []const u8 {
    var it = std.mem.tokenizeScalar(u8, path, '/');
    var buf_idx: usize = 0;

    var comps_storage: [32][]const u8 = undefined;
    var comps_len: usize = 0;

    while (it.next()) |comp| {
        if (comps_len < comps_storage.len) {
            comps_storage[comps_len] = comp;
            comps_len += 1;
        }
    }

    if (comps_len == 0) {
        if (buf.len > 0) {
            buf[0] = '/';
            return buf[0..1];
        }
        return "/";
    }

    for (comps_storage[0..comps_len], 0..) |comp, i| {
        if (buf_idx >= buf.len) break;
        buf[buf_idx] = '/';
        buf_idx += 1;

        if (i == comps_len - 1) {
            const len = @min(comp.len, buf.len - buf_idx);
            @memcpy(buf[buf_idx .. buf_idx + len], comp[0..len]);
            buf_idx += len;
        } else if (comp.len > 0) {
            if (buf_idx < buf.len) {
                buf[buf_idx] = comp[0];
                buf_idx += 1;
            }
        }
    }

    return buf[0..buf_idx];
}
