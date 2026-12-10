
pub const REST_BASE =
    "https://api.kraken.com";

pub const REST_ENDPOINTS = struct {
    pub const server_time = "/0/public/Time";
    pub const asset_pairs = "/0/public/AssetPairs";
    pub const ticker = "/0/public/Ticker";
    pub const ohlc = "/0/public/OHLC";
    pub const depth = "/0/public/Depth";

    pub const balance = "/0/private/Balance";
    pub const open_orders = "/0/private/OpenOrders";
    pub const add_order = "/0/private/AddOrder";
    pub const cancel_order = "/0/private/CancelOrder";
};

pub const RestRequest = struct {
    endpoint: []const u8,
    parameters: []const u8 = "",
    private: bool = false,
};

pub fn publicRequest(endpoint: []const u8) RestRequest {
    return .{
        .endpoint = endpoint,
        .private = false,
    };
}
