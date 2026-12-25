const std = @import("std");
const builtin = @import("builtin");
const sdl = @import("sdl.zig");
const game = @import("game.zig");

const is_android = builtin.abi.isAndroid();

// Touch screens have no F key or right click, so Android gets a button.
const fast_button: sdl.FRect = .{ .x = 180, .y = 686, .w = 120, .h = 30 };

fn inside(r: sdl.FRect, x: f32, y: f32) bool {
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h;
}

const Color = struct { u8, u8, u8 };

// Gruvbox dark
const bg: Color = .{ 0x28, 0x28, 0x28 };
const bg0_hard: Color = .{ 0x1d, 0x20, 0x21 };
const bg1: Color = .{ 0x3c, 0x38, 0x36 };
const fg: Color = .{ 0xeb, 0xdb, 0xb2 };
const gray: Color = .{ 0x92, 0x83, 0x74 };
const red: Color = .{ 0xfb, 0x49, 0x34 };
const green: Color = .{ 0xb8, 0xbb, 0x26 };
const yellow: Color = .{ 0xfa, 0xbd, 0x2f };
const blue: Color = .{ 0x83, 0xa5, 0x98 };
const purple: Color = .{ 0xd3, 0x86, 0x9b };
const aqua: Color = .{ 0x8e, 0xc0, 0x7c };
const orange: Color = .{ 0xfe, 0x80, 0x19 };

const SLIDE_TIME: f32 = 0.18;
const BALL_HALF: f32 = game.RADIUS - 1; // half the side of the square ball

const App = struct {
    g: game.Game,
    slide: f32 = 0, // time left in the "bricks move down" animation
    turn_left: bool = false,
    turn_right: bool = false,
    fast_key: bool = false,
    fast_mouse: bool = false,
    fast_touch: bool = false, // toggled by the on-screen button
    quit: bool = false,

    fn confirm(app: *App) void {
        switch (app.g.phase) {
            .aiming => if (app.slide <= 0) app.g.fire(),
            .over => app.g.restart(),
            .firing => {},
        }
    }

    fn handle(app: *App, e: *const sdl.Event) void {
        switch (e.type) {
            sdl.EVENT_QUIT => app.quit = true,
            sdl.EVENT_MOUSE_MOTION => app.aim(e.motion.x, e.motion.y),
            sdl.EVENT_MOUSE_BUTTON_DOWN => {
                if (e.button.button == sdl.BUTTON_LEFT) app.aim(e.button.x, e.button.y);
                if (e.button.button == sdl.BUTTON_RIGHT) app.fast_mouse = true;
            },
            sdl.EVENT_MOUSE_BUTTON_UP => {
                if (e.button.button == sdl.BUTTON_LEFT) {
                    if (is_android and app.g.phase == .firing and inside(fast_button, e.button.x, e.button.y)) {
                        app.fast_touch = !app.fast_touch;
                    }
                    app.aim(e.button.x, e.button.y);
                    app.confirm();
                }
                if (e.button.button == sdl.BUTTON_RIGHT) app.fast_mouse = false;
            },
            sdl.EVENT_KEY_DOWN, sdl.EVENT_KEY_UP => {
                const down = e.key.down;
                switch (e.key.scancode) {
                    sdl.SCANCODE_LEFT, sdl.SCANCODE_A => app.turn_left = down,
                    sdl.SCANCODE_RIGHT, sdl.SCANCODE_D => app.turn_right = down,
                    sdl.SCANCODE_F => app.fast_key = down,
                    sdl.SCANCODE_SPACE, sdl.SCANCODE_RETURN => if (down and !e.key.repeat) app.confirm(),
                    sdl.SCANCODE_R => if (down and !e.key.repeat) app.g.restart(),
                    sdl.SCANCODE_ESCAPE, sdl.SCANCODE_AC_BACK => if (down) {
                        app.quit = true;
                    },
                    else => {},
                }
            },
            else => {},
        }
    }

    fn aim(app: *App, x: f32, y: f32) void {
        if (app.g.phase == .aiming) app.g.angle = game.angleTo(app.g.launchPos(), x, y);
    }

    fn step(app: *App) void {
        const g = &app.g;
        app.slide = @max(0, app.slide - game.STEP);
        if (g.phase == .aiming) {
            var dir: f32 = 0;
            if (app.turn_left) dir += 1;
            if (app.turn_right) dir -= 1;
            g.angle = game.clampAngle(g.angle + dir * game.STEP);
        }
        const turn = g.turn;
        g.update();
        if (g.turn != turn) {
            app.slide = SLIDE_TIME;
            app.fast_touch = false;
        }
    }
};

fn setColor(r: *sdl.Renderer, c: Color) void {
    _ = sdl.SDL_SetRenderDrawColor(r, c[0], c[1], c[2], 255);
}

fn rect(r: *sdl.Renderer, x: f32, y: f32, w: f32, h: f32, c: Color) void {
    setColor(r, c);
    _ = sdl.SDL_RenderFillRect(r, &.{ .x = x, .y = y, .w = w, .h = h });
}

/// A square centred on p: used for the balls, pickups and laser.
fn square(r: *sdl.Renderer, p: game.Vec, half: f32, c: Color) void {
    rect(r, @round(p.x - half), @round(p.y - half), half * 2, half * 2, c);
}

/// SDL's built-in 8x8 font, scaled up and centred on (cx, cy).
fn text(r: *sdl.Renderer, cx: f32, cy: f32, scale: f32, c: Color, comptime fmt: []const u8, args: anytype) void {
    var buf: [64]u8 = undefined;
    const s = std.fmt.bufPrintSentinel(&buf, fmt, args, 0) catch return;
    const w = @as(f32, @floatFromInt(s.len)) * 8 * scale;
    setColor(r, c);
    _ = sdl.SDL_SetRenderScale(r, scale, scale);
    _ = sdl.SDL_RenderDebugText(r, @round(cx - w / 2) / scale, @round(cy - 4 * scale) / scale, s.ptr);
    _ = sdl.SDL_SetRenderScale(r, 1, 1);
}

fn brickColor(value: u32, turn: u32) Color {
    if (value > turn) return purple; // double-strength brick
    const ratio = @as(f32, @floatFromInt(value)) / @as(f32, @floatFromInt(turn));
    if (ratio > 0.8) return red;
    if (ratio > 0.6) return orange;
    if (ratio > 0.4) return yellow;
    if (ratio > 0.2) return green;
    return aqua;
}

fn drawLaser(r: *sdl.Renderer, g: *const game.Game) void {
    const l = g.laser();
    const last_solid = l.brick_at orelse l.len - 1;
    var travelled: f32 = 0;
    for (0..l.len - 1) |seg| {
        const a = l.points[seg];
        const b = l.points[seg + 1];
        const len = std.math.hypot(b.x - a.x, b.y - a.y);
        if (len < 1) continue;
        const size: f32 = if (seg < last_solid) 2 else 1;
        var d: f32 = 14 - @mod(travelled, 14);
        while (d < len) : (d += 14) {
            const t = d / len;
            square(r, .{ .x = a.x + (b.x - a.x) * t, .y = a.y + (b.y - a.y) * t }, size, red);
        }
        travelled += len;
    }
    // Ghost ball where the first brick gets hit.
    if (l.brick_at) |i| {
        square(r, l.points[i], BALL_HALF, fg);
        square(r, l.points[i], BALL_HALF - 2, bg0_hard);
    }
}

fn draw(r: *sdl.Renderer, app: *const App) void {
    const g = &app.g;
    setColor(r, bg);
    _ = sdl.SDL_RenderClear(r);
    rect(r, game.LEFT, game.TOP, game.RIGHT - game.LEFT, game.FLOOR - game.TOP, bg0_hard);
    rect(r, game.LEFT, game.FLOOR, game.RIGHT - game.LEFT, 3, bg1);

    text(r, 140, 28, 1, gray, "LEVEL", .{});
    text(r, 140, 52, 3, green, "{d}", .{g.ball_count});
    text(r, 340, 28, 1, gray, "BEST", .{});
    text(r, 340, 52, 3, yellow, "{d}", .{g.best});

    const offset = -game.CELL * app.slide / SLIDE_TIME;
    const half = game.CELL / 2 - game.GAP;
    for (g.grid, 0..) |row, y| {
        for (row, 0..) |cell, x| {
            var c = game.cellCenter(x, y);
            c.y += offset;
            switch (cell) {
                .empty => {},
                .brick => |v| {
                    // Light frame: one more shot and this brick wins.
                    if (y == game.ROWS - 2) rect(r, c.x - half - 2, c.y - half - 2, half * 2 + 4, half * 2 + 4, fg);
                    rect(r, c.x - half, c.y - half, half * 2, half * 2, brickColor(v, g.turn));
                    text(r, c.x, c.y, 2, bg0_hard, "{d}", .{v});
                },
                .pickup => {
                    square(r, c, game.PICKUP_HALF, aqua);
                    square(r, c, game.PICKUP_HALF - 3, bg0_hard);
                    text(r, c.x, c.y, 1, aqua, "+1", .{});
                },
            }
        }
    }

    switch (g.phase) {
        .aiming => {
            if (app.slide <= 0) drawLaser(r, g);
            square(r, g.launchPos(), BALL_HALF, fg);
            text(r, g.launch_x, game.FLOOR + 18, 1, fg, "x{d}", .{g.ball_count});
            const hint = if (is_android) "DRAG to aim, LIFT to shoot" else "MOUSE / ARROWS aim   CLICK / SPACE shoot";
            text(r, 240, 696, 1, gray, "{s}", .{hint});
        },
        .firing => {
            for (g.balls[0..g.launched]) |b| {
                if (b.alive) square(r, b.pos, BALL_HALF, fg);
            }
            const waiting = g.ball_count - g.launched;
            if (waiting > 0) {
                square(r, g.launchPos(), BALL_HALF, fg);
                text(r, g.launch_x, game.FLOOR + 18, 1, fg, "x{d}", .{waiting});
            }
            if (g.next_launch_x) |x| square(r, .{ .x = x, .y = game.FLOOR - game.RADIUS }, BALL_HALF, blue);
            if (g.bonus > 0) text(r, 240, 672, 2, aqua, "+{d} BALL", .{g.bonus});
            if (is_android) {
                const b = fast_button;
                rect(r, b.x, b.y, b.w, b.h, if (app.fast_touch) yellow else bg1);
                text(r, 240, b.y + b.h / 2, 2, if (app.fast_touch) bg0_hard else fg, "FAST", .{});
            } else {
                text(r, 240, 696, 1, gray, "hold F / RIGHT CLICK to speed up", .{});
            }
        },
        .over => {
            rect(r, 60, 270, 360, 170, red);
            rect(r, 64, 274, 352, 162, bg);
            text(r, 240, 310, 4, red, "GAME OVER", .{});
            text(r, 240, 360, 2, fg, "level {d}", .{g.ball_count});
            const again = if (is_android) "TAP to try again" else "CLICK / SPACE to try again";
            text(r, 240, 405, 1, gray, "{s}", .{again});
        },
    }
}

pub fn main() !void {
    try run();
}

/// Shared by desktop (`main`) and Android (`SDL_main` in android.zig).
pub fn run() !void {
    if (is_android) {
        _ = sdl.SDL_SetHint("SDL_ORIENTATIONS", "Portrait");
        _ = sdl.SDL_SetHint("SDL_ANDROID_TRAP_BACK_BUTTON", "1");
    }
    if (!sdl.SDL_Init(sdl.INIT_VIDEO)) return fail("SDL_Init");
    defer sdl.SDL_Quit();

    var window: ?*sdl.Window = null;
    var renderer: ?*sdl.Renderer = null;
    if (!sdl.SDL_CreateWindowAndRenderer("Brick Shot", game.WIDTH, game.HEIGHT, if (is_android) sdl.WINDOW_FULLSCREEN else sdl.WINDOW_RESIZABLE, &window, &renderer))
        return fail("SDL_CreateWindowAndRenderer");
    defer sdl.SDL_DestroyWindow(window.?);
    const r = renderer.?;
    defer sdl.SDL_DestroyRenderer(r);

    _ = sdl.SDL_SetRenderLogicalPresentation(r, game.WIDTH, game.HEIGHT, sdl.PRESENTATION_LETTERBOX);
    _ = sdl.SDL_SetRenderVSync(r, 1);

    var app: App = .{ .g = .init(sdl.SDL_GetPerformanceCounter()) };

    const freq: f32 = @floatFromInt(sdl.SDL_GetPerformanceFrequency());
    var last = sdl.SDL_GetPerformanceCounter();
    var acc: f32 = 0;

    while (!app.quit) {
        var e: sdl.Event = undefined;
        while (sdl.SDL_PollEvent(&e)) {
            _ = sdl.SDL_ConvertEventToRenderCoordinates(r, &e);
            app.handle(&e);
        }

        const now = sdl.SDL_GetPerformanceCounter();
        acc += @min(0.05, @as(f32, @floatFromInt(now - last)) / freq);
        last = now;

        const fast = (app.fast_key or app.fast_mouse or app.fast_touch) and app.g.phase == .firing;
        while (acc >= game.STEP) : (acc -= game.STEP) {
            app.step();
            if (fast) {
                app.step();
                app.step();
            }
        }

        draw(r, &app);
        _ = sdl.SDL_RenderPresent(r);
        sdl.SDL_Delay(1);
    }
}

fn fail(what: [:0]const u8) error{Sdl} {
    sdl.SDL_Log("%s: %s", what.ptr, sdl.SDL_GetError());
    return error.Sdl;
}
