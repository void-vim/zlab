pub const Window = opaque {};
pub const Renderer = opaque {};
pub const FRect = extern struct { x: f32, y: f32, w: f32, h: f32 };

pub const INIT_VIDEO: u32 = 0x20;
pub const WINDOW_FULLSCREEN: u64 = 0x1;
pub const WINDOW_RESIZABLE: u64 = 0x20;
pub const PRESENTATION_LETTERBOX: c_int = 2;

pub const EVENT_QUIT: u32 = 0x100;
pub const EVENT_KEY_DOWN: u32 = 0x300;
pub const EVENT_KEY_UP: u32 = 0x301;
pub const EVENT_MOUSE_MOTION: u32 = 0x400;
pub const EVENT_MOUSE_BUTTON_DOWN: u32 = 0x401;
pub const EVENT_MOUSE_BUTTON_UP: u32 = 0x402;

pub const BUTTON_LEFT: u8 = 1;
pub const BUTTON_RIGHT: u8 = 3;

pub const SCANCODE_A = 4;
pub const SCANCODE_D = 7;
pub const SCANCODE_F = 9;
pub const SCANCODE_R = 21;
pub const SCANCODE_RETURN = 40;
pub const SCANCODE_ESCAPE = 41;
pub const SCANCODE_SPACE = 44;
pub const SCANCODE_RIGHT = 79;
pub const SCANCODE_LEFT = 80;
pub const SCANCODE_AC_BACK = 282; // Android Back button

pub const KeyboardEvent = extern struct {
    type: u32,
    reserved: u32,
    timestamp: u64,
    window_id: u32,
    which: u32,
    scancode: c_int,
    key: u32,
    mod: u16,
    raw: u16,
    down: bool,
    repeat: bool,
};

pub const MouseMotionEvent = extern struct {
    type: u32,
    reserved: u32,
    timestamp: u64,
    window_id: u32,
    which: u32,
    state: u32,
    x: f32,
    y: f32,
    xrel: f32,
    yrel: f32,
};

pub const MouseButtonEvent = extern struct {
    type: u32,
    reserved: u32,
    timestamp: u64,
    window_id: u32,
    which: u32,
    button: u8,
    down: bool,
    clicks: u8,
    padding: u8,
    x: f32,
    y: f32,
};

pub const Event = extern union {
    type: u32,
    key: KeyboardEvent,
    motion: MouseMotionEvent,
    button: MouseButtonEvent,
    padding: [128]u8,
};

pub extern fn SDL_Init(flags: u32) bool;
pub extern fn SDL_Quit() void;
pub extern fn SDL_GetError() [*:0]const u8;
pub extern fn SDL_CreateWindowAndRenderer(title: [*:0]const u8, w: c_int, h: c_int, flags: u64, window: *?*Window, renderer: *?*Renderer) bool;
pub extern fn SDL_DestroyRenderer(r: *Renderer) void;
pub extern fn SDL_DestroyWindow(w: *Window) void;
pub extern fn SDL_SetRenderLogicalPresentation(r: *Renderer, w: c_int, h: c_int, mode: c_int) bool;
pub extern fn SDL_SetRenderVSync(r: *Renderer, vsync: c_int) bool;
pub extern fn SDL_SetRenderScale(r: *Renderer, x: f32, y: f32) bool;
pub extern fn SDL_SetRenderDrawColor(r: *Renderer, red: u8, g: u8, b: u8, a: u8) bool;
pub extern fn SDL_RenderClear(r: *Renderer) bool;
pub extern fn SDL_RenderFillRect(r: *Renderer, rect: *const FRect) bool;
pub extern fn SDL_RenderDebugText(r: *Renderer, x: f32, y: f32, str: [*:0]const u8) bool;
pub extern fn SDL_RenderPresent(r: *Renderer) bool;
pub extern fn SDL_PollEvent(event: *Event) bool;
pub extern fn SDL_ConvertEventToRenderCoordinates(r: *Renderer, event: *Event) bool;
pub extern fn SDL_GetPerformanceCounter() u64;
pub extern fn SDL_GetPerformanceFrequency() u64;
pub extern fn SDL_Delay(ms: u32) void;
pub extern fn SDL_SetHint(name: [*:0]const u8, value: [*:0]const u8) bool;
pub extern fn SDL_Log(fmt: [*:0]const u8, ...) void;
