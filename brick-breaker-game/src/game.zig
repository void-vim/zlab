const std = @import("std");
const sdl = @import("sdl3");

const config = @import("config.zig");
const color = @import("color.zig");

pub const State = enum { ready, playing, paused, game_over };
const Pattern = enum { full, checker, stripes, pyramid, funnel, diamond, frame };

fn hasBrick(pattern: Pattern, row: usize, col: usize) bool {
    // Distance from the nearest side, and from the top or bottom.
    const x = @min(col, config.cols - 1 - col);
    const y = @min(row, config.rows - 1 - row);
    return switch (pattern) {
        .full => true,
        .checker => (row + col) % 2 == 0,
        .stripes => x % 2 == 0,
        .pyramid => x + row >= 4,
        .funnel => x + 1 >= row,
        .diamond => x + y >= 3,
        .frame => x == 0 or y == 0 or (x >= 3 and y == 2),
    };
}

pub const Game = struct {
    paddle_x: f32 = (config.screen_w - config.paddle_w) / 2,
    ball: sdl.FRect = .{ .x = 0, .y = 0, .w = config.ball_size, .h = config.ball_size },
    vx: f32 = 0,
    vy: f32 = 0,
    speed: f32 = config.start_speed,
    bricks: [config.rows][config.cols]bool = @splat(@splat(true)),
    remaining: u32 = config.rows * config.cols,
    score: u32 = 0,
    lives: u32 = 3,
    level: u32 = 1,
    state: State = .ready,
    breaker: bool = false,
    pattern: ?Pattern = null,

    pub fn init() Game {
        var game: Game = .{};
        game.arrange();
        return game;
    }

    fn arrange(self: *Game) void {
        var prng = std.Random.DefaultPrng.init(sdl.timer.performanceCounter());
        const random = prng.random();

        var next = random.enumValue(Pattern);
        while (next == self.pattern) next = random.enumValue(Pattern);
        self.pattern = next;

        self.remaining = 0;
        for (0..config.rows) |row| {
            for (0..config.cols) |col| {
                self.bricks[row][col] = hasBrick(next, row, col);
                if (self.bricks[row][col]) self.remaining += 1;
            }
        }
    }
    pub fn launch(self: *Game) void {
        if (self.state != .ready) return;
        self.vx = self.speed * 0.5;
        self.vy = -self.speed * 0.866;
        self.state = .playing;
    }

    fn stickBallToPaddle(self: *Game) void {
        self.ball.x = self.paddle_x + (config.paddle_w - config.ball_size) / 2;
        self.ball.y = config.paddle_y - config.ball_size;
    }

    pub fn movePaddle(self: *Game, x: f32) void {
        self.paddle_x = std.math.clamp(x, 0, config.screen_w - config.paddle_w);
    }

    pub fn update(self: *Game, dt: f32) void {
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
            if (self.ball.y > config.screen_h) return self.loseLife();
        }
    }

    fn bounceWalls(self: *Game) void {
        if (self.ball.x < 0) {
            self.ball.x = 0;
            self.vx = @abs(self.vx);
        } else if (self.ball.x + config.ball_size > config.screen_w) {
            self.ball.x = config.screen_w - config.ball_size;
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
        const ball_center = self.ball.x + config.ball_size / 2.0;
        const paddle_center = self.paddle_x + config.paddle_w / 2.0;
        const offset = std.math.clamp((ball_center - paddle_center) / (config.paddle_w / 2.0), -1, 1);
        const angle = offset * std.math.degreesToRadians(60.0);

        self.vx = self.speed * @sin(angle);
        self.vy = -self.speed * @cos(angle);
        self.ball.y = config.paddle_y - config.ball_size;
    }

    /// Removes the first brick touching the ball. Returns true if there was one.
    pub fn hitBrick(self: *Game) bool {
        for (0..config.rows) |row| {
            for (0..config.cols) |col| {
                if (!self.bricks[row][col]) continue;
                const rect = brickRect(row, col);
                if (!overlaps(self.ball, rect)) continue;

                self.bricks[row][col] = false;
                self.remaining -= 1;
                self.score += @intCast((config.rows - row) * 10);
                self.speedUp(1.01);
                self.breaker = true;
                return true;
            }
        }
        return false;
    }

    fn speedUp(self: *Game, factor: f32) void {
        const new_speed = @min(self.speed * factor, config.max_speed);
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
        self.arrange();
        self.speed = @min(config.start_speed + 40.0 * @as(f32, @floatFromInt(self.level - 1)), config.max_speed);
        self.state = .ready;
    }
};

pub fn paddleRect(x: f32) sdl.FRect {
    return .{ .x = x, .y = config.paddle_y, .w = config.paddle_w, .h = config.paddle_h };
}

pub fn brickRect(row: usize, col: usize) sdl.FRect {
    return .{
        .x = @floatFromInt(config.bricks_left + col * (config.brick_w + config.brick_gap)),
        .y = @floatFromInt(config.bricks_top + row * (config.brick_h + config.brick_gap)),
        .w = config.brick_w,
        .h = config.brick_h,
    };
}

pub fn overlaps(a: sdl.FRect, b: sdl.FRect) bool {
    return a.x < b.x + b.w and a.x + a.w > b.x and
        a.y < b.y + b.h and a.y + a.h > b.y;
}

pub fn text(renderer: sdl.Renderer, x: f32, y: f32, str: [:0]const u8) !void {
    // The built-in debug font is 8x8, so draw it at double size.
    try renderer.setScale(2, 2);
    try renderer.debugText(x / 2, y / 2, str);
    try renderer.setScale(1, 1);
}

pub fn centeredText(renderer: sdl.Renderer, y: f32, str: [:0]const u8) !void {
    const width: f32 = @floatFromInt(str.len * 16);
    try text(renderer, (config.screen_w - width) / 2, y, str);
}

pub fn draw(renderer: sdl.Renderer, game: *const Game) !void {
    // One per brick row, top to bottom.
    const colors = [config.rows]sdl.Color{
        color.gruvbox.red,   color.gruvbox.orange, color.gruvbox.yellow,
        color.gruvbox.green, color.gruvbox.blue,   color.gruvbox.purple,
    };

    // Background
    try renderer.setDrawColor(color.gruvbox.bg);
    try renderer.clear();

    // Bricks
    for (0..config.rows) |row| {
        try renderer.setDrawColor(colors[row]);
        for (0..config.cols) |col| {
            if (game.bricks[row][col]) try renderer.fillRect(brickRect(row, col));
        }
    }

    // Paddle
    try renderer.setDrawColor(color.gruvbox.aqua);
    try renderer.fillRect(paddleRect(game.paddle_x));

    // Ball
    try renderer.setDrawColor(color.gruvbox.fg);
    try renderer.fillRect(game.ball);

    // HUD and messages
    try renderer.setDrawColor(color.gruvbox.fg);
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
