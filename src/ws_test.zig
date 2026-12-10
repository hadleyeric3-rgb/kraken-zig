const std = @import("std");

fn sendTextFrame(
    tls: anytype,
    tcp_writer: anytype,
    io: anytype,
    payload: []const u8,
) !void {
    if (payload.len > 125) return error.FrameTooLarge;

    var mask: [4]u8 = undefined;
    try io.randomSecure(&mask);

    var frame: [131]u8 = undefined;
    frame[0] = 0x81; // FIN + text
    frame[1] = 0x80 | @as(u8, @intCast(payload.len));

    @memcpy(frame[2..6], &mask);

    for (payload, 0..) |byte, i| {
        frame[6 + i] = byte ^ mask[i % 4];
    }

    const frame_len = 6 + payload.len;

    try tls.writer.writeAll(frame[0..frame_len]);
    try tls.writer.flush();
    try tcp_writer.flush();
}


fn sendControlFrame(
    tls: anytype,
    tcp_writer: anytype,
    io: anytype,
    opcode: u8,
    payload: []const u8,
) !void {
    if (payload.len > 125) return error.ControlFrameTooLarge;

    var mask: [4]u8 = undefined;
    try io.randomSecure(&mask);

    var frame: [131]u8 = undefined;
    frame[0] = 0x80 | opcode;
    frame[1] = 0x80 | @as(u8, @intCast(payload.len));
    @memcpy(frame[2..6], &mask);

    for (payload, 0..) |byte, i| {
        frame[6 + i] = byte ^ mask[i % 4];
    }

    const frame_len = 6 + payload.len;
    try tls.writer.writeAll(frame[0..frame_len]);
    try tls.writer.flush();
    try tcp_writer.flush();
}

fn readServerFrame(gpa: std.mem.Allocator, tls: anytype, tcp_writer: anytype, io: anytype) !void {
    const first = try tls.reader.takeByte();
    const second = try tls.reader.takeByte();

    if ((first & 0x70) != 0) return error.ReservedBitsSet;
    if ((second & 0x80) != 0) return error.ServerFrameMasked;

    const fin = (first & 0x80) != 0;
    const opcode = first & 0x0f;
    const masked = false;

    if (opcode != 0 and opcode != 1 and opcode != 2 and
        opcode != 8 and opcode != 9 and opcode != 10)
        return error.InvalidOpcode;

    const is_control = opcode >= 8;
    if (is_control and !fin) return error.FragmentedControlFrame;

    var payload_len: u64 = second & 0x7f;

    if (payload_len == 126) {
        const a = try tls.reader.takeByte();
        const b = try tls.reader.takeByte();
        payload_len = (@as(u64, a) << 8) | b;
    } else if (payload_len == 127) {
        payload_len = 0;
        for (0..8) |i| {
            const byte = try tls.reader.takeByte();
            if (i == 0 and (byte & 0x80) != 0)
                return error.InvalidFrameLength;
            payload_len = (payload_len << 8) | @as(u64, byte);
        }
        if (payload_len < 65536) return error.NonMinimalFrameLength;
    }

    if (payload_len > 1024 * 1024) return error.FrameTooLarge;
    if (is_control and payload_len > 125)
        return error.ControlFrameTooLarge;
    if (opcode == 8 and payload_len == 1)
        return error.InvalidClosePayload;

    var mask: [4]u8 = undefined;
    if (masked) {
        for (&mask) |*byte| {
            byte.* = try tls.reader.takeByte();
        }
    }

    const payload = try gpa.alloc(u8, @intCast(payload_len));
    defer gpa.free(payload);

    for (payload, 0..) |*byte, i| {
        byte.* = try tls.reader.takeByte();
        if (masked) byte.* ^= mask[i % 4];
    }

    std.debug.print("\nSERVER FRAME\n", .{});
    std.debug.print("Opcode: {d}\n", .{opcode});
    std.debug.print("Payload length: {d}\n", .{payload_len});

    if (opcode == 1) {
        std.debug.print("JSON: {s}\n", .{payload});
    } else if (opcode == 8) {
        std.debug.print("Server sent CLOSE; replying and closing.\n", .{});
        try sendControlFrame(tls, tcp_writer, io, 8, payload);
        return error.WebSocketClosed;
    } else if (opcode == 9) {
        std.debug.print("Server sent PING; sending PONG.\n", .{});
        try sendControlFrame(tls, tcp_writer, io, 10, payload);
    } else if (opcode == 10) {
        std.debug.print("Server sent PONG frame.\n", .{});
    } else {
        std.debug.print("Non-text WebSocket frame received.\n", .{});
    }
}

pub fn main() !void {
    const gpa = std.heap.page_allocator;
    const TLS = std.crypto.tls.Client;

    var threaded = std.Io.Threaded.init(gpa, .{});
    defer threaded.deinit();

    const io = threaded.io();
    const now = std.Io.Clock.real.now(io);

    var bundle: std.crypto.Certificate.Bundle = .empty;
    defer bundle.deinit(gpa);

    try bundle.addCertsFromFilePathAbsolute(
        gpa,
        io,
        now,
        "/data/data/com.termux/files/home/kraken-zig/certs/android-ca-bundle.pem",
    );

    const hostname = try std.Io.net.HostName.init("ws.kraken.com");
    const stream = try hostname.connect(io, 443, .{
        .mode = .stream,
    });
    defer stream.close(io);

    var tcp_read_buffer: [TLS.min_buffer_len]u8 = undefined;
    var tcp_write_buffer: [TLS.min_buffer_len]u8 = undefined;

    var tcp_reader = stream.reader(io, &tcp_read_buffer);
    var tcp_writer = stream.writer(io, &tcp_write_buffer);

    var tls_read_buffer: [TLS.min_buffer_len]u8 = undefined;
    var tls_write_buffer: [TLS.min_buffer_len]u8 = undefined;
    var entropy: [TLS.Options.entropy_len]u8 = undefined;
    try io.randomSecure(&entropy);

    var lock: std.Io.RwLock = .init;

    var tls = try TLS.init(
        &tcp_reader.interface,
        &tcp_writer.interface,
        .{
            .host = .{ .explicit = "ws.kraken.com" },
            .ca = .{
                .bundle = .{
                    .gpa = gpa,
                    .io = io,
                    .lock = &lock,
                    .bundle = &bundle,
                },
            },
            .write_buffer = &tls_write_buffer,
            .read_buffer = &tls_read_buffer,
            .entropy = &entropy,
            .realtime_now = now,
        },
    );
    defer tls.end() catch {};

    var nonce: [16]u8 = undefined;
    try io.randomSecure(&nonce);

    var key_buffer: [24]u8 = undefined;
    const key = std.base64.standard.Encoder.encode(
        &key_buffer,
        &nonce,
    );

    const request = try std.fmt.allocPrint(
        gpa,
        "GET /v2 HTTP/1.1\r\n" ++
            "Host: ws.kraken.com\r\n" ++
            "Upgrade: websocket\r\n" ++
            "Connection: Upgrade\r\n" ++
            "Sec-WebSocket-Key: {s}\r\n" ++
            "Sec-WebSocket-Version: 13\r\n" ++
            "User-Agent: kraken-zig/0.1\r\n" ++
            "\r\n",
        .{key},
    );
    defer gpa.free(request);

    std.debug.print("Sending WebSocket upgrade request...\n", .{});

    try tls.writer.writeAll(request);
    try tls.writer.flush();
    try tcp_writer.interface.flush();

    var response: std.ArrayList(u8) = .empty;
    defer response.deinit(gpa);

    while (response.items.len < 8192) {
        const byte = try tls.reader.takeByte();
        try response.append(gpa, byte);

        const n = response.items.len;
        if (n >= 4 and std.mem.eql(
            u8,
            response.items[n - 4 .. n],
            "\r\n\r\n",
        )) break;
    }

    std.debug.print("\n{s}\n", .{response.items});

    if (!std.mem.startsWith(u8, response.items, "HTTP/1.1 101")) {
        return error.WebSocketUpgradeRejected;
    }

    std.debug.print("WEBSOCKET UPGRADE SUCCESSFUL\n", .{});

    const subscription =
        "{\"method\":\"subscribe\",\"params\":{\"channel\":\"ticker\",\"symbol\":[\"BTC/USD\"]}}";

    std.debug.print("Sending BTC/USD ticker subscription...\n", .{});

    try sendTextFrame(
        &tls,
        &tcp_writer.interface,
        io,
        subscription,
    );

    std.debug.print("Subscription frame sent.\n", .{});
    std.debug.print("Waiting for Kraken response...\n", .{});

    while (true) {
        readServerFrame(gpa, &tls, &tcp_writer.interface, io) catch |err| {
            if (err == error.WebSocketClosed) break;
            return err;
        };
    }

    std.debug.print("\nPAPER MODE - MARKET DATA ONLY\n", .{});
}
