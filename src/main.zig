
const std = @import("std");
const core = @import("core.zig");
const KrakenClient = @import("exchange/kraken_client.zig").KrakenClient;

pub fn main() void {
    std.debug.print(
        \\================================
        \\       KRAKEN ZIG ENGINE
        \\================================
        \\Version: 0.1.0
        \\Architecture: ARM64
        \\Trading mode: PAPER
        \\================================
        \\
    , .{});

    const candle = core.Candle{
        .open = 100,
        .high = 105,
        .low = 98,
        .close = 103,
        .volume = 2500,
    };

    if (!candle.isValid()) {
        std.debug.print("Invalid candle data.\n", .{});
        return;
    }

    std.debug.print("Core data model initialized.\n", .{});

    var client = KrakenClient.init(std.heap.page_allocator);
    defer client.deinit();

    client.connect() catch |err| {
        std.debug.print("Kraken connection failed: {s}\n", .{@errorName(err)});
        return;
    };

    std.debug.print("Kraken client initialized.\n", .{});

    client.run() catch |err| {
        std.debug.print("Kraken service error: {s}\n", .{@errorName(err)});
    };
}
