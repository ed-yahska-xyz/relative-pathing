#!/usr/bin/env node

const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const BIN_DIR = path.join(ROOT, "bin");

function log(msg) {
  console.log(`[relative-pathing] ${msg}`);
}

function error(msg) {
  console.error(`[relative-pathing] ERROR: ${msg}`);
}

/**
 * Get the platform-specific binary name
 */
function getPlatformBinaryName() {
  const platform = process.platform;
  const arch = process.arch;

  const platformMap = {
    darwin: "darwin",
    linux: "linux",
    win32: "win32",
  };

  const archMap = {
    arm64: "arm64",
    x64: "x64",
  };

  const platformKey = platformMap[platform];
  const archKey = archMap[arch];

  if (!platformKey || !archKey) {
    return null;
  }

  const ext = platform === "win32" ? ".exe" : "";
  return `relative-pathing-${platformKey}-${archKey}${ext}`;
}

/**
 * Get the target binary path (where the symlink/copy will point)
 */
function getTargetBinaryPath() {
  const ext = process.platform === "win32" ? ".exe" : "";
  return path.join(BIN_DIR, `relative-pathing${ext}`);
}

function main() {
  const targetPath = getTargetBinaryPath();

  // Check if target binary already exists
  if (fs.existsSync(targetPath)) {
    log("Binary already set up.");
    return;
  }

  // Get platform-specific binary name
  const platformBinary = getPlatformBinaryName();
  if (!platformBinary) {
    error(`Unsupported platform: ${process.platform}-${process.arch}`);
    error("Supported platforms: darwin-arm64, darwin-x64, linux-arm64, linux-x64, win32-x64");
    process.exit(1);
  }

  const sourcePath = path.join(BIN_DIR, platformBinary);

  // Check if prebuilt binary exists
  if (!fs.existsSync(sourcePath)) {
    error(`Prebuilt binary not found: ${platformBinary}`);
    error("Please download the appropriate binary from the releases page.");
    process.exit(1);
  }

  // Create symlink (Unix) or copy (Windows)
  try {
    if (process.platform === "win32") {
      fs.copyFileSync(sourcePath, targetPath);
    } else {
      // Use relative symlink
      fs.symlinkSync(platformBinary, targetPath);
    }
    log(`Linked ${platformBinary} -> relative-pathing`);
  } catch (err) {
    error(`Failed to set up binary: ${err.message}`);
    process.exit(1);
  }

  log("Installation complete!");
}

main();
