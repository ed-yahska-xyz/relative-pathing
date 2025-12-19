const { spawn } = require("child_process");
const path = require("path");

/**
 * Get the path to the relative-pathing binary
 */
function getBinaryPath() {
  return path.join(__dirname, "bin", "relative-pathing");
}

/**
 * Rewrite relative paths in files from input directory to output directory
 * @param {Object} options - Configuration options
 * @param {string} options.inDir - Input directory to process
 * @param {string} options.outDir - Output directory for transformed files
 * @param {string} options.rulesFile - Path to JSON configuration file
 * @param {boolean} [options.verbose=false] - Enable verbose output
 * @returns {Promise<void>}
 */
async function rewritePaths(options) {
  const { inDir, outDir, rulesFile, verbose = false } = options;

  if (!inDir) throw new Error("inDir is required");
  if (!outDir) throw new Error("outDir is required");
  if (!rulesFile) throw new Error("rulesFile is required");

  const args = ["--in", inDir, "--out", outDir, "--rules", rulesFile];
  if (verbose) args.push("--verbose");

  return new Promise((resolve, reject) => {
    const binaryPath = getBinaryPath();
    const proc = spawn(binaryPath, args, {
      stdio: verbose ? "inherit" : "pipe",
    });

    let stderr = "";

    if (!verbose && proc.stderr) {
      proc.stderr.on("data", (data) => {
        stderr += data.toString();
      });
    }

    proc.on("error", (err) => {
      if (err.code === "ENOENT") {
        reject(
          new Error(
            `Binary not found at ${binaryPath}. Run 'npm run build' or ensure Zig is installed.`
          )
        );
      } else {
        reject(err);
      }
    });

    proc.on("close", (code) => {
      if (code === 0) {
        resolve();
      } else {
        reject(
          new Error(
            `relative-pathing exited with code ${code}${stderr ? `: ${stderr}` : ""}`
          )
        );
      }
    });
  });
}

/**
 * Synchronously check if the binary exists
 * @returns {boolean}
 */
function binaryExists() {
  const fs = require("fs");
  return fs.existsSync(getBinaryPath());
}

module.exports = {
  rewritePaths,
  getBinaryPath,
  binaryExists,
};
