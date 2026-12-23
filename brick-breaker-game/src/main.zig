const std = @import("std");
const sdl = @import("sdl3");

const audio = @import("audio.zig");

const screen_w = 800;
const screen_h = 600;

const cols = 10;
const rows = 6;
const brick_w = 72;
const brick_h = 24;
const brick_gap = 6;
const bricks_left = (screen_w - (cols * brick_w + (cols - 1) * brick_gap)) / 2;
const bricks_top = 60;

const paddle_w = 110;
const paddle_h = 14;
const paddle_y = screen_h - 10;
const paddle_speed = 600.0; // pixels per second

const ball_size = 12;
const start_speed = 360.0;
const max_speed = 700.0;

const gruvbox = struct {
    const bg: sdl.Color = .rgb(0x28, 0x28, 0x28);
    const fg: sdl.Color = .rgb(0xeb, 0xdb, 0xb2);
    const red: sdl.Color = .rgb(0xfb, 0x49, 0x34);
    const orange: sdl.Color = .rgb(0xfe, 0x80, 0x19);
    const yellow: sdl.Color = .rgb(0xfa, 0xbd, 0x2f);
    const green: sdl.Color = .rgb(0xb8, 0xbb, 0x26);
    const aqua: sdl.Color = .rgb(0x8e, 0xc0, 0x7c);
    const blue: sdl.Color = .rgb(0x83, 0xa5, 0x98);
    const purple: sdl.Color = .rgb(0xd3, 0x86, 0x9b);
};

const State = enum { ready, playing, paused, game_over };

const Game = struct {
    paddle_x: f32 = (screen_w - paddle_w) / 2,
    ball: sdl.FRect = .{ .x = 0, .y = 0, .w = ball_size, .h = ball_size },
    vx: f32 = 0,
    vy: f32 = 0,
    speed: f32 = start_speed,
    bricks: [rows][cols]bool = @splat(@splat(true)),
    remaining: u32 = rows * cols,
    score: u32 = 0,
    lives: u32 = 3,
    level: u32 = 1,
    state: State = .ready,

    fn launch(self: *Game) void {
        if (self.state != .ready) return;
        self.vx = self.speed * 0.5;
        self.vy = -self.speed * 0.866;
        self.state = .playing;
    }

    fn stickBallToPaddle(self: *Game) void {
        self.ball.x = self.paddle_x + (paddle_w - ball_size) / 2;
        self.ball.y = paddle_y - ball_size;
    }

    fn movePaddle(self: *Game, x: f32) void {
        self.paddle_x = std.math.clamp(x, 0, screen_w - paddle_w);
    }

    fn update(self: *Game, dt: f32) void {
        if (self.state == .ready) self.stickBallToPaddle();
        if (self.state != .playing) return;

        // Move in small steps so a fast ball cannot skip through things.
        const steps = 4;
        const step = dt / steps;
        for (0..steps) |_| {
            self.ball.x += self.vx * step;
            self.bounceWalls();
            if (self.hitBrick()) self.vx = -self.vx;

            self.ball.y += self.vy * step;
            if (self.hitBrick()) self.vy = -self.vy;

            self.bouncePaddle();

            if (self.remaining == 0) return self.nextLevel();
            if (self.ball.y > screen_h) return self.loseLife();
        }
    }

    fn bounceWalls(self: *Game) void {
        if (self.ball.x < 0) {
            self.ball.x = 0;
            self.vx = @abs(self.vx);
        } else if (self.ball.x + ball_size > screen_w) {
            self.ball.x = screen_w - ball_size;
            self.vx = -@abs(self.vx);
        }
        if (self.ball.y < 0) {
            self.ball.y = 0;
            self.vy = @abs(self.vy);
        }
    }

    fn bouncePaddle(self: *Game) void {
        const paddle = paddleRect(self.paddle_x);
        if (self.vy <= 0 or !overlaps(self.ball, paddle)) return;

        // Where the ball lands decides the angle: -1 is the left edge, 1 the right.
        const ball_center = self.ball.x + ball_size / 2.0;
        const paddle_center = self.paddle_x + paddle_w / 2.0;
        const offset = std.math.clamp((ball_center - paddle_center) / (paddle_w / 2.0), -1, 1);
        const angle = offset * std.math.degreesToRadians(60.0);

        self.vx = self.speed * @sin(angle);
        self.vy = -self.speed * @cos(angle);
        self.ball.y = paddle_y - ball_size;
    }

    /// Removes the first brick touching the ball. Returns true if there was one.
    fn hitBrick(self: *Game) bool {
        for (0..rows) |row| {
            for (0..cols) |col| {
                if (!self.bricks[row][col]) continue;
                const rect = brickRect(row, col);
                if (!overlaps(self.ball, rect)) continue;

                self.bricks[row][col] = false;
                self.remaining -= 1;
                self.score += @intCast((rows - row) * 10);
                self.speedUp(1.01);
                return true;
            }
        }
        return false;
    }

    fn speedUp(self: *Game, factor: f32) void {
        const new_speed = @min(self.speed * factor, max_speed);
        const ratio = new_speed / self.speed;
        self.vx *= ratio;
        self.vy *= ratio;
        self.speed = new_speed;
    }

    fn loseLife(self: *Game) void {
        self.lives -= 1;
        self.state = if (self.lives == 0) .game_over else .ready;
    }

    fn nextLevel(self: *Game) void {
        self.level += 1;
        self.lives = 3;
        self.bricks = @splat(@splat(true));
        self.remaining = rows * cols;
        self.speed = @min(start_speed + 40.0 * @as(f32, @floatFromInt(self.level - 1)), max_speed);
        self.state = .ready;
    }
};

fn paddleRect(x: f32) sdl.FRect {
    return .{ .x = x, .y = paddle_y, .w = paddle_w, .h = paddle_h };
}

fn brickRect(row: usize, col: usize) sdl.FRect {
    return .{
        .x = @floatFromInt(bricks_left + col * (brick_w + brick_gap)),
        .y = @floatFromInt(bricks_top + row * (brick_h + brick_gap)),
        .w = brick_w,
        .h = brick_h,
    };
}

fn overlaps(a: sdl.FRect, b: sdl.FRect) bool {
    return a.x < b.x + b.w and a.x + a.w > b.x and
        a.y < b.y + b.h and a.y + a.h > b.y;
}

fn text(renderer: sdl.Renderer, x: f32, y: f32, str: [:0]const u8) !void {
    // The built-in debug font is 8x8, so draw it at double size.
    try renderer.setScale(2, 2);
    try renderer.debugText(x / 2, y / 2, str);
    try renderer.setScale(1, 1);
}

fn centeredText(renderer: sdl.Renderer, y: f32, str: [:0]const u8) !void {
    const width: f32 = @floatFromInt(str.len * 16);
    try text(renderer, (screen_w - width) / 2, y, str);
}

fn draw(renderer: sdl.Renderer, game: *const Game) !void {
    // One per brick row, top to bottom.
    const colors = [rows]sdl.Color{
        gruvbox.red,   gruvbox.orange, gruvbox.yellow,
        gruvbox.green, gruvbox.blue,   gruvbox.purple,
    };

    // Background
    try renderer.setDrawColor(gruvbox.bg);
    try renderer.clear();

    // Bricks
    for (0..rows) |row| {
        try renderer.setDrawColor(colors[row]);
        for (0..cols) |col| {
            if (game.bricks[row][col]) try renderer.fillRect(brickRect(row, col));
        }
    }

    // Paddle
    try renderer.setDrawColor(gruvbox.aqua);
    try renderer.fillRect(paddleRect(game.paddle_x));

    // Ball
    try renderer.setDrawColor(gruvbox.fg);
    try renderer.fillRect(game.ball);

    // HUD and messages
    try renderer.setDrawColor(gruvbox.fg);
    var buf: [64]u8 = undefined;
    const hud = try std.fmt.bufPrint(buf[0 .. buf.len - 1], "Score {d}  Lives {d}  Level {d}", .{ game.score, game.lives, game.level });
    buf[hud.len] = 0;
    try text(renderer, 16, 16, buf[0..hud.len :0]);

    switch (game.state) {
        .ready => try centeredText(renderer, 400, "SPACE or click to launch"),
        .paused => try centeredText(renderer, 400, "PAUSED - press P"),
        .game_over => try centeredText(renderer, 400, "GAME OVER - press R"),
        .playing => {},
    }

    try renderer.present();
}

pub fn main() !void {
    sdl.init(.{ .video = true, .audio = true }) catch |err| {
        std.debug.print("SDL init failed: {s}\n", .{sdl.lastErrorText()});
        return err;
    };
    defer sdl.quit();

    const both = try sdl.createWindowAndRenderer(
        "Brick Breaker",
        screen_w,
        screen_h,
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

    var game: Game = .{};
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
                        game.movePaddle(e.x - paddle_w / 2);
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
            game.movePaddle(game.paddle_x + dir * paddle_speed * dt);

        const prev_state = game.state;
        game.update(dt);
        if (prev_state != .game_over and game.state == .game_over) try end_sound.play();
        try draw(renderer, &game);
        sdl.timer.delay(4); // don't spin the CPU at 100%
    }
}
