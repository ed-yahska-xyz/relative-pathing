const std = @import("std");
const expect = std.testing.expect;
const Allocator = std.mem.Allocator;

pub const HTMLConfig = struct { attrs: []const []const u8 };

pub const CSSConfig = struct { rewriteUrl: bool };

pub const JSConfig = struct { rewriteUrl: bool };

pub const RewriteRule = struct { fromPrefix: []const u8, toPrefix: []const u8 };

pub const Config = struct { base: []const u8, rewrite: []const RewriteRule, html: HTMLConfig, css: CSSConfig, js: JSConfig };

pub fn readConfig(allocator: Allocator, path: []const u8) !std.json.Parsed(Config) {
    const max_bytes = 1024 * 1024;
    const data = try std.fs.cwd().readFileAlloc(allocator, path, max_bytes);
    defer allocator.free(data);

    return std.json.parseFromSlice(Config, allocator, data, .{ .allocate = .alloc_always });
}

test "readConfig" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const parsed = try readConfig(allocator, "src/rules.example.json");
    defer parsed.deinit();

    const cfg = parsed.value;

    try expect(std.mem.eql(u8, cfg.base, "/assets"));

    const expected_attrs = [_][]const u8{ "src", "href" };
    try expect(cfg.html.attrs.len == expected_attrs.len);
    for (cfg.html.attrs, expected_attrs) |actual, expected| {
        try expect(std.mem.eql(u8, actual, expected));
    }

    try expect(cfg.css.rewriteUrl == true);
}
