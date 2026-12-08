const std = @import("std");
const Io = std.Io;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
}

// To build an **asynchronous TCP server** using Zig's `std.Io` model, you will break the implementation down into three distinct conceptual phases.
// Instead of looking at the whole thing at once, try tackling it piece by piece:
//
// ### Step 1: Set Up the Listener
//
// Your entry point needs to parse a local IP and port, and then bind a network listener to it using the provided `io` context.
//
// * **What to figure out:** Look into how `std.Io.net.IpAddress.parse` works, and how to call `.listen()` on that address passing the `io` parameter.
// * **Goal:** Get your program to successfully bind to `127.0.0.1:8080` and print a startup message.
//
// ### Step 2: Write a Connection Handler Function
//
// Instead of handling client logic inline inside a massive loop, write a separate helper function (e.g., `fn handleClient(io: std.Io, client: ...)!void`) that manages an individual client stream.
//
// * **What to figure out:** Inside this function, you will want to read data from the client stream into a buffer, and then write that data back (echo). Make sure to properly clean up or close the stream using `defer`.
//
// ### Step 3: Spin Up Asynchronous Tasks per Client
//
// This is where the async magic happens. In your main server accept loop, when a client connects, instead of processing them sequentially (which blocks other clients), you want to hand off the client handler to a background task.
//
// * **What to figure out:** Look at how `io.async(...)` or `io.concurrent(...)` can be used to spawn the `handleClient` function in the background for each accepted connection so multiple clients can talk to your server concurrently.
//
// ---
//
// Which of these three steps would you like to start writing code for first?
