const std = @import("std");

pub fn main() !void {
    const gpa = std.heap.page_allocator;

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

    std.debug.print(
        "Certificate bundle loaded successfully.\n",
        .{},
    );

    std.debug.print("Certificate bytes: {d}\n", .{
        bundle.bytes.items.len,
    });

    std.debug.print("Certificate entries: {d}\n", .{
        bundle.map.count(),
    });
}
