const std = @import("std");
const app = @import("main.zig");

pub const panic = std.debug.no_panic;

export fn SDL_main(argc: c_int, argv: ?[*]?[*:0]u8) c_int {
    _ = argc;
    _ = argv;
    app.run() catch return 1;
    return 0;
}
