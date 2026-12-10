
const std = @import("std");

pub const Credentials = struct {
    api_key: []const u8,
    api_secret: []const u8,

    pub fn init(
        key: []const u8,
        secret: []const u8,
    ) Credentials {
        return .{
            .api_key = key,
            .api_secret = secret,
        };
    }

    pub fn isConfigured(self: Credentials) bool {
        return self.api_key.len > 0 and
            self.api_secret.len > 0;
    }
};

pub const Authentication = struct {
    credentials: ?Credentials = null,

    pub fn init() Authentication {
        return .{};
    }

    pub fn setCredentials(
        self: *Authentication,
        credentials: Credentials,
    ) void {
        self.credentials = credentials;
    }

    pub fn isAuthenticated(self: *const Authentication) bool {
        if (self.credentials) |credentials| {
            return credentials.isConfigured();
        }
        return false;
    }
};
