
const std = @import("std");

pub const Ticker = struct {
    symbol: []const u8 = "",
    bid: f64 = 0,
    ask: f64 = 0,
    last: f64 = 0,
    volume: f64 = 0,
    timestamp: i64 = 0,

    pub fn isValid(self: Ticker) bool {
        return self.bid > 0 and
            self.ask > 0 and
            self.last > 0 and
            self.ask >= self.bid;
    }

    pub fn spread(self: Ticker) f64 {
        if (self.bid <= 0) return 0;
        return self.ask - self.bid;
    }

    pub fn midpoint(self: Ticker) f64 {
        return (self.bid + self.ask) / 2.0;
    }
};

pub const MarketData = struct {
    ticker: Ticker = .{},
    updates: u64 = 0,

    pub fn updateTicker(
        self: *MarketData,
        ticker: Ticker,
    ) void {
        if (!ticker.isValid()) return;

        self.ticker = ticker;
        self.updates += 1;
    }

    pub fn print(self: *const MarketData) void {
        std.debug.print(
            "Symbol: {s} Bid: {d:.2} Ask: {d:.2} Last: {d:.2}\n",
            .{
                self.ticker.symbol,
                self.ticker.bid,
                self.ticker.ask,
                self.ticker.last,
            },
        );
    }
};
