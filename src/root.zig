//! Relative Path Rewriter Library
//!
//! A Zig library for rewriting relative paths in HTML and CSS files.
//! Designed for integration into Bun/Node build pipelines.

const std = @import("std");

// Re-export public modules
pub const config_reader = @import("config-reader.zig");
pub const path_parser = @import("path-parser.zig");
pub const walker = @import("walker.zig");

// Re-export commonly used types
pub const Config = config_reader.Config;
pub const HTMLConfig = config_reader.HTMLConfig;
pub const CSSConfig = config_reader.CSSConfig;
pub const RewriteRule = config_reader.RewriteRule;
pub const FileType = walker.FileType;

// Re-export main functions
pub const readConfig = config_reader.readConfig;
pub const rewritePath = path_parser.rewritePath;
pub const transformHTML = path_parser.transformHTML;
pub const transformCSS = path_parser.transformCSS;
pub const walkAndTransform = walker.walkAndTransform;
pub const getFileType = walker.getFileType;
pub const transformFile = walker.transformFile;

test {
    // Run all tests from submodules
    std.testing.refAllDecls(@This());
}
