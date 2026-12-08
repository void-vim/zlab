const std = @import("std");
const Io = std.Io;
const net = Io.net;

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    const server_addr = try net.IpAddress.parse("127.0.0.1", 8080);
    const conn = try server_addr.connect(io, .{ .mode = .stream });
    defer conn.close(io);

    var stdin_buffer: [1024]u8 = undefined;
    var stdin_reader = Io.File.stdin().reader(io, &stdin_buffer);

    var write_buf: [1024]u8 = undefined;
    var read_backing: [1024]u8 = undefined;
    var read_iov: [1][]u8 = .{&read_backing};

    while (true) {
        std.debug.print("> ", .{});
        const line = try stdin_reader.interface.takeDelimiter('\n') orelse break;

        var request_buffer: [1024]u8 = undefined;
        const request = if (std.mem.eql(u8, line, "PING"))
            line
        else
            try std.fmt.bufPrint(&request_buffer, "ECHO {s}", .{line});

        var w = conn.writer(io, &write_buf);
        try w.interface.writeAll(request);
        try w.interface.writeAll("\n");
        try w.interface.flush();

        const n = try conn.read(io, &read_iov);
        if (n == 0) break;

        std.debug.print("{s}", .{read_backing[0..n]});
    }
}
