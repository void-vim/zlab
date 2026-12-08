const std = @import("std");
const Io = std.Io;
const net = Io.net;

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    const addr = try net.IpAddress.parse("127.0.0.1", 8080);
    var server = try addr.listen(io, .{ .reuse_address = true });
    defer server.deinit(io);

    std.debug.print("TCP server listening on 127.0.0.1:8080\n", .{});

    while (true) {
        const conn = server.accept(io) catch |err| {
            std.debug.print("accept failed: {}\n", .{err});
            continue;
        };
        handleClient(io, conn) catch |err| {
            std.debug.print("client error: {}\n", .{err});
        };
    }
}

fn handleClient(io: Io, conn: net.Stream) !void {
    defer conn.close(io);

    var backing: [1024]u8 = undefined;
    var iov: [1][]u8 = .{&backing};

    while (true) {
        const n = try conn.read(io, &iov);
        if (n == 0) return;

        const raw = backing[0..n];
        const trimmed = std.mem.trimEnd(u8, raw, "\r\n");
        const resp = reply(trimmed);

        std.debug.print("Received: {s} | Reply: {s}\n", .{ trimmed, resp });

        var out_buf: [1024]u8 = undefined;
        var w = conn.writer(io, &out_buf);
        try w.interface.writeAll(resp);
        try w.interface.writeAll("\n");
        try w.interface.flush();
    }
}

fn reply(message: []const u8) []const u8 {
    if (std.mem.eql(u8, message, "PING")) {
        return "PONG";
    }

    if (std.mem.startsWith(u8, message, "ECHO ")) {
        return message[5..];
    }

    return "Try: PING or ECHO <msg>";
}
