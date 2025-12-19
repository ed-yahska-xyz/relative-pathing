# Zig Middleware for Bun Build Process
**Design & Implementation Plan**

## Summary

A high-performance **Zig-based CLI tool** that rewrites relative paths in HTML/CSS files during build. Distributed as an **npm/Bun package** with prebuilt binaries for all major platforms.

### Quick Start
```bash
# Install from GitHub
bun add github:username/relative-pathing

# Use in build script
npx relative-pathing --in ./dist --out ./public --rules rules.json
```

### Features
- Rewrites `./` and `../` paths to absolute paths in HTML (`src`, `href`) and CSS (`url()`)
- Prebuilt binaries for macOS (arm64, x64), Linux (arm64, x64), Windows (x64)
- No Zig installation required for end users
- JS API and CLI interface
- TypeScript types included

### How It Works
1. User installs package from GitHub/npm: bun add github:username/relative-pathing
2. Postinstall script detects platform (e.g., `darwin-arm64`)
3. Creates symlink to the correct prebuilt binary: bin/relative-pathing -> bin/relative-pathing-darwin-arm64
4. User runs via CLI (`npx relative-pathing`) or JS API (`rewritePaths()`)

---

## Goal
Create a **Zig-based middleware** that integrates into a **Bun build pipeline** to rewrite relative paths (and optionally other text) **before files are copied into the `public/` folder**.
Distribute this middleware as:
- a **Bun package** (initially)
- a **Node/npm package** (later, with no core rewrite)

Core idea:
- **Zig CLI binary** (does all the work)
- **JS wrapper package** (Bun/Node compatible, executes the binary)

---

## Phase 1 — Define the Middleware Contract [COMPLETE]

### Inputs
- `--in <dir>`
  Input directory (staging/build output)
- `--out <dir>`
  Output directory (usually `public/`)
- `--rules <file>`
  Rewrite configuration (JSON or TOML)
- `--include <patterns>`
  Optional glob-like filters (e.g. `**/*.html`)
- `--exclude <patterns>`
- `--verbose`
  Optional logging

### Behavior
- Recursively walk `--in`
- Copy files to `--out`
- For text files:
  - Rewrite relative paths using rules
- For binary files:
  - Copy as-is
- Fail with non-zero exit code on error

### Initial Supported File Types
- HTML (`src`, `href`)
- CSS (`url(...)`)
- JS / JSON (optional, opt-in)

---

## Phase 2 — Zig Core Library [COMPLETE]

### Implemented Modules

```
src/
├── root.zig           # Library entry point, re-exports public API
├── config-reader.zig  # JSON config parsing
├── path-parser.zig    # Path transformation logic
├── walker.zig         # Directory traversal and file I/O
└── rules.example.json # Example configuration
```

### Public API

**Types:**
- `Config` - Main configuration struct
- `RewriteRule` - Path rewrite rule (`fromPrefix` -> `toPrefix`)
- `HTMLConfig` - HTML attribute list to scan
- `CSSConfig` - CSS rewriting options
- `FileType` - File type enum (html, css, binary, unknown)

**Functions:**
- `readConfig(allocator, path)` - Load config from JSON file
- `rewritePath(path, rules, allocator)` - Rewrite a single path
- `transformHTML(content, config, allocator)` - Transform HTML content
- `transformCSS(content, config, allocator)` - Transform CSS content
- `walkAndTransform(allocator, in_dir, out_dir, config)` - Process entire directory
- `getFileType(filename)` - Detect file type by extension
- `transformFile(allocator, in_dir, out_dir, path, config)` - Transform single file

### Config Format (JSON)
```json
{
  "base": "/assets",
  "rewrite": [
    { "fromPrefix": "./", "toPrefix": "/assets/" },
    { "fromPrefix": "../", "toPrefix": "/assets/" }
  ],
  "html": { "attrs": ["src", "href"] },
  "css": { "rewriteUrl": true }
}
```

---

## Phase 3 — CLI Implementation [COMPLETE]

### CLI Interface
```bash
relative-pathing --in ./build --out ./public --rules rules.json [--verbose]
```

### Implemented Features
- **Argument parsing**: `--in`, `--out`, `--rules` (required), `--verbose`/`-v`, `--help`/`-h`
- **Error handling**: Clear error messages with exit code 1 on failure
- **Verbose logging**: Shows config details and progress
- **Help text**: Usage instructions with example config format

### Usage Examples
```bash
# Basic usage
./zig-out/bin/relative-pathing --in ./dist --out ./public --rules rules.json

# With verbose output
./zig-out/bin/relative-pathing --in ./dist --out ./public --rules rules.json --verbose

# Show help
./zig-out/bin/relative-pathing --help
```

### Verified Transformations
- HTML: `<img src="./images/logo.png">` → `<img src="/assets/images/logo.png">`
- CSS: `url(./images/bg.png)` → `url(/assets/images/bg.png)`
- Binary files: Copied as-is
- Directory structure: Preserved in output

---

## Phase 4 — Bun Package Distribution [COMPLETE]

### Implemented Package Structure
```
relative-pathing/
├── package.json         # npm package manifest
├── index.js             # JS wrapper (CommonJS)
├── index.d.ts           # TypeScript types
├── scripts/
│   └── postinstall.js   # Creates symlink to platform binary
├── bin/
│   ├── relative-pathing-darwin-arm64   # macOS Apple Silicon
│   ├── relative-pathing-darwin-x64     # macOS Intel
│   ├── relative-pathing-linux-arm64    # Linux ARM64
│   ├── relative-pathing-linux-x64      # Linux x64
│   └── relative-pathing-win32-x64.exe  # Windows x64
├── build.zig            # Zig build configuration
├── build.zig.zon        # Zig package manifest
└── src/                 # Zig source files
```

### Installation from GitHub
```bash
bun add github:username/relative-pathing
# or
npm install github:username/relative-pathing
```

**No Zig required!** Prebuilt binaries are included for all major platforms. The postinstall script automatically selects the correct binary for your platform.

### JS API Usage
```javascript
const { rewritePaths } = require("relative-pathing");

await rewritePaths({
  inDir: "./dist",
  outDir: "./public",
  rulesFile: "./rules.json",
  verbose: true
});
```

### CLI Usage
```bash
npx relative-pathing --in ./dist --out ./public --rules rules.json
```

### TypeScript Types
```typescript
interface RewriteOptions {
  inDir: string;
  outDir: string;
  rulesFile: string;
  verbose?: boolean;
}

function rewritePaths(options: RewriteOptions): Promise<void>;
function getBinaryPath(): string;
function binaryExists(): boolean;
```

---

## Phase 5 — Bun Build Integration [TODO]

### Usage in Bun Build Script

```javascript
// build.js
import { rewritePaths } from "relative-pathing";

// After your main build step...
await Bun.build({
  entrypoints: ["./src/index.ts"],
  outdir: "./dist",
});

// Rewrite paths before deploying to public/
await rewritePaths({
  inDir: "./dist",
  outDir: "./public",
  rulesFile: "./rules.json",
  verbose: true,
});
```

### Alternative: Direct CLI Usage
```bash
# In package.json scripts
{
  "scripts": {
    "build": "bun build ./src/index.ts --outdir ./dist",
    "postbuild": "relative-pathing --in ./dist --out ./public --rules rules.json"
  }
}
```

### As Bun Plugin (Future Enhancement)
```javascript
// Could be implemented as a Bun plugin for tighter integration
import { plugin } from "bun";
import { rewritePathsPlugin } from "relative-pathing/bun-plugin";

plugin(rewritePathsPlugin({
  rules: "./rules.json"
}));
```

---

## Next Steps (Priority Order)

1. ~~**Implement CLI** (`src/main.zig`)~~ ✅ DONE
   - ~~Argument parsing~~
   - ~~Error handling and exit codes~~
   - ~~Verbose logging option~~

2. ~~**Create npm package**~~ ✅ DONE
   - ~~Package structure and JS wrapper~~
   - ~~Binary installation script (postinstall.js)~~
   - ~~TypeScript types~~

3. ~~**Cross-compile binaries**~~ ✅ DONE
   - ~~macOS (arm64, x64)~~
   - ~~Linux (arm64, x64)~~
   - ~~Windows (x64)~~

4. **Push to GitHub**
   - Create repository
   - Push code
   - Test installation: `bun add github:username/relative-pathing`

5. **Publish to npm** (optional)
   - Test with `npm pack` locally
   - Publish as `@yourscope/relative-pathing` or `relative-pathing`

6. **Documentation**
   - README with usage examples
   - API documentation
   - Bun/Node integration guides
