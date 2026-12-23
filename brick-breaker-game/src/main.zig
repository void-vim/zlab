const std = @import("std");
const sdl = @import("sdl3");

const audio = @import("audio.zig");
const color = @import("color.zig");
const config = @import("config.zig");
const gm = @import("game.zig");

pub fn main() !void {
    sdl.init(.{ .video = true, .audio = true }) catch |err| {
        std.debug.print("SDL init failed: {s}\n", .{sdl.lastErrorText()});
        return err;
    };
    defer sdl.quit();

    const both = try sdl.createWindowAndRenderer(
        "Brick Breaker",
        config.screen_w,
        config.screen_h,
        .{},
    );

    var start_sound = try audio.Sound.load("./src/audio/game_start.wav");
    var end_sound = try audio.Sound.load("./src/audio/game_over.wav");
    try start_sound.play();

    defer both.window.deinit();
    defer both.renderer.deinit();
    defer start_sound.deinit();
    defer end_sound.deinit();

    const renderer = both.renderer;

    var game: gm.Game = .{};
    var last = sdl.timer.ticksNs();
    var left = false;
    var right = false;

    main_loop: while (true) {
        while (sdl.events.poll()) |event| {
            switch (event) {
                .quit => break :main_loop,
                .window => |e| if (e.kind == .close_requested) break :main_loop,
                .mouse_motion => |e| {
                    if (game.state == .ready or game.state == .playing)
                        game.movePaddle(e.x - config.paddle_w / 2);
                },
                .mouse_button_down => game.launch(),
                .key_down => |e| {
                    switch (e.key) {
                        .escape => break :main_loop,
                        .left, .a => left = true,
                        .right, .d => right = true,
                        .space => game.launch(),
                        .p => if (game.state == .playing) {
                            game.state = .paused;
                        } else if (game.state == .paused) {
                            game.state = .playing;
                        },
                        .r => game = .{},
                        else => {},
                    }
                },
                .key_up => |e| {
                    switch (e.key) {
                        .left, .a => left = false,
                        .right, .d => right = false,
                        else => {},
                    }
                },
                else => {},
            }
        }

        const now = sdl.timer.ticksNs();
        // Cap dt so dragging the window does not teleport the ball.
        const dt = @min(@as(f32, @floatFromInt(now - last)) / 1e9, 0.05);
        last = now;

        var dir: f32 = 0;
        if (left) dir -= 1;
        if (right) dir += 1;
        if (game.state == .ready or game.state == .playing)
            game.movePaddle(game.paddle_x + dir * config.paddle_speed * dt);

        const prev_state = game.state;
        game.update(dt);
        if (prev_state != .game_over and game.state == .game_over) try end_sound.play();
        try gm.draw(renderer, &game);
        sdl.timer.delay(4); // don't spin the CPU at 100%
    }
}
