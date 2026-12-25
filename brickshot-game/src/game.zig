const std = @import("std");

pub const COLS = 8;
pub const ROWS = 9; // a brick reaching the last row ends the game
pub const CELL: f32 = 64;
pub const GAP: f32 = 2; // empty border inside each cell
pub const WIDTH: f32 = 480;
pub const HEIGHT: f32 = 720;
pub const LEFT: f32 = (WIDTH - COLS * CELL) / 2;
pub const RIGHT: f32 = LEFT + COLS * CELL;
pub const TOP: f32 = 80;
pub const FLOOR: f32 = TOP + ROWS * CELL;

pub const RADIUS: f32 = 7;
pub const PICKUP_HALF: f32 = 14; // half the side of the "+1" square
pub const SPEED: f32 = 720;
pub const STEP: f32 = 1.0 / 480.0;
pub const LAUNCH_GAP: f32 = 0.07;
pub const MIN_ANGLE: f32 = 8.0 * std.math.pi / 180.0;
pub const MAX_BALLS = 512;

pub const Cell = union(enum) {
    empty,
    brick: u32, // hits left
    pickup, // "+1" helper ball
};

pub const Vec = struct { x: f32, y: f32 };
pub const CellPos = struct { col: usize, row: usize };

pub const Ball = struct {
    pos: Vec,
    vel: Vec,
    alive: bool = true,
};

pub const Phase = enum { aiming, firing, over };

pub fn cellCenter(col: usize, row: usize) Vec {
    return .{
        .x = LEFT + (@as(f32, @floatFromInt(col)) + 0.5) * CELL,
        .y = TOP + (@as(f32, @floatFromInt(row)) + 0.5) * CELL,
    };
}

pub fn clampAngle(a: f32) f32 {
    return std.math.clamp(a, MIN_ANGLE, std.math.pi - MIN_ANGLE);
}

/// Angle from `from` towards a point; 90 degrees is straight up.
pub fn angleTo(from: Vec, x: f32, y: f32) f32 {
    const dx = x - from.x;
    const dy = from.y - y;
    // Pointing below the ball snaps to the nearest side.
    if (dy <= 0) return if (dx >= 0) MIN_ANGLE else std.math.pi - MIN_ANGLE;
    return clampAngle(std.math.atan2(dy, dx));
}

pub fn velocity(angle: f32) Vec {
    return .{ .x = @cos(angle) * SPEED, .y = -@sin(angle) * SPEED };
}

pub const Game = struct {
    grid: [ROWS][COLS]Cell,
    balls: [MAX_BALLS]Ball = undefined,
    ball_count: u32 = 1,
    bonus: u32 = 0, // pickups collected this turn
    turn: u32 = 1,
    best: u32 = 1,
    phase: Phase = .aiming,
    launch_x: f32 = WIDTH / 2,
    next_launch_x: ?f32 = null,
    angle: f32 = std.math.pi / 2.0,
    launched: u32 = 0,
    landed: u32 = 0,
    timer: f32 = 0,
    prng: std.Random.DefaultPrng,

    pub fn init(seed: u64) Game {
        var g: Game = .{
            .grid = @splat(@splat(.empty)),
            .prng = .init(seed),
        };
        g.spawnRow();
        return g;
    }

    pub fn restart(g: *Game) void {
        const best = g.best;
        g.* = .init(g.prng.random().int(u64));
        g.best = best;
    }

    pub fn launchPos(g: *const Game) Vec {
        return .{ .x = g.launch_x, .y = FLOOR - RADIUS };
    }

    /// New row at row 1. Numbers are the turn number, or sometimes the previous one.
    pub fn spawnRow(g: *Game) void {
        const r = g.prng.random();
        var cols: [COLS]usize = undefined;
        for (&cols, 0..) |*c, i| c.* = i;
        r.shuffle(usize, &cols);

        // Rows get more crowded as turns go by (never completely full).
        const most: u32 = @min(2 + g.turn / 4, COLS - 1);
        const least: u32 = @min(1 + g.turn / 8, most);
        const n = r.intRangeAtMost(u32, least, most);

        for (cols[0..n]) |c| {
            var value = g.turn;
            if (g.turn > 1 and r.uintLessThan(u32, 100) < 30) value -= 1;
            // After turn 10, some bricks are double strength.
            if (g.turn > 10 and r.uintLessThan(u32, 100) < 12) value = g.turn * 2;
            g.grid[1][c] = .{ .brick = value };
        }
        g.grid[1][cols[n]] = .pickup;
    }

    pub fn fire(g: *Game) void {
        if (g.phase != .aiming) return;
        g.phase = .firing;
        g.launched = 0;
        g.landed = 0;
        g.bonus = 0;
        g.timer = 0;
        g.next_launch_x = null;
    }

    /// Advance the shot by one fixed step.
    pub fn update(g: *Game) void {
        if (g.phase != .firing) return;

        g.timer -= STEP;
        if (g.launched < g.ball_count and g.timer <= 0) {
            g.balls[g.launched] = .{ .pos = g.launchPos(), .vel = velocity(g.angle) };
            g.launched += 1;
            g.timer = LAUNCH_GAP;
        }

        for (g.balls[0..g.launched]) |*b| {
            if (!b.alive) continue;
            if (moveBall(&g.grid, b)) |hit| {
                const cell = &g.grid[hit.row][hit.col];
                if (cell.brick > 1) cell.brick -= 1 else cell.* = .empty;
            }
            g.collectPickups(b.pos);
            if (b.vel.y > 0 and b.pos.y >= FLOOR - RADIUS) {
                b.alive = false;
                g.landed += 1;
                // The first ball down decides where you shoot from next.
                if (g.next_launch_x == null) g.next_launch_x = b.pos.x;
            }
        }

        if (g.landed == g.ball_count) g.endTurn();
    }

    fn collectPickups(g: *Game, pos: Vec) void {
        for (&g.grid, 0..) |*row, y| {
            for (row, 0..) |*cell, x| {
                if (cell.* != .pickup) continue;
                const c = cellCenter(x, y);
                const dx = pos.x - c.x;
                const dy = pos.y - c.y;
                const reach = RADIUS + PICKUP_HALF;
                if (@abs(dx) <= reach and @abs(dy) <= reach) {
                    cell.* = .empty;
                    g.bonus += 1;
                }
            }
        }
    }

    pub fn endTurn(g: *Game) void {
        g.launch_x = g.next_launch_x orelse g.launch_x;
        g.ball_count = @min(g.ball_count + g.bonus, MAX_BALLS);
        g.bonus = 0;
        g.turn += 1;

        // Everything moves down one row.
        var y: usize = ROWS - 1;
        while (y > 0) : (y -= 1) g.grid[y] = g.grid[y - 1];
        g.grid[0] = @splat(.empty);

        var dead = false;
        for (&g.grid[ROWS - 1]) |*cell| switch (cell.*) {
            .brick => dead = true,
            .pickup => cell.* = .empty, // missed it
            .empty => {},
        };

        if (dead) {
            g.phase = .over;
            return;
        }
        g.best = @max(g.best, g.ball_count);
        g.spawnRow();
        g.phase = .aiming;
    }

    pub const Laser = struct {
        points: [3]Vec,
        len: usize,
        /// Index of the point where a brick is hit, if the first bounce is a brick.
        brick_at: ?usize,
    };

    /// The aiming laser follows only one bounce (wall or brick), then shows a
    /// short piece of the reflection.
    pub fn laser(g: *const Game) Laser {
        var b: Ball = .{ .pos = g.launchPos(), .vel = velocity(g.angle) };
        var out: Laser = .{ .points = @splat(b.pos), .len = 1, .brick_at = null };
        var tail: ?f32 = null; // distance left after the bounce
        var i: usize = 0;
        while (i < 4000) : (i += 1) {
            const before = b.vel;
            const hit = moveBall(&g.grid, &b);
            const bounced = before.x != b.vel.x or before.y != b.vel.y;
            if (tail) |*left| {
                left.* -= SPEED * STEP;
                if (left.* <= 0 or bounced) break;
            } else if (bounced) {
                if (hit != null) out.brick_at = out.len;
                out.points[out.len] = b.pos;
                out.len += 1;
                tail = 90;
            }
            if (b.vel.y > 0 and b.pos.y >= FLOOR - RADIUS) break;
        }
        out.points[out.len] = b.pos;
        out.len += 1;
        return out;
    }
};

/// Move one ball and bounce it. Returns the brick it hit, if any.
/// The laser and the real shot both use this, so they always agree.
pub fn moveBall(grid: *const [ROWS][COLS]Cell, b: *Ball) ?CellPos {
    b.pos.x += b.vel.x * STEP;
    b.pos.y += b.vel.y * STEP;

    if (b.pos.x < LEFT + RADIUS) {
        b.pos.x = LEFT + RADIUS;
        b.vel.x = @abs(b.vel.x);
    } else if (b.pos.x > RIGHT - RADIUS) {
        b.pos.x = RIGHT - RADIUS;
        b.vel.x = -@abs(b.vel.x);
    }
    if (b.pos.y < TOP + RADIUS) {
        b.pos.y = TOP + RADIUS;
        b.vel.y = @abs(b.vel.y);
    }

    // Find the closest overlapping brick.
    var best_d2: f32 = RADIUS * RADIUS;
    var hit: ?CellPos = null;
    var normal: Vec = .{ .x = 0, .y = 0 };
    for (grid, 0..) |row, y| {
        for (row, 0..) |cell, x| {
            if (cell != .brick) continue;
            const c = cellCenter(x, y);
            const half = CELL / 2 - GAP;
            const nx = b.pos.x - std.math.clamp(b.pos.x, c.x - half, c.x + half);
            const ny = b.pos.y - std.math.clamp(b.pos.y, c.y - half, c.y + half);
            const d2 = nx * nx + ny * ny;
            if (d2 < best_d2) {
                best_d2 = d2;
                hit = .{ .col = x, .row = y };
                normal = .{ .x = nx, .y = ny };
            }
        }
    }

    if (hit == null) return null;
    const len = @sqrt(best_d2);
    if (len == 0) {
        b.vel.y = -b.vel.y;
        return hit;
    }
    const nx = normal.x / len;
    const ny = normal.y / len;
    const dot = b.vel.x * nx + b.vel.y * ny;
    if (dot >= 0) return null; // already moving away
    b.vel.x -= 2 * dot * nx;
    b.vel.y -= 2 * dot * ny;
    b.pos.x += nx * (RADIUS - len);
    b.pos.y += ny * (RADIUS - len);

    // Stop a ball from bouncing sideways forever.
    const min_vy = SPEED * 0.12;
    if (@abs(b.vel.y) < min_vy) {
        b.vel.y = if (b.vel.y < 0) -min_vy else min_vy;
        const vx = @sqrt(SPEED * SPEED - min_vy * min_vy);
        b.vel.x = if (b.vel.x < 0) -vx else vx;
    }
    return hit;
}

fn playTurn(g: *Game) !void {
    g.fire();
    var steps: usize = 0;
    while (g.phase == .firing) : (steps += 1) {
        try std.testing.expect(steps < 4_000_000);
        g.update();
    }
}

test "first turn uses number 1 and has one helper ball" {
    const g = Game.init(1);
    var pickups: u32 = 0;
    for (g.grid[1]) |cell| switch (cell) {
        .brick => |v| try std.testing.expectEqual(1, v),
        .pickup => pickups += 1,
        .empty => {},
    };
    try std.testing.expectEqual(1, pickups);
    try std.testing.expectEqual(1, g.ball_count);
}

test "helper ball adds one ball next turn" {
    var g = Game.init(1);
    g.grid = @splat(@splat(.empty));
    g.grid[4][3] = .pickup;
    try playTurn(&g);
    try std.testing.expectEqual(2, g.ball_count);
    try std.testing.expectEqual(2, g.turn);
}

test "brick reaching the bottom ends the game" {
    var g = Game.init(1);
    g.grid = @splat(@splat(.empty));
    g.grid[ROWS - 2][0] = .{ .brick = 99 };
    g.endTurn();
    try std.testing.expectEqual(Phase.over, g.phase);
}

test "every shot finishes" {
    var seed: u64 = 0;
    while (seed < 40) : (seed += 1) {
        var g = Game.init(seed);
        const r = g.prng.random();
        while (g.phase != .over and g.turn < 60) {
            g.angle = clampAngle(r.float(f32) * std.math.pi);
            try playTurn(&g);
        }
    }
}

test "laser stops shortly after one bounce" {
    var g = Game.init(1);
    g.grid = @splat(@splat(.empty));
    g.launch_x = LEFT + 100;
    g.angle = std.math.pi - 1.0; // towards the left wall
    const l = g.laser();
    try std.testing.expectEqual(3, l.len);
    const end = l.points[2];
    const wall = l.points[1];
    try std.testing.expect(std.math.hypot(end.x - wall.x, end.y - wall.y) <= 91);
}
