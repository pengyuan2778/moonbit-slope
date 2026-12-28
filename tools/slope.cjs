#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-slope CLI (Pure MoonBit Geotechnical Slope Stability Limit Equilibrium Engine)

Usage:
  node tools/slope.cjs --help
  node tools/slope.cjs analyze [--slices <n>] [--xc <m> --yc <m> --radius <m>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs gle [--fn <constant|half_sine|clipped_sine|trapezoidal>] [--noncircular] [--slip <spec>] [--slices <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs noncircular [--slip <x0,y0;x1,y1;...|fk77_composite>] [--search] [--method <janbu|spencer>] [--max-passes <n>] [--slices <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs search [--method <fellenius|bishop|janbu|spencer>] [--slices <n>] [--no-refine] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs yield-accel [--method <fellenius|bishop|janbu|spencer>] [--noncircular] [--slip <spec>] [--kv-ratio <r>] [--slices <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs drawdown --offsets <d1,d2,...> [--noncircular] [--slip <spec>] [--slices <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs reliability [--mode <fosm|mc>] [--method <fellenius|bishop|janbu|spencer>] [--cov-c <v>] [--cov-phi <v>] [--cov-gamma <v>] [--cov-ru <v>] [--samples <n>] [--seed <n>] [--slices <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs benchmarks [--slices <n>] [--out <file> [--exclusive]]
  node tools/slope.cjs audit [--slices <n>] [--search] [--noncircular] [--slip <spec>] [--min-fs <v>] [--min-m-alpha <v>] [--strict-normal] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs diff [--slices <n>] [--search] [--max-drop <v>] [--min-delta <v>] [--out <file> [--exclusive]] <baseline> <modified>
  node tools/slope.cjs render-svg [--mode <section|spencer>] [--slices <n>] [--search] [--noncircular] [--slip <spec>] [--with-gle] [--title <text>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/slope.cjs render-html [--slices <n>] [--search] [--noncircular] [--slip <spec>] [--with-gle] [--title <text>] [--out <file> [--exclusive]] <input | --stdin | ->

Options:
  --stdin              Read .slope or JSON model (UTF-8/BOM or UTF-16 LE/BE BOM, <= 16 MiB) from stdin (equivalent to '-')
  --slices <n>         Number of vertical slices in [5, 500] (default: 30 for analyze/audit/diff, 25 for search)
  --xc/--yc/--radius   Override slip circle center and radius in SI meters (all three required together)
  --noncircular        Use SLIP_SURFACE embedded in input model for gle, audit, yield-accel, drawdown, render-svg, render-html
  --slip <spec>        Piecewise-linear slip polyline 'x0,y0;x1,y1;...' in SI meters or 'fk77_composite' (optional if SLIP_SURFACE is in input)
  --fn <name>          Morgenstern-Price GLE interslice function: constant, half_sine (default), clipped_sine, or trapezoidal
  --with-gle           Include Morgenstern-Price HalfSine comparison in non-circular SVG/HTML output
  --max-passes <n>     Vertex optimization passes in noncircular --search (default: 6)
  --method <m>         Method: fellenius, bishop, janbu, or spencer
  --kv-ratio <r>       Coupled vertical seismic ratio kv = r * kh in [-0.45, 0.45] (default: 0.0)
  --offsets <csv>      Comma-separated water-table elevation offsets in meters (e.g. '-4,-2,0,1,2')
  --cov-c/--cov-phi    Coefficients of variation for cohesion c' / friction phi' in reliability (defaults: 0.2 / 0.1)
  --cov-gamma/--cov-ru Coefficients of variation for gamma / r_u in reliability (defaults: 0.05 / 0.0)
  --samples <n>        Monte Carlo realization count in [10, 5000] (default: 200)
  --seed <n>           Deterministic SplitMix64 integer seed for Monte Carlo (default: 20261228)
  --no-refine          Disable Nelder-Mead simplex refinement in critical circle search
  --search             Run critical slip search (circular or noncircular)
  --min-fs <v>         Require Spencer F_s >= <v> in audit gate (default: 0.0)
  --min-m-alpha <v>    Require Bishop/Janbu/Spencer min m_alpha >= <v> in audit gate (default: 0.2)
  --strict-normal      Require positive effective normal force N' > 0 on every slice in audit
  --max-drop <v>       Maximum allowable Spencer F_s decrease in diff gate (default: 0.02)
  --min-delta <v>      Minimum required Spencer delta F_s in diff gate (default: -1e9)
  --mode <m>           SVG mode (section|spencer) or reliability mode (fosm|mc)
  --title <text>       Custom chart or HTML report title
  --out <file>         Write primary output (JSON / SVG / HTML) to <file>
  --exclusive          Publish --out atomically via temp file + fsync + hard-link; fail if target exists

JSON Schema:
  All JSON responses include "schema": "moonbit.slope.v1".

Exit codes:
  0  Success / equilibrium certified / diff gate passed
  2  Usage, file I/O, invalid UTF-8/UTF-16, exclusive collision, parse/validation, or solver convergence error
  3  Audit certification failed OR diff regression gate failed
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

const MAX_INPUT_BYTES = 16 * 1024 * 1024;

function decodeStrictTextBytes(buf, label) {
  if (buf.length === 0) {
    console.error(`Empty input from ${label}`);
    process.exit(2);
  }
  if (buf.length > MAX_INPUT_BYTES) {
    console.error(
      `Input from ${label} exceeds maximum allowed size (${MAX_INPUT_BYTES} bytes)`
    );
    process.exit(2);
  }
  // Support UTF-16 LE BOM (FF FE) and UTF-16 BE BOM (FE FF) fail-closed
  if (buf.length >= 2 && buf[0] === 0xff && buf[1] === 0xfe) {
    if ((buf.length - 2) % 2 !== 0) {
      console.error(`Truncated UTF-16 LE input in ${label}: odd byte count`);
      process.exit(2);
    }
    const dec = new TextDecoder("utf-16le", { fatal: true, ignoreBOM: false });
    try {
      const str = dec.decode(buf);
      if (str.includes("\u0000")) {
        console.error(`Null code unit not permitted in UTF-16 LE ${label}`);
        process.exit(2);
      }
      return str;
    } catch (err) {
      console.error(`Invalid UTF-16 LE sequence in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  if (buf.length >= 2 && buf[0] === 0xfe && buf[1] === 0xff) {
    if ((buf.length - 2) % 2 !== 0) {
      console.error(`Truncated UTF-16 BE input in ${label}: odd byte count`);
      process.exit(2);
    }
    const dec = new TextDecoder("utf-16be", { fatal: true, ignoreBOM: false });
    try {
      const str = dec.decode(buf);
      if (str.includes("\u0000")) {
        console.error(`Null code unit not permitted in UTF-16 BE ${label}`);
        process.exit(2);
      }
      return str;
    } catch (err) {
      console.error(`Invalid UTF-16 BE sequence in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: false });
  try {
    return decoder.decode(buf);
  } catch (err) {
    console.error(`Invalid UTF-8 byte sequence in ${label}: ${err.message}`);
    process.exit(2);
  }
}

function readTextInput(argPath) {
  let raw;
  const isStdin = argPath === "-" || argPath === "--stdin";
  if (isStdin) {
    try {
      raw = fs.readFileSync(0);
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    return decodeStrictTextBytes(raw, "stdin");
  }
  try {
    raw = fs.readFileSync(argPath);
  } catch (err) {
    console.error(`Failed to read file '${argPath}': ${err.message}`);
    process.exit(2);
  }
  return decodeStrictTextBytes(raw, `'${argPath}'`);
}

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  const buf = Buffer.isBuffer(content) ? content : Buffer.from(content, "utf8");
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, buf);
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  const tmpName = `.slope-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, buf);
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseIntOpt(name, raw) {
  if (!/^-?\d+$/.test(raw)) {
    console.error(`${name} must be an integer, got '${raw}'`);
    process.exit(2);
  }
  const n = Number(raw);
  if (!Number.isSafeInteger(n)) {
    console.error(`${name} out of range: '${raw}'`);
    process.exit(2);
  }
  return n;
}

function parseFloatOpt(name, raw) {
  if (raw.trim() === "" || !Number.isFinite(Number(raw))) {
    console.error(`${name} must be a finite number, got '${raw}'`);
    process.exit(2);
  }
  return Number(raw);
}

function parseArgs(argv) {
  const opts = {
    stdin: false,
    slices: null,
    xc: null,
    yc: null,
    radius: null,
    slip: null,
    noncircular: false,
    fn: "half_sine",
    withGle: false,
    maxPasses: 6,
    offsets: null,
    kvRatio: 0.0,
    covC: 0.2,
    covPhi: 0.1,
    covGamma: 0.05,
    covRu: 0.0,
    samples: 200,
    seed: 20261228,
    method: null,
    noRefine: false,
    search: false,
    minFs: 0.0,
    minMAlpha: 0.2,
    strictNormal: false,
    maxDrop: 0.02,
    minDelta: -1.0e9,
    mode: null,
    title: "",
    out: null,
    exclusive: false,
    positional: [],
  };
  let i = 0;
  function needVal(flag) {
    if (i + 1 >= argv.length) {
      console.error(`Missing value for ${flag}`);
      process.exit(2);
    }
    i += 1;
    return argv[i];
  }
  while (i < argv.length) {
    const a = argv[i];
    if (a === "--stdin") {
      opts.stdin = true;
    } else if (a === "--exclusive") {
      opts.exclusive = true;
    } else if (a === "--no-refine") {
      opts.noRefine = true;
    } else if (a === "--search") {
      opts.search = true;
    } else if (a === "--strict-normal") {
      opts.strictNormal = true;
    } else if (a === "--noncircular") {
      opts.noncircular = true;
    } else if (a === "--with-gle") {
      opts.withGle = true;
    } else if (a === "--slices") {
      opts.slices = parseIntOpt(a, needVal(a));
    } else if (a === "--max-passes") {
      opts.maxPasses = parseIntOpt(a, needVal(a));
    } else if (a === "--samples") {
      opts.samples = parseIntOpt(a, needVal(a));
    } else if (a === "--seed") {
      opts.seed = parseIntOpt(a, needVal(a));
    } else if (a === "--xc") {
      opts.xc = parseFloatOpt(a, needVal(a));
    } else if (a === "--yc") {
      opts.yc = parseFloatOpt(a, needVal(a));
    } else if (a === "--radius") {
      opts.radius = parseFloatOpt(a, needVal(a));
    } else if (a === "--slip") {
      opts.slip = needVal(a);
    } else if (a === "--fn") {
      opts.fn = needVal(a);
    } else if (a === "--offsets") {
      opts.offsets = needVal(a);
    } else if (a === "--kv-ratio") {
      opts.kvRatio = parseFloatOpt(a, needVal(a));
    } else if (a === "--cov-c") {
      opts.covC = parseFloatOpt(a, needVal(a));
    } else if (a === "--cov-phi") {
      opts.covPhi = parseFloatOpt(a, needVal(a));
    } else if (a === "--cov-gamma") {
      opts.covGamma = parseFloatOpt(a, needVal(a));
    } else if (a === "--cov-ru") {
      opts.covRu = parseFloatOpt(a, needVal(a));
    } else if (a === "--method") {
      opts.method = needVal(a);
    } else if (a === "--min-fs") {
      opts.minFs = parseFloatOpt(a, needVal(a));
    } else if (a === "--min-m-alpha") {
      opts.minMAlpha = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-drop") {
      opts.maxDrop = parseFloatOpt(a, needVal(a));
    } else if (a === "--min-delta") {
      opts.minDelta = parseFloatOpt(a, needVal(a));
    } else if (a === "--mode") {
      opts.mode = needVal(a);
    } else if (a === "--title") {
      opts.title = needVal(a);
    } else if (a === "--out") {
      opts.out = needVal(a);
    } else if (a === "-") {
      opts.positional.push("-");
    } else if (a.startsWith("--")) {
      console.error(`Unknown option '${a}'`);
      process.exit(2);
    } else {
      opts.positional.push(a);
    }
    i += 1;
  }
  if (opts.exclusive && !opts.out) {
    console.error("--exclusive requires --out <file>");
    process.exit(2);
  }
  const circFlags = [opts.xc, opts.yc, opts.radius].filter((v) => v !== null).length;
  if (circFlags !== 0 && circFlags !== 3) {
    console.error("--xc, --yc, and --radius must be provided together");
    process.exit(2);
  }
  return opts;
}

function resolveSingleInput(opts) {
  if (opts.stdin && opts.positional.length > 0) {
    console.error("Cannot combine --stdin with a positional input path");
    process.exit(2);
  }
  if (opts.stdin) {
    return readTextInput("--stdin");
  }
  if (opts.positional.length !== 1) {
    console.error("Expected exactly one input file path (or --stdin / '-')");
    process.exit(2);
  }
  return readTextInput(opts.positional[0]);
}

function handleJsonEnvelope(rawJson, opts, customExitCodeFn) {
  let obj;
  try {
    obj = JSON.parse(rawJson);
  } catch (err) {
    console.error(`Internal JSON parse error: ${err.message}`);
    process.exit(2);
  }
  const formatted = JSON.stringify(obj, null, 2) + "\n";
  if (!obj.ok) {
    writeStdoutAndExit(formatted, 2);
    return;
  }
  const code = customExitCodeFn ? customExitCodeFn(obj) : 0;
  if (opts.out) {
    writeFileOutput(opts.out, formatted, opts.exclusive);
  }
  writeStdoutAndExit(formatted, code);
}

function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }

  const cmd = argv[0];
  const opts = parseArgs(argv.slice(1));
  const core = loadCore();

  if (cmd === "analyze") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    const useOverride = opts.xc !== null;
    handleJsonEnvelope(
      core.analyze_json(
        text,
        slices,
        useOverride,
        useOverride ? opts.xc : 0.0,
        useOverride ? opts.yc : 0.0,
        useOverride ? opts.radius : 1.0
      ),
      opts
    );
  } else if (cmd === "gle") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    handleJsonEnvelope(
      core.gle_json(
        text,
        opts.fn,
        slices,
        opts.noncircular || opts.slip !== null,
        opts.slip || ""
      ),
      opts
    );
  } else if (cmd === "noncircular") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : opts.search ? 25 : 30;
    const slip = opts.slip || "";
    if (opts.search) {
      const method = opts.method || "spencer";
      handleJsonEnvelope(
        core.noncircular_search_json(text, slip, method, slices, opts.maxPasses),
        opts
      );
    } else {
      handleJsonEnvelope(core.noncircular_json(text, slip, slices), opts);
    }
  } else if (cmd === "search") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 25;
    const method = opts.method || "bishop";
    handleJsonEnvelope(
      core.search_json(text, method, slices, !opts.noRefine),
      opts
    );
  } else if (cmd === "yield-accel") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    const method = opts.method || "spencer";
    if (opts.noncircular || opts.slip !== null) {
      handleJsonEnvelope(
        core.noncircular_yield_accel_json(
          text,
          opts.slip || "",
          method,
          slices,
          opts.kvRatio
        ),
        opts
      );
    } else {
      handleJsonEnvelope(
        core.yield_accel_json(text, method, slices, opts.kvRatio),
        opts
      );
    }
  } else if (cmd === "drawdown") {
    if (!opts.offsets) {
      console.error("drawdown requires --offsets <d1,d2,...>");
      process.exit(2);
    }
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    if (opts.noncircular || opts.slip !== null) {
      handleJsonEnvelope(
        core.noncircular_drawdown_json(text, opts.slip || "", opts.offsets, slices),
        opts
      );
    } else {
      handleJsonEnvelope(
        core.drawdown_json(text, opts.offsets, slices),
        opts
      );
    }
  } else if (cmd === "reliability") {
    const text = resolveSingleInput(opts);
    const relMode = opts.mode || "fosm";
    const method = opts.method || "bishop";
    const slices = opts.slices !== null ? opts.slices : relMode === "mc" ? 25 : 30;
    handleJsonEnvelope(
      core.reliability_json(
        text,
        relMode,
        method,
        opts.covC,
        opts.covPhi,
        opts.covGamma,
        opts.covRu,
        opts.samples,
        opts.seed,
        slices
      ),
      opts
    );
  } else if (cmd === "benchmarks") {
    if (opts.stdin || opts.positional.length > 0) {
      console.error("benchmarks takes no positional input files");
      process.exit(2);
    }
    const slices = opts.slices !== null ? opts.slices : 30;
    handleJsonEnvelope(core.benchmarks_json(slices), opts);
  } else if (cmd === "audit") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    const rawResp =
      opts.noncircular || opts.slip !== null
        ? core.audit_noncircular_json(
            text,
            opts.slip || "",
            slices,
            opts.minFs,
            opts.minMAlpha,
            opts.strictNormal
          )
        : core.audit_json(
            text,
            slices,
            opts.search,
            opts.minFs,
            opts.minMAlpha,
            opts.strictNormal
          );
    handleJsonEnvelope(
      rawResp,
      opts,
      (obj) => (obj.audit && obj.audit.certified ? 0 : 3)
    );
  } else if (cmd === "diff") {
    if (opts.stdin || opts.positional.length !== 2) {
      console.error("diff requires exactly two file paths: <baseline> <modified>");
      process.exit(2);
    }
    const textA = readTextInput(opts.positional[0]);
    const textB = readTextInput(opts.positional[1]);
    const slices = opts.slices !== null ? opts.slices : 30;
    handleJsonEnvelope(
      core.diff_json(
        textA,
        textB,
        slices,
        opts.search,
        opts.maxDrop,
        opts.minDelta
      ),
      opts,
      (obj) => (obj.diff && obj.diff.within_gate ? 0 : 3)
    );
  } else if (cmd === "render-svg") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    const svgMode = opts.mode || "section";
    let rendered;
    if (opts.noncircular || opts.slip !== null) {
      rendered = core.render_noncircular_svg(
        text,
        opts.slip || "",
        slices,
        opts.withGle,
        opts.title
      );
    } else if (svgMode === "section") {
      rendered = core.render_svg_section(text, slices, opts.search, opts.title);
    } else if (svgMode === "spencer") {
      rendered = core.render_svg_spencer(text, slices, opts.search, opts.title);
    } else {
      console.error(`Invalid --mode '${svgMode}' (expected section or spencer)`);
      process.exit(2);
    }
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.slope.v1",
        mode: opts.noncircular || opts.slip !== null ? "noncircular" : svgMode,
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else if (cmd === "render-html") {
    const text = resolveSingleInput(opts);
    const slices = opts.slices !== null ? opts.slices : 30;
    const rendered =
      opts.noncircular || opts.slip !== null
        ? core.render_noncircular_html(
            text,
            opts.slip || "",
            slices,
            opts.withGle,
            opts.title
          )
        : core.render_html_report(text, slices, opts.search, opts.title);
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.slope.v1",
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else {
    console.error(`Unknown subcommand '${cmd}'. Run --help for usage.`);
    process.exit(2);
  }
}

main();
