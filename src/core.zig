pub const Side = enum {
    long,
    short,
};

pub const Action = enum {
    hold,
    buy,
    sell,
    close,
};

pub const Candle = struct {
    timestamp: i64 = 0,
    open: f64 = 0,
    high: f64 = 0,
    low: f64 = 0,
    close: f64 = 0,
    volume: f64 = 0,

    pub fn isValid(self: Candle) bool {
        return self.high >= self.low and
            self.high >= self.open and
            self.high >= self.close and
            self.low <= self.open and
            self.low <= self.close and
            self.volume >= 0;
    }
};

pub const MarketSnapshot = struct {
    pair: []const u8,
    price: f64,
    bid: f64,
    ask: f64,
    volume: f64,
    timestamp: i64,
};

pub const Signal = struct {
    side: Side,
    score: u8,
    entry: f64,
    stop_loss: f64,
    take_profit: f64,
    valid: bool = false,
};

pub const Position = struct {
    side: Side,
    entry_price: f64,
    quantity: f64,
    stop_price: f64,
    target_price: f64,
    leverage: f64,
    open: bool = true,
};

pub const Account = struct {
    equity: f64,
    available_balance: f64,
    daily_pnl: f64,
    open_risk: f64,
};
