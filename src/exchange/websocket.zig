
const std = @import("std");
const c = @cImport({
    @cInclude("libwebsockets.h");
});

const TX_SIZE: usize = 4096;
const RX_SIZE: usize = 65536;
const LWS_PRE: usize = @intCast(c.LWS_PRE);

const WS_HOST = "ws.kraken.com";
const WS_PATH = "/v2";
const WS_PROTOCOL = "kraken";

const subscriptions = [_][]const u8{
    "{\"method\":\"subscribe\",\"params\":{\"channel\":\"ticker\",\"symbol\":[\"BTC/USD\"],\"snapshot\":true},\"req_id\":1}",
    "{\"method\":\"subscribe\",\"params\":{\"channel\":\"ohlc\",\"symbol\":[\"BTC/USD\"],\"interval\":1,\"snapshot\":true},\"req_id\":2}",
    "{\"method\":\"subscribe\",\"params\":{\"channel\":\"book\",\"symbol\":[\"BTC/USD\"],\"depth\":10,\"snapshot\":true},\"req_id\":3}",
};

var connected = false;
var next_subscription: usize = 0;

var tx_buffer: [LWS_PRE + TX_SIZE]u8 = undefined;
var rx_buffer: [RX_SIZE]u8 = undefined;
var rx_length: usize = 0;

fn callback(
    wsi: ?*c.struct_lws,
    reason: c.enum_lws_callback_reasons,
    user: ?*anyopaque,
    in: ?*anyopaque,
    len: usize,
) callconv(.c) c_int {
    _ = user;

    const socket = wsi orelse return 0;

    switch (reason) {
        c.LWS_CALLBACK_CLIENT_ESTABLISHED => {
            connected = true;
            next_subscription = 0;
            rx_length = 0;

            std.debug.print(
                "\nConnected to Kraken WebSocket v2.\n",
                .{},
            );

            _ = c.lws_callback_on_writable(socket);
        },

        c.LWS_CALLBACK_CLIENT_WRITEABLE => {
            if (next_subscription < subscriptions.len) {
                const message = subscriptions[next_subscription];

                if (message.len > TX_SIZE) {
                    std.debug.print("Subscription too large.\n", .{});
                    return -1;
                }

                const payload = tx_buffer[LWS_PRE .. LWS_PRE + message.len];

                @memcpy(payload, message);

                const written = c.lws_write(
                    socket,
                    @ptrCast(payload.ptr),
                    message.len,
                    c.LWS_WRITE_TEXT,
                );

                if (written < 0 or @as(usize, @intCast(written)) != message.len) {
                    std.debug.print("WebSocket write failed.\n", .{});
                    return -1;
                }

                std.debug.print(
                    "Subscription sent: {s}\n",
                    .{message},
                );

                next_subscription += 1;

                if (next_subscription < subscriptions.len) {
                    _ = c.lws_callback_on_writable(socket);
                }
            }
        },

        c.LWS_CALLBACK_CLIENT_RECEIVE => {
            if (in) |ptr| {
                const data: [*]const u8 = @ptrCast(ptr);

                if (len > RX_SIZE - rx_length) {
                    std.debug.print(
                        "Incoming message exceeded buffer; dropping fragment.\n",
                        .{},
                    );
                    rx_length = 0;
                    return 0;
                }

                @memcpy(
                    rx_buffer[rx_length .. rx_length + len],
                    data[0..len],
                );

                rx_length += len;

                if (c.lws_is_final_fragment(socket) != 0 and
                    c.lws_remaining_packet_payload(socket) == 0)
                {
                    std.debug.print(
                        "Kraken: {s}\n",
                        .{rx_buffer[0..rx_length]},
                    );

                    rx_length = 0;
                }
            }
        },

        c.LWS_CALLBACK_CLIENT_CONNECTION_ERROR => {
            connected = false;
            rx_length = 0;

            std.debug.print(
                "Kraken WebSocket connection error.\n",
                .{},
            );
        },

        c.LWS_CALLBACK_CLIENT_CLOSED => {
            connected = false;
            rx_length = 0;

            std.debug.print(
                "Kraken WebSocket connection closed.\n",
                .{},
            );
        },

        c.LWS_CALLBACK_CLIENT_RECEIVE_PONG => {
            std.debug.print("Kraken heartbeat pong received.\n", .{});
        },

        else => {},
    }

    return 0;
}

var protocols = [_]c.struct_lws_protocols{
    .{
        .name = WS_PROTOCOL,
        .callback = callback,
        .per_session_data_size = 0,
        .rx_buffer_size = 0,
        .id = 0,
        .user = null,
    },
    .{},
};

pub const WebSocket = struct {
    context: ?*c.struct_lws_context = null,
    wsi: ?*c.struct_lws = null,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) WebSocket {
        return .{
            .allocator = allocator,
        };
    }

    pub fn connect(self: *WebSocket) !void {
        std.debug.print(
            "Initializing Kraken WebSocket v2...\n",
            .{},
        );

        var info: c.struct_lws_context_creation_info = std.mem.zeroes(
            c.struct_lws_context_creation_info,
        );

        info.port = c.CONTEXT_PORT_NO_LISTEN;
        info.protocols = &protocols;
        info.options = c.LWS_SERVER_OPTION_DO_SSL_GLOBAL_INIT;

        self.context = c.lws_create_context(&info);

        if (self.context == null) {
            return error.ContextCreationFailed;
        }

        var cc: c.struct_lws_client_connect_info = std.mem.zeroes(
            c.struct_lws_client_connect_info,
        );

        cc.context = self.context;
        cc.address = WS_HOST;
        cc.port = 443;
        cc.path = WS_PATH;
        cc.host = WS_HOST;
        cc.origin = "https://ws.kraken.com";
        cc.protocol = null;
        cc.local_protocol_name = WS_PROTOCOL;
        cc.ssl_connection = c.LCCSCF_USE_SSL;

        self.wsi = c.lws_client_connect_via_info(&cc);

        if (self.wsi == null) {
            return error.ConnectionFailed;
        }

        std.debug.print(
            "Kraken connection initiated.\n",
            .{},
        );
    }

    pub fn service(self: *WebSocket, timeout_ms: i32) !void {
        const ctx = self.context orelse {
            return error.ContextNotInitialized;
        };

        const result = c.lws_service(ctx, timeout_ms);

        if (result < 0) {
            return error.ServiceFailed;
        }
    }

    pub fn isConnected(self: *const WebSocket) bool {
        _ = self;
        return connected;
    }

    pub fn deinit(self: *WebSocket) void {
        if (self.context) |ctx| {
            c.lws_context_destroy(ctx);
            self.context = null;
            self.wsi = null;
        }

        connected = false;
        next_subscription = 0;
        rx_length = 0;
    }
};
