
const std = @import("std");
const WebSocket = @import("websocket.zig").WebSocket;
const subscriptions = @import("subscriptions.zig");

pub const KrakenClient = struct {
    allocator: std.mem.Allocator,
    websocket: WebSocket,

    pub fn init(allocator: std.mem.Allocator) KrakenClient {
        return .{
            .allocator = allocator,
            .websocket = WebSocket.init(allocator),
        };
    }

    pub fn connect(self: *KrakenClient) !void {
        std.debug.print("Connecting to Kraken WebSocket v2...\n", .{});

        try self.websocket.connect();

        std.debug.print("Connection initiated.\n", .{});
        subscriptions.printSubscriptions();
    }

    pub fn run(self: *KrakenClient) !void {
        while (true) {
            try self.websocket.service(1000);
        }
    }

    pub fn deinit(self: *KrakenClient) void {
        self.websocket.deinit();
    }
};
