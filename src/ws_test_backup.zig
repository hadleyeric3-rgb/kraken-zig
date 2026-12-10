const std = @import("std");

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
    var tcp_write_buffer: [4096]u8 = undefined;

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

    // Generate the 16-byte WebSocket nonce and Base64 encode it.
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

    std.debug.print("HTTP request created: {d} bytes\\n", .{request.len});

    tls.writer.writeAll(request) catch |err| {
        std.debug.print("TLS WRITE FAILED: {s}\\n", .{@errorName(err)});
        return err;
    };
    std.debug.print("TLS WRITE OK\\n", .{});

    tls.writer.flush() catch |err| {
        std.debug.print("TLS FLUSH FAILED: {s}\\n", .{@errorName(err)});
        return err;
    };
    std.debug.print("TLS FLUSH OK\\n", .{});

    std.debug.print("WebSocket upgrade request sent.\n", .{});

    // Read the HTTP response header, one byte at a time.
    var response: std.ArrayList(u8) = .empty;
    defer response.deinit(gpa);

    while (response.items.len < 8192) {
        const byte = try tls.reader.takeByte();
        try response.append(gpa, byte);

        const n = response.items.len;
        if (n >= 4 and
            std.mem.eql(u8, response.items[n - 4 .. n], "\r\n\r\n"))
        {
            break;
        }
    }

    std.debug.print("\n{s}\n", .{response.items});

    if (!std.mem.startsWith(
        u8,
        response.items,
        "HTTP/1.1 101",
    )) {
        return error.WebSocketUpgradeRejected;
    }

    std.debug.print("============================\n", .{});
    std.debug.print("KRAKEN WEBSOCKET UPGRADE OK\n", .{});
    std.debug.print("Endpoint: wss://ws.kraken.com/v2\n", .{});
    std.debug.print("TLS verification: enabled\n", .{});
    std.debug.print("Trading mode: PAPER\n", .{});
    std.debug.print("============================\n", .{});
}
