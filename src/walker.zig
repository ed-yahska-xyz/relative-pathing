const std = @import("std");
const config_reader = @import("config-reader.zig");
const path_parser = @import("path-parser.zig");
const Allocator = std.mem.Allocator;
const Config = config_reader.Config;

pub const FileType = enum {
    html,
    css,
    js,
    binary,
    unknown,
};

/// Determines the file type based on extension
pub fn getFileType(filename: []const u8) FileType {
    if (std.mem.endsWith(u8, filename, ".html") or std.mem.endsWith(u8, filename, ".htm")) {
        return .html;
    }
    if (std.mem.endsWith(u8, filename, ".css")) {
        return .css;
    }
    if (std.mem.endsWith(u8, filename, ".js") or std.mem.endsWith(u8, filename, ".ts")) {
        return .js;
    }
    // Common binary extensions
    if (std.mem.endsWith(u8, filename, ".png") or
        std.mem.endsWith(u8, filename, ".jpg") or
        std.mem.endsWith(u8, filename, ".jpeg") or
        std.mem.endsWith(u8, filename, ".gif") or
        std.mem.endsWith(u8, filename, ".webp") or
        std.mem.endsWith(u8, filename, ".ico") or
        std.mem.endsWith(u8, filename, ".woff") or
        std.mem.endsWith(u8, filename, ".woff2") or
        std.mem.endsWith(u8, filename, ".ttf") or
        std.mem.endsWith(u8, filename, ".eot") or
        std.mem.endsWith(u8, filename, ".pdf") or
        std.mem.endsWith(u8, filename, ".zip") or
        std.mem.endsWith(u8, filename, ".mp4") or
        std.mem.endsWith(u8, filename, ".mp3") or
        std.mem.endsWith(u8, filename, ".webm"))
    {
        return .binary;
    }
    return .unknown;
}

/// Transforms a single file based on its type and writes to output directory
pub fn transformFile(
    allocator: Allocator,
    in_dir: std.fs.Dir,
    out_dir: std.fs.Dir,
    sub_path: []const u8,
    config: Config,
) !void {
    const file_type = getFileType(sub_path);

    switch (file_type) {
        .html => {
            const content = try in_dir.readFileAlloc(allocator, sub_path, 10 * 1024 * 1024);
            defer allocator.free(content);

            const transformed = try path_parser.transformHTML(content, config, allocator);
            defer allocator.free(transformed);

            try writeFileWithDirs(out_dir, sub_path, transformed);
        },
        .css => {
            const content = try in_dir.readFileAlloc(allocator, sub_path, 10 * 1024 * 1024);
            defer allocator.free(content);

            const transformed = try path_parser.transformCSS(content, config, allocator);
            defer allocator.free(transformed);

            try writeFileWithDirs(out_dir, sub_path, transformed);
        },
        .js => {
            const content = try in_dir.readFileAlloc(allocator, sub_path, 10 * 1024 * 1024);
            defer allocator.free(content);
            const transformed = try path_parser.transformJS(content, config, allocator);
            defer allocator.free(transformed);
            try writeFileWithDirs(out_dir, sub_path, transformed);
        },
        .binary, .unknown => {
            // Copy file as-is
            //try copyFileWithDirs(in_dir, out_dir, sub_path);
        },
    }
}

/// Writes content to a file, creating parent directories as needed
fn writeFileWithDirs(dir: std.fs.Dir, sub_path: []const u8, content: []const u8) !void {
    // Create parent directories if needed
    if (std.fs.path.dirname(sub_path)) |parent| {
        dir.makePath(parent) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
    }

    const file = try dir.createFile(sub_path, .{});
    defer file.close();
    try file.writeAll(content);
}

/// Copies a file from source to destination, creating parent directories as needed
fn copyFileWithDirs(src_dir: std.fs.Dir, dst_dir: std.fs.Dir, sub_path: []const u8) !void {
    // Create parent directories if needed
    if (std.fs.path.dirname(sub_path)) |parent| {
        dst_dir.makePath(parent) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
    }

    // Open source file
    const src_file = try src_dir.openFile(sub_path, .{});
    defer src_file.close();

    // Create destination file
    const dst_file = try dst_dir.createFile(sub_path, .{});
    defer dst_file.close();

    // Copy contents
    var buf: [8192]u8 = undefined;
    while (true) {
        const bytes_read = try src_file.read(&buf);
        if (bytes_read == 0) break;
        try dst_file.writeAll(buf[0..bytes_read]);
    }
}

/// Recursively walks input directory and transforms files to output directory
pub fn walkAndTransform(
    allocator: Allocator,
    in_path: []const u8,
    out_path: []const u8,
    config: Config,
) !void {
    var in_dir = try std.fs.cwd().openDir(in_path, .{ .iterate = true });
    defer in_dir.close();

    // Create output directory if it doesn't exist
    std.fs.cwd().makePath(out_path) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };

    var out_dir = try std.fs.cwd().openDir(out_path, .{});
    defer out_dir.close();

    // Walk the directory tree
    var walker = try in_dir.walk(allocator);
    defer walker.deinit();

    while (try walker.next()) |entry| {
        if (entry.kind == .file) {
            try transformFile(allocator, in_dir, out_dir, entry.path, config);
        }
    }
}

// ============ Tests ============

test "getFileType returns correct types" {
    try std.testing.expectEqual(FileType.html, getFileType("index.html"));
    try std.testing.expectEqual(FileType.html, getFileType("page.htm"));
    try std.testing.expectEqual(FileType.css, getFileType("styles.css"));
    try std.testing.expectEqual(FileType.binary, getFileType("image.png"));
    try std.testing.expectEqual(FileType.binary, getFileType("photo.jpg"));
    try std.testing.expectEqual(FileType.js, getFileType("script.js"));
    try std.testing.expectEqual(FileType.unknown, getFileType("data.json"));
}

test "walkAndTransform integration test" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Create temporary test directories
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    // Create input structure
    try tmp_dir.dir.makePath("input");
    try tmp_dir.dir.makePath("output");

    var input_dir = try tmp_dir.dir.openDir("input", .{});
    defer input_dir.close();

    // Create test HTML file
    {
        const file = try input_dir.createFile("index.html", .{});
        defer file.close();
        try file.writeAll("<img src=\"./images/logo.png\">");
    }

    // Create test CSS file
    try input_dir.makePath("styles");
    {
        const file = try input_dir.createFile("styles/main.css", .{});
        defer file.close();
        try file.writeAll("background: url(./images/bg.png);");
    }

    // Create test binary file (just some bytes)
    try input_dir.makePath("images");
    {
        const file = try input_dir.createFile("images/logo.png", .{});
        defer file.close();
        try file.writeAll("\x89PNG\r\n\x1a\n"); // PNG magic bytes
    }

    // Set up config
    const config = Config{
        .base = "/assets",
        .rewrite = &[_]config_reader.RewriteRule{
            .{ .fromPrefix = "./", .toPrefix = "/assets/" },
        },
        .html = .{ .attrs = &[_][]const u8{ "src", "href" } },
        .css = .{ .rewriteUrl = true },
        .js = .{ .rewriteUrl = true },
    };

    // Get the path to input/output as strings
    var input_path_buf: [std.fs.max_path_bytes]u8 = undefined;
    var output_path_buf: [std.fs.max_path_bytes]u8 = undefined;

    const input_path = try tmp_dir.dir.realpath("input", &input_path_buf);
    const output_path = try tmp_dir.dir.realpath("output", &output_path_buf);

    // Run the walker
    try walkAndTransform(allocator, input_path, output_path, config);

    // Verify output
    var output_dir = try tmp_dir.dir.openDir("output", .{});
    defer output_dir.close();

    // Check HTML was transformed
    const html_content = try output_dir.readFileAlloc(allocator, "index.html", 1024);
    defer allocator.free(html_content);
    try std.testing.expectEqualStrings("<img src=\"/assets/images/logo.png\">", html_content);

    // Check CSS was transformed
    const css_content = try output_dir.readFileAlloc(allocator, "styles/main.css", 1024);
    defer allocator.free(css_content);
    try std.testing.expectEqualStrings("background: url(/assets/images/bg.png);", css_content);

    // Check binary was copied
    const png_content = try output_dir.readFileAlloc(allocator, "images/logo.png", 1024);
    defer allocator.free(png_content);
    try std.testing.expectEqualStrings("\x89PNG\r\n\x1a\n", png_content);
}
