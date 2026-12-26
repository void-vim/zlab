const std = @import("std");
const net = std.Io.net;

// how i read the reply
// 2 hex char = 1 byte, and position start from 0
//
// example reply for google.com:
//
// header (byte 0-11)
// 757d  8180   0001       0006     0000       0000
// id    flags  questions  answers  authority  additional
//
// question (byte 12-27)
// 06 676f6f676c65  03 636f6d  00   0001  0001
// 6  g o o g l e   3  c o m   end  type  class
//
// first answer (byte 28-43), the next one look the same
// c00c  0001  0001   000000fa  0004    acd9d364
// name  type  class  ttl       length  data (ip)
// +0    +2    +4     +6        +10     +12
//
// where the +number from? i add the size of the fields before it
// name 2, type 2, class 2, ttl 4, length 2

// one answer from the reply
const Answer = struct {
    name: u16, // pointer, c00c mean "look at byte 12"
    kind: u16, // 1 = A (ipv4)
    class: u16, // 1 = internet
    ttl: u32, // how many second i can keep it
    data: []const u8, // the ip
};

// read one answer that start at pos
// only work if the name is a 2 byte pointer
fn parseAnswer(reply: []const u8, pos: usize) !Answer {
    // check the 12 byte of fields is really there
    if (pos + 12 > reply.len) return error.ShortReply;
    const len = std.mem.readInt(u16, reply[pos + 10 ..][0..2], .big);
    // same for the data
    if (pos + 12 + len > reply.len) return error.ShortReply;

    return .{
        .name = std.mem.readInt(u16, reply[pos..][0..2], .big),
        .kind = std.mem.readInt(u16, reply[pos + 2 ..][0..2], .big),
        .class = std.mem.readInt(u16, reply[pos + 4 ..][0..2], .big),
        .ttl = std.mem.readInt(u32, reply[pos + 6 ..][0..4], .big),
        .data = reply[pos + 12 ..][0..len],
    };
}

// "example.com" become 7 example 3 com 0
// no dots, each word has its length in front
fn writeName(w: *std.Io.Writer, name: []const u8) !void {
    var labels = std.mem.splitScalar(u8, std.mem.trimEnd(u8, name, "."), '.');
    while (labels.next()) |label| {
        if (label.len == 0 or label.len > 63) return error.InvalidName;
        try w.writeByte(@intCast(label.len));
        try w.writeAll(label);
    }
    try w.writeByte(0);
}

// header (12 byte) then my question
fn buildQuery(buf: []u8, id: u16, name: []const u8) ![]const u8 {
    var w: std.Io.Writer = .fixed(buf);
    try w.writeInt(u16, id, .big);
    try w.writeInt(u16, 0x0100, .big); // flags: please do the full lookup
    try w.writeInt(u16, 1, .big); // 1 question
    try w.writeInt(u16, 0, .big); // answers
    try w.writeInt(u16, 0, .big); // authority
    try w.writeInt(u16, 0, .big); // additional
    try writeName(&w, name);
    try w.writeInt(u16, 1, .big); // type A, i want ipv4
    try w.writeInt(u16, 1, .big); // class internet
    return w.buffered();
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 2) {
        std.debug.print("usage: {s} <domain>\n", .{args[0]});
        return;
    }

    var id_bytes: [2]u8 = undefined;
    io.random(&id_bytes);
    const id = std.mem.readInt(u16, &id_bytes, .big);

    var query_buf: [512]u8 = undefined;
    const query = try buildQuery(&query_buf, id, args[1]);

    const server: net.IpAddress = try .parse("1.1.1.1", 53);
    const local: net.IpAddress = try .parse("0.0.0.0", 0); // 0 = any free port
    const socket = try local.bind(io, .{ .mode = .dgram, .protocol = .udp });
    defer socket.close(io);

    try socket.send(io, &server, query);

    var reply_buf: [512]u8 = undefined;
    const msg = try socket.receiveTimeout(io, &reply_buf, .{ .duration = .{
        .raw = .fromSeconds(3),
        .clock = .awake,
    } });
    const reply = msg.data;

    if (reply.len < 12) return error.ShortReply;
    if (std.mem.readInt(u16, reply[0..2], .big) != id) return error.IdMismatch;

    const flags = std.mem.readInt(u16, reply[2..4], .big);
    const answers = std.mem.readInt(u16, reply[6..8], .big);

    std.debug.print("got {d} bytes, rcode={d}, answers={d}\n", .{ reply.len, flags & 0x000f, answers });
    std.debug.print("{x}\n", .{reply});

    // the reply copy my question, so answers start after it
    var pos: usize = query.len;
    for (0..answers) |_| {
        const answer = try parseAnswer(reply, pos);

        if (answer.kind == 1 and answer.data.len == 4) {
            const ip = answer.data;
            std.debug.print("ip: {d}.{d}.{d}.{d}\n", .{ ip[0], ip[1], ip[2], ip[3] });
            std.debug.print("name: {d}\ntype: {d}\nclass: {d}\nttl: {d}\nlength: {d}\n\n", .{ answer.name, answer.kind, answer.class, answer.ttl, ip.len });
        }

        // go to next answer: 12 byte of fields + the data
        pos += 12 + answer.data.len;
    }
}

test "writeName encodes labels" {
    var buf: [32]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try writeName(&w, "example.com");
    try std.testing.expectEqualSlices(u8, "\x07example\x03com\x00", w.buffered());
}
