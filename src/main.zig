//! relative-pathing CLI
//! Rewrite relative paths in HTML/CSS files during build.

const std = @import("std");
const lib = @import("relative-pathing_lib");

const Args = struct {
    in_dir: ?[]const u8 = null,
    out_dir: ?[]const u8 = null,
    rules_file: ?[]const u8 = null,
    verbose: bool = false,
    help: bool = false,
};

const usage =
    \\Usage: relative-pathing --in <dir> --out <dir> --rules <file> [options]
    \\
    \\Rewrite relative paths in HTML and CSS files.
    \\
    \\Required arguments:
    \\  --in <dir>       Input directory to process
    \\  --out <dir>      Output directory for transformed files
    \\  --rules <file>   JSON configuration file with rewrite rules
    \\
    \\Options:
    \\  --verbose        Print verbose output
    \\  --help           Show this help message
    \\
    \\Example:
    \\  relative-pathing --in ./dist --out ./public --rules rules.json
    \\
    \\Config file format (JSON):
    \\  {
    \\    "base": "/assets",
    \\    "rewrite": [
    \\      { "fromPrefix": "./", "toPrefix": "/assets/" }
    \\    ],
    \\    "html": { "attrs": ["src", "href"] },
    \\    "css": { "rewriteUrl": true }
    \\  }
    \\
;

fn parseArgs(allocator: std.mem.Allocator) !Args {
    var args = Args{};
    var arg_iter = try std.process.argsWithAllocator(allocator);
    defer arg_iter.deinit();

    // Skip program name
    _ = arg_iter.skip();

    while (arg_iter.next()) |arg| {
        if (std.mem.eql(u8, arg, "--in")) {
            args.in_dir = arg_iter.next();
        } else if (std.mem.eql(u8, arg, "--out")) {
            args.out_dir = arg_iter.next();
        } else if (std.mem.eql(u8, arg, "--rules")) {
            args.rules_file = arg_iter.next();
        } else if (std.mem.eql(u8, arg, "--verbose") or std.mem.eql(u8, arg, "-v")) {
            args.verbose = true;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            args.help = true;
        } else {
            std.debug.print("Unknown argument: {s}\n", .{arg});
            return error.InvalidArgument;
        }
    }

    return args;
}

fn log(comptime fmt: []const u8, args: anytype, verbose: bool) void {
    if (verbose) {
        std.debug.print(fmt, args);
    }
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = parseArgs(allocator) catch |err| {
        std.debug.print("\n{s}", .{usage});
        std.process.exit(1);
        return err;
    };

    if (args.help) {
        std.debug.print("{s}", .{usage});
        return;
    }

    // Validate required arguments
    const in_dir = args.in_dir orelse {
        std.debug.print("Error: --in argument is required\n\n{s}", .{usage});
        std.process.exit(1);
    };

    const out_dir = args.out_dir orelse {
        std.debug.print("Error: --out argument is required\n\n{s}", .{usage});
        std.process.exit(1);
    };

    const rules_file = args.rules_file orelse {
        std.debug.print("Error: --rules argument is required\n\n{s}", .{usage});
        std.process.exit(1);
    };

    log("relative-pathing v0.1.0\n", .{}, args.verbose);
    log("  Input:  {s}\n", .{in_dir}, args.verbose);
    log("  Output: {s}\n", .{out_dir}, args.verbose);
    log("  Rules:  {s}\n", .{rules_file}, args.verbose);

    // Load configuration
    log("Loading configuration...\n", .{}, args.verbose);
    const parsed_config = lib.readConfig(allocator, rules_file) catch |err| {
        std.debug.print("Error: Failed to read config file '{s}': {}\n", .{ rules_file, err });
        std.process.exit(1);
    };
    defer parsed_config.deinit();

    const config = parsed_config.value;
    log("  Base path: {s}\n", .{config.base}, args.verbose);
    log("  Rewrite rules: {d}\n", .{config.rewrite.len}, args.verbose);
    log("  HTML attributes: {d}\n", .{config.html.attrs.len}, args.verbose);
    log("  CSS url() rewriting: {}\n", .{config.css.rewriteUrl}, args.verbose);

    // Process files
    log("Processing files...\n", .{}, args.verbose);
    lib.walkAndTransform(allocator, in_dir, out_dir, config) catch |err| {
        std.debug.print("Error: Failed to process files: {}\n", .{err});
        std.process.exit(1);
    };

    log("Done!\n", .{}, args.verbose);
}

// ============ Tests ============

test "parseArgs with all arguments" {
    // This test would require mocking process args, skipping for now
}

test "library integration" {
    const allocator = std.testing.allocator;
    const rules = [_]lib.RewriteRule{
        .{ .fromPrefix = "./", .toPrefix = "/assets/" },
    };
    const result = try lib.rewritePath("./test.png", &rules, allocator);
    defer if (result) |r| allocator.free(r);
    try std.testing.expectEqualStrings("/assets/test.png", result.?);
}
