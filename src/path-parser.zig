const std = @import("std");
const config_reader = @import("config-reader.zig");
const Allocator = std.mem.Allocator;
const Config = config_reader.Config;
const RewriteRule = config_reader.RewriteRule;

/// Rewrites a single path by applying the first matching rewrite rule.
/// Returns null if no rule matches, otherwise returns the rewritten path.
pub fn rewritePath(path: []const u8, rules: []const RewriteRule, allocator: Allocator) !?[]u8 {
    for (rules) |rule| {
        if (std.mem.startsWith(u8, path, rule.fromPrefix)) {
            const suffix = path[rule.fromPrefix.len..];
            const result = try allocator.alloc(u8, rule.toPrefix.len + suffix.len);
            @memcpy(result[0..rule.toPrefix.len], rule.toPrefix);
            @memcpy(result[rule.toPrefix.len..], suffix);
            return result;
        }
    }
    return null;
}

/// Generic content transformer that rewrites paths inside pattern(...) constructs
/// e.g., patterns = ["url(", "fetch("] will match url("./foo") and fetch("./bar")
pub fn transformWithPatterns(
    content: []const u8,
    patterns: []const []const u8,
    rules: []const RewriteRule,
    allocator: Allocator,
) ![]u8 {
    var result = std.ArrayList(u8).init(allocator);
    errdefer result.deinit();

    var i: usize = 0;
    while (i < content.len) {
        var matched = false;

        for (patterns) |pattern| {
            if (i + pattern.len <= content.len and
                std.mem.eql(u8, content[i .. i + pattern.len], pattern))
            {
                // Write the pattern (e.g., "url(" or "fetch(")
                try result.appendSlice(pattern);
                i += pattern.len;

                // Skip whitespace
                while (i < content.len and (content[i] == ' ' or content[i] == '\t')) {
                    try result.append(content[i]);
                    i += 1;
                }

                // Check for quote
                var quote: ?u8 = null;
                if (i < content.len and (content[i] == '"' or content[i] == '\'')) {
                    quote = content[i];
                    try result.append(content[i]);
                    i += 1;
                }

                // Find the end of the path (either quote or closing paren)
                const start = i;
                while (i < content.len) {
                    if (quote) |q| {
                        if (content[i] == q) break;
                    } else {
                        if (content[i] == ')' or content[i] == ' ' or content[i] == '\t') break;
                    }
                    i += 1;
                }
                const path_value = content[start..i];

                // Try to rewrite the path
                if (try rewritePath(path_value, rules, allocator)) |rewritten| {
                    defer allocator.free(rewritten);
                    try result.appendSlice(rewritten);
                } else {
                    try result.appendSlice(path_value);
                }

                matched = true;
                break;
            }
        }

        if (!matched) {
            try result.append(content[i]);
            i += 1;
        }
    }

    return result.toOwnedSlice();
}

/// Transforms HTML content by rewriting paths in specified attributes (src, href, etc.)
pub fn transformHTML(content: []const u8, config: Config, allocator: Allocator) ![]u8 {
    var result = std.ArrayList(u8).init(allocator);
    errdefer result.deinit();

    var i: usize = 0;
    while (i < content.len) {
        // Look for attribute patterns like src=" or href="
        var found_attr = false;
        for (config.html.attrs) |attr| {
            if (i + attr.len + 2 <= content.len) {
                const potential_attr = content[i .. i + attr.len];
                if (std.mem.eql(u8, potential_attr, attr)) {
                    // Check for =" or ='
                    const after_attr = content[i + attr.len .. i + attr.len + 2];
                    if (std.mem.eql(u8, after_attr, "=\"") or std.mem.eql(u8, after_attr, "='")) {
                        const quote = after_attr[1];
                        // Found attribute, write it and the opening quote
                        try result.appendSlice(content[i .. i + attr.len + 2]);
                        i += attr.len + 2;

                        // Find the closing quote
                        const start = i;
                        while (i < content.len and content[i] != quote) : (i += 1) {}
                        const path_value = content[start..i];

                        // Try to rewrite the path
                        if (try rewritePath(path_value, config.rewrite, allocator)) |rewritten| {
                            defer allocator.free(rewritten);
                            try result.appendSlice(rewritten);
                        } else {
                            try result.appendSlice(path_value);
                        }

                        found_attr = true;
                        break;
                    }
                }
            }
        }

        if (!found_attr) {
            try result.append(content[i]);
            i += 1;
        }
    }

    return result.toOwnedSlice();
}

/// Transforms CSS content by rewriting paths in url(...) declarations
pub fn transformCSS(content: []const u8, config: Config, allocator: Allocator) ![]u8 {
    if (!config.css.rewriteUrl) {
        return allocator.dupe(u8, content);
    }
    const patterns = [_][]const u8{"url("};
    return transformWithPatterns(content, &patterns, config.rewrite, allocator);
}

/// Transforms JS content by rewriting paths in fetch(...) calls
pub fn transformJS(content: []const u8, config: Config, allocator: Allocator) ![]u8 {
    if (!config.js.rewriteUrl) {
        return allocator.dupe(u8, content);
    }
    const patterns = [_][]const u8{"fetch("};
    return transformWithPatterns(content, &patterns, config.rewrite, allocator);
}

// ============ Tests ============

test "rewritePath with matching rule" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const rules = [_]RewriteRule{
        .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        .{ .fromPrefix = "../", .toPrefix = "/assets/" },
    };

    const result = try rewritePath("./images/logo.png", &rules, allocator);
    defer if (result) |r| allocator.free(r);

    try std.testing.expect(result != null);
    try std.testing.expectEqualStrings("/assets/images/logo.png", result.?);
}

test "rewritePath with no matching rule" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const rules = [_]RewriteRule{
        .{ .fromPrefix = "./", .toPrefix = "/assets/" },
    };

    const result = try rewritePath("/absolute/path.png", &rules, allocator);
    try std.testing.expect(result == null);
}

test "rewritePath with parent directory" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const rules = [_]RewriteRule{
        .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        .{ .fromPrefix = "../", .toPrefix = "/assets/" },
    };

    const result = try rewritePath("../styles/main.css", &rules, allocator);
    defer if (result) |r| allocator.free(r);

    try std.testing.expect(result != null);
    try std.testing.expectEqualStrings("/assets/styles/main.css", result.?);
}

test "transformHTML rewrites src attribute" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{ "src", "href" } },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    const html = "<img src=\"./images/logo.png\">";
    const result = try transformHTML(html, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("<img src=\"/assets/images/logo.png\">", result);
}

test "transformHTML rewrites href attribute" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{ "src", "href" } },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    const html = "<a href=\"./page.html\">Link</a>";
    const result = try transformHTML(html, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("<a href=\"/assets/page.html\">Link</a>", result);
}

test "transformHTML preserves absolute paths" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{ "src", "href" } },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    const html = "<img src=\"/absolute/path.png\">";
    const result = try transformHTML(html, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("<img src=\"/absolute/path.png\">", result);
}

test "transformCSS rewrites url()" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{} },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    const css = "background: url(\"./images/bg.png\");";
    const result = try transformCSS(css, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("background: url(\"/assets/images/bg.png\");", result);
}

test "transformCSS with unquoted url" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{} },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    const css = "background: url(./images/bg.png);";
    const result = try transformCSS(css, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("background: url(/assets/images/bg.png);", result);
}

test "transformCSS respects rewriteUrl flag" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = Config{
        .base = "/assets",
        .rewrite = &[_]RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{} },
        .css = .{ .rewriteUrl = false },
        .js = .{ .rewriteUrl = true },
    };

    const css = "background: url(\"./images/bg.png\");";
    const result = try transformCSS(css, config, allocator);
    defer allocator.free(result);

    try std.testing.expectEqualStrings("background: url(\"./images/bg.png\");", result);
}
