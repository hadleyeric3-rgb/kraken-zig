const std = @import("std");

pub fn main() !void {
    const gpa = std.heap.page_allocator;
    const TLS = std.crypto.tls.Client;

    std.debug.print("KRAKEN NATIVE TLS TEST\n", .{});
    std.debug.print("=====================\n", .{});

    // Initialize threaded I/O.
    var threaded = std.Io.Threaded.init(gpa, .{});
    defer threaded.deinit();

    const io = threaded.io();
    const now = std.Io.Clock.real.now(io);

    // Load Android certificate authorities.
    var bundle: std.crypto.Certificate.Bundle = .empty;
    defer bundle.deinit(gpa);

    try bundle.addCertsFromFilePathAbsolute(
        gpa,
        io,
        now,
        "/data/data/com.termux/files/home/kraken-zig/certs/android-ca-bundle.pem",
    );

    std.debug.print(
        "CA certificates loaded: {d}\n",
        .{bundle.map.count()},
    );

    // Resolve Kraken hostname.
    const hostname = try std.Io.net.HostName.init(
        "ws.kraken.com",
    );

    std.debug.print("Connecting to ws.kraken.com:443...\n", .{});

    // Establish TCP connection.
    const stream = try hostname.connect(io, 443, .{ .mode = .stream });
    defer stream.close(io);

    std.debug.print("TCP connection established.\n", .{});

    // TCP buffers.
    var tcp_read_buffer: [TLS.min_buffer_len]u8 = undefined;
    var tcp_write_buffer: [4096]u8 = undefined;

    var tcp_reader = stream.reader(io, &tcp_read_buffer);
    var tcp_writer = stream.writer(io, &tcp_write_buffer);

    // TLS buffers.
    var tls_read_buffer: [TLS.min_buffer_len]u8 = undefined;
    var tls_write_buffer: [TLS.min_buffer_len]u8 = undefined;

    // Cryptographically secure TLS entropy.
    var entropy: [TLS.Options.entropy_len]u8 = undefined;
    try io.randomSecure(&entropy);

    // Protect the certificate bundle.
    var lock: std.Io.RwLock = .init;

    std.debug.print("Starting verified TLS handshake...\n", .{});

    // TLS 1.2 / 1.3 with certificate and hostname verification.
    var tls_client = try TLS.init(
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

    defer tls_client.end() catch {};

    std.debug.print("=====================\n", .{});
    std.debug.print("TLS HANDSHAKE SUCCESS\n", .{});
    std.debug.print("Hostname: ws.kraken.com\n", .{});
    std.debug.print("Certificate verification: enabled\n", .{});
    std.debug.print("Trading mode: PAPER\n", .{});
    std.debug.print("=====================\n", .{});
}
