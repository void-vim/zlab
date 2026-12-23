const sdl = @import("sdl3");

pub const Sound = struct {
    stream: sdl.audio.Stream,
    wav: sdl.audio.Wav,

    pub fn load(path: [:0]const u8) !Sound {
        const wav = try sdl.audio.Wav.load(path);
        errdefer wav.deinit();

        const stream = try sdl.audio.Stream.openDevice(.default_playback, wav.spec, null, null);
        errdefer stream.deinit();

        // The device starts paused.
        try stream.play();

        return .{ .stream = stream, .wav = wav };
    }

    pub fn deinit(self: Sound) void {
        self.stream.deinit();
        self.wav.deinit();
    }

    pub fn play(self: Sound) !void {
        try self.stream.clear(); // restart if it's already playing
        try self.stream.put(self.wav.data);
        try self.stream.flush();
    }
};
