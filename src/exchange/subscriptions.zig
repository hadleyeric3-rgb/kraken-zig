
const std = @import("std");

pub const ticker_subscription =
    \\{"method":"subscribe","params":{"channel":"ticker","symbol":["BTC/USD"],"snapshot":true},"req_id":1}
;

pub const ohlc_subscription =
    \\{"method":"subscribe","params":{"channel":"ohlc","symbol":["BTC/USD"],"interval":1,"snapshot":true},"req_id":2}
;

pub const orderbook_subscription =
    \\{"method":"subscribe","params":{"channel":"book","symbol":["BTC/USD"],"depth":10,"snapshot":true},"req_id":3}
;

pub const Subscription = struct {
    channel: []const u8,
    symbol: []const u8,
    interval: u8 = 1,
};

pub fn printSubscriptions() void {
    std.debug.print("Kraken subscriptions configured:\n", .{});
    std.debug.print("Ticker: BTC/USD\n", .{});
    std.debug.print("OHLC: BTC/USD\n", .{});
    std.debug.print("Order book: BTC/USD\n", .{});
}
