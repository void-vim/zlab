const std = @import("std");
const Io = std.Io;
const http = std.http;

const Todo = struct { id: u32, title: []const u8, done: bool };
const Input = struct { title: []const u8, done: bool = false };

/// In-memory "database". Every connection shares it, so it has a lock.
const Store = struct {
    gpa: std.mem.Allocator,
    mutex: Io.Mutex = .init,
    todos: std.ArrayList(Todo) = .empty,
    next_id: u32 = 1,

    fn indexOf(store: *Store, id: u32) ?usize {
        for (store.todos.items, 0..) |todo, i| {
            if (todo.id == id) return i;
        }
        return null;
    }
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var store: Store = .{ .gpa = init.gpa };

    const address = try Io.net.IpAddress.parse("127.0.0.1", 8080);
    var server = try address.listen(io, .{ .reuse_address = true });
    defer server.deinit(io);
    std.log.info("listening on http://127.0.0.1:8080", .{});

    var group: Io.Group = .init;
    defer group.cancel(io);

    while (true) {
        const stream = try server.accept(io);
        group.concurrent(io, handleConnection, .{ io, stream, &store }) catch |err| {
            std.log.err("cannot start task: {t}", .{err});
            stream.close(io);
        };
    }
}

fn handleConnection(io: Io, stream: Io.net.Stream, store: *Store) void {
    defer stream.close(io);

    var read_buffer: [8 * 1024]u8 = undefined;
    var write_buffer: [4 * 1024]u8 = undefined;
    var reader = stream.reader(io, &read_buffer);
    var writer = stream.writer(io, &write_buffer);
    var server: http.Server = .init(&reader.interface, &writer.interface);

    // One connection can carry many requests (keep-alive).
    while (true) {
        var request = server.receiveHead() catch return;
        handleRequest(io, &request, store) catch |err| {
            std.log.err("request failed: {t}", .{err});
            return;
        };
        if (!request.head.keep_alive) return;
    }
}

fn handleRequest(io: Io, request: *http.Server.Request, store: *Store) !void {
    // Temporary memory, freed when this request is done.
    var arena_state: std.heap.ArenaAllocator = .init(store.gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // Copy these now: reading the body invalidates the strings in `head`.
    const method = request.head.method;
    const target = try arena.dupe(u8, request.head.target);
    std.log.info("{} {s}", .{method, target});

    // Routes: /todos and /todos/{id}
    var id: ?u32 = null;
    if (std.mem.cutPrefix(u8, target, "/todos/")) |rest| {
        id = std.fmt.parseInt(u32, rest, 10) catch
            return sendError(request, .bad_request, "invalid id");
    } else if (!std.mem.eql(u8, target, "/todos")) {
        return sendError(request, .not_found, "not found");
    }

    // Read the JSON body for create and update, before taking the lock.
    var input: ?Input = null;
    if (method == .POST or method == .PUT) {
        var body_buffer: [1024]u8 = undefined;
        const body_reader = try request.readerExpectContinue(&body_buffer);
        const body = body_reader.allocRemaining(arena, .limited(64 * 1024)) catch
            return sendError(request, .bad_request, "cannot read body");
        input = std.json.parseFromSliceLeaky(Input, arena, body, .{}) catch
            return sendError(request, .bad_request, "invalid JSON");
    }

    // Do the work under the lock, but send the response after unlocking.
    const status: http.Status, const json: []const u8 = work: {
        var status: http.Status = .ok;
        var json: []const u8 = "";
        try store.mutex.lock(io);
        defer store.mutex.unlock(io);

        if (id) |todo_id| {
            const i = store.indexOf(todo_id) orelse
                break :work .{ .not_found, try toJson(arena, .{ .@"error" = "todo not found" }) };
            const todo = &store.todos.items[i];
            switch (method) {
                .GET => json = try toJson(arena, todo.*),
                .PUT => {
                    const title = try store.gpa.dupe(u8, input.?.title);
                    store.gpa.free(todo.title);
                    todo.title = title;
                    todo.done = input.?.done;
                    json = try toJson(arena, todo.*);
                },
                .DELETE => {
                    store.gpa.free(todo.title);
                    _ = store.todos.orderedRemove(i);
                    status = .no_content;
                },
                else => status = .method_not_allowed,
            }
        } else switch (method) {
            .GET => json = try toJson(arena, store.todos.items),
            .POST => { // Create
                const title = try store.gpa.dupe(u8, input.?.title);
                errdefer store.gpa.free(title);
                const todo: Todo = .{ .id = store.next_id, .title = title, .done = input.?.done };
                try store.todos.append(store.gpa, todo);
                store.next_id += 1;
                status = .created;
                json = try toJson(arena, todo);
            },
            else => status = .method_not_allowed,
        }
        break :work .{ status, json };
    };
    try sendJson(request, status, json);
}

fn toJson(arena: std.mem.Allocator, value: anytype) ![]const u8 {
    return std.json.Stringify.valueAlloc(arena, value, .{});
}

fn sendJson(request: *http.Server.Request, status: http.Status, json: []const u8) !void {
    try request.respond(json, .{
        .status = status,
        .extra_headers = &.{.{ .name = "content-type", .value = "application/json" }},
    });
}

fn sendError(request: *http.Server.Request, status: http.Status, message: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    try std.json.Stringify.value(.{ .@"error" = message }, .{}, &writer);
    try sendJson(request, status, writer.buffered());
}
