export interface RewriteOptions {
  /** Input directory to process */
  inDir: string;
  /** Output directory for transformed files */
  outDir: string;
  /** Path to JSON configuration file */
  rulesFile: string;
  /** Enable verbose output (default: false) */
  verbose?: boolean;
}

/**
 * Rewrite relative paths in files from input directory to output directory
 */
export function rewritePaths(options: RewriteOptions): Promise<void>;

/**
 * Get the path to the relative-pathing binary
 */
export function getBinaryPath(): string;

/**
 * Check if the binary exists
 */
export function binaryExists(): boolean;
