# moonbit-slope (`moonport/slope`)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)
[![MoonBit 1.0](https://img.shields.io/badge/MoonBit-moonc%20v1.0.0--rc3-purple.svg)](VALIDATION.md)
[![Targets: JS | Wasm-GC | Native](https://img.shields.io/badge/Targets-JS%20%7C%20Wasm--GC%20%7C%20Native-teal.svg)](VALIDATION.md)

Clean-room pure **MoonBit 1.0** (`moonc >= 1.0.0-rc1`, verified on `moonc v1.0.0-rc3+59b6157b9`) **Geotechnical Slope Stability Limit Equilibrium Engine** supporting both **circular** and **arbitrary non-circular / composite piecewise-linear slip surfaces**, **Newmark seismic yield acceleration ($k_y$)**, **water-table drawdown sweeps**, **global critical slip-circle optimization**, **independent static equilibrium audit certificates**, and **offline SVG/HTML5 geotechnical engineering reports** — with **zero C FFI** and **zero third-party runtime dependencies** (only `moonbitlang/core`).

> **Pre-Submission Notice**: `moonport/slope` (`https://github.com/moonport/moonbit-slope`) is currently a local pre-submission placeholder namespace. Once bound to a live GitHub & `mooncakes.io` account and published via `moon publish`, installation via `moon add` will be enabled under the published namespace.

---

## Key Capabilities

- **All 4 Classical Limit Equilibrium Methods (Circular) + Generalized Non-Circular / Composite Solver**:
  - **Ordinary Method of Slices (Fellenius / Swedish Circle, 1927)**: closed-form moment equilibrium.
  - **Bishop's Simplified Method (1955)**: safeguarded Brent-Dekker root finder with strict Whitman–Bailey (1967) $m_\alpha = \cos\alpha + \frac{\sin\alpha\tan\varphi'}{F_s} \ge 0.2$ physical guard.
  - **Janbu's Simplified Method (1954) + Official Correction Factor $f_0$ (1956)**: horizontal force equilibrium $F_0$ plus empirical $f_0(d/L, c', \varphi') = 1 + b_1[d/L - 1.4(d/L)^2]$ ($b_1 \in \{0.69, 0.31, 0.50\}$) on both circular and non-circular slip surfaces.
  - **Spencer's Rigorous Method (1967 / 1973)**: nested safeguarded Brent root-finding simultaneously solving coupled force equilibrium $F_f(\theta)$ and moment equilibrium $F_m(\theta)$ on both circular and arbitrary non-circular/composite polygonal slip surfaces, reporting rigorous $F_s$, interslice inclination $\theta^*$, interslice force profiles $(E_i, X_i)$, full $F_f(\theta)/F_m(\theta)$ crossover curves, and direct shifted-origin moment invariance (`< 1e-11`).
- **Complete 2D Multi-Layer Geotechnical Physics**:
  - Arbitrary piecewise-linear ground surface polylines with automatic `LeftToRight` / `RightToLeft` sliding-direction detection (`< 1e-12` mirror-symmetry invariance).
  - Arbitrary multi-layer Mohr-Coulomb strata ($c', \varphi', \gamma, \gamma_{\text{sat}}, r_u$) with automatic slope-face pinch-out resolution and 4-panel composite trapezoidal column weight & vertical centroid integration.
  - Hydrostatic phreatic water tables ($u = \gamma_w h_w$), pore-pressure ratio ($r_u$), strip surface surcharges ($q$), upslope vertical water-filled tension cracks ($z_c, z_w$), and pseudostatic seismic loading ($k_h, k_v$).
- **Seismic & Hydrogeologic Design Tools**:
  - **Newmark Yield Acceleration Solver (`solve_yield_acceleration`)**: bracketed Brent root-finding solving for exact horizontal seismic coefficient $k_y$ where $F_s(k_h = k_y) = 1.0$ (`|F_s(k_y) - 1.0| < 1e-13`), with optional coupled vertical seismic ratio $k_v = r \cdot k_h$.
  - **Water-Table Drawdown Sensitivity Sweep (`sweep_water_table`)**: evaluates multi-offset groundwater lowering/rise curves with automatic monotonicity and per-offset audit certification.
  - **Global Critical Slip-Circle Optimization (`search_critical_circle`)**: 3D $(x_c, y_c, R)$ grid scan with optional entry/exit bounds + continuous **3D Nelder-Mead simplex refinement**, generating full circle-center $F_s$ contour grids.
- **Fail-Closed Parsing, Encoding & Unit Invariance**:
  - Structured `.slope` (`SLOPE_V1`) text and strict JSON model parsing with 1-based line diagnostics and zero silent ignore arms.
  - Pure-MoonBit `parse_slope_bytes(Bytes)` supporting **UTF-8**, **UTF-8 BOM**, **UTF-16 LE BOM (`FF FE`)**, and **UTF-16 BE BOM (`FE FF`)** + CRLF/LF (`< 1e-15` $F_s$ invariance), failing closed on invalid UTF-8, overlong sequences, truncated UTF-16, unpaired surrogates, or NUL code units.
  - Exact `SI` (`m`, `kPa`, `kN/m³`) ↔ `IMPERIAL` (`ft`, `psf`, `pcf`) unit normalization (**`4.441e-16`** $F_s$ drift).
- **Independent Audit Certificate, Snapshot Diff & Offline Engineering Reports**:
  - `audit_analysis()` & `audit_noncircular()` independently re-integrate slice masses (8-panel quadrature), re-verify Bishop $m_\alpha$ & moment balance, Spencer Cartesian $(\sum F_x, \sum F_y, \sum M_c)$ balance & shifted-origin invariance, effective normal-stress admissibility, Fellenius $\le$ Bishop ordering, and pure-MoonBit FIPS 180-4 SHA-256 canonical digests.
  - `diff_analyses()` compares baseline vs remediated slope snapshots ($\Delta F_s$, $\Delta\theta^*$, $\Delta U$) for CI regression gates.
  - Pure-MoonBit offline **Cross-Section SVG**, **Spencer $F_f(\theta)$ vs $F_m(\theta)$ Crossover SVG**, and **Self-Contained Offline HTML5 Geotechnical Report**.

---

## Module Architecture

| Path | Responsibility | Key Public Exports |
|---|---|---|
| `types.mbt` | SI-normalized domain structs, enums, constants, `SlopeError`, `#derive(ToJson)` | `SlopeProfile`, `SoilLayer`, `SlipCircle`, `StabilityAnalysis`, `NonCircularAnalysis`, `YieldAccelerationResult`, `DrawdownSweepResult`, `SlopeAuditCertificate`, `SlopeDiffReport` |
| `sha256.mbt` | Pure-MoonBit FIPS PUB 180-4 SHA-256 digester | `sha256_bytes_hex`, `sha256_string_hex` |
| `parser.mbt` | Fail-closed `.slope` / JSON / raw `Bytes` (UTF-8, UTF-16 LE/BE BOM) codec & validator | `parse_slope`, `parse_slope_bytes`, `serialize_slope`, `validate_profile` |
| `geometry.mbt` | Polyline interpolation, multi-strata pinch-out integration, circular discretization | `eval_polyline`, `layer_index_at`, `integrate_slice_weight`, `slice_circle` |
| `solver.mbt` | Safeguarded Brent-Dekker solver & all 4 circular Limit Equilibrium solvers | `solve_fellenius`, `solve_bishop`, `solve_janbu`, `solve_spencer`, `analyze_circle` |
| `noncircular.mbt` | Arbitrary piecewise-linear / composite slip discretization, Janbu + $f_0$, generalized Spencer (1967/1973), & origin-invariant audit | `slice_noncircular`, `solve_janbu_noncircular`, `solve_spencer_noncircular`, `analyze_noncircular`, `audit_noncircular` |
| `sensitivity.mbt` | Newmark seismic yield acceleration ($k_y$) & water-table drawdown sweeps | `solve_yield_acceleration`, `sweep_water_table` |
| `search.mbt` | 3D $(x_c, y_c, R)$ critical circle grid sweep + continuous Nelder-Mead simplex refinement | `default_search_bounds`, `search_critical_circle` |
| `benchmarks.mbt` | 7 literature/engineering benchmark profiles + Fredlund & Krahn composite slip surface + Imperial twin | `benchmark_fk77_dry`, `benchmark_fk77_weak_layer`, `benchmark_fk77_composite_slip`, `benchmark_fk77_phreatic`, `benchmark_fk77_phreatic_drained`, `benchmark_acads_ex1a`, `benchmark_high_ru`, `benchmark_seismic_embankment`, `benchmark_by_name`, `benchmark_names` |
| `audit.mbt` | Independent equilibrium certification & baseline-vs-remediated snapshot diff gate | `audit_analysis`, `diff_analyses`, `default_audit_config` |
| `viz.mbt` | Offline SVG cross-section (strata hatches, phreatic line, slices, $F_s$ center grid, 4-method bars), Spencer curve SVG & HTML5 report | `render_cross_section_svg`, `render_spencer_curve_svg`, `render_report_html` |
| `js/api.mbt` | Node.js CJS foreign-library bindings (`schema: "moonbit.slope.v1"`) | `analyze_json`, `noncircular_json`, `search_json`, `yield_accel_json`, `drawdown_json`, `benchmarks_json`, `audit_json`, `diff_json`, `render_svg_section`, `render_svg_spencer`, `render_html_report` |
| `tools/slope.cjs` | Production Node.js CLI with 10 subcommands, `--stdin`/`-`, `--out --exclusive`, UTF-8/UTF-16 BOM, exit codes `0`/`2`/`3` | CLI entry point |
| `cmd/*` | 4 runnable MoonBit executables (`main`, `audit_suite`, `render_section`, `render_report`) | Cross-backend runnable demos |
| `examples/public_consumer/` | Standalone external MoonBit package consumer verified on `js`, `wasm-gc`, `native` | End-to-end public API consumer |
| `verification/verify_oracle.py` | Offline Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) oracle & 3-backend parity harness | Offline validation only (never bundled) |

---

## Governing Limit Equilibrium Formulations

For vertical slice $i$ of width $b_i$, base inclination $\alpha_i$ (signed positive in the sliding direction so $s = +1$ for `RightToLeft` and $s = -1$ for `LeftToRight`), base length $l_i = b_i/\cos\alpha_i$, effective vertical load $W_{\text{eff},i} = (1 + k_v) W_i + Q_i$, horizontal seismic inertia $F_{h,i} = k_h W_i$ at centroid $y_{\text{cg},i}$, base pore force $U_i = u_i l_i$, and upslope tension crack water thrust $P_c = \frac{1}{2}\gamma_w z_w^2$:

1. **Fellenius (OMS)**:
   $$F_{\text{OMS}} = \frac{R\sum_i \left[c_i l_i + (W_{\text{eff},i}\cos\alpha_i - F_{h,i}\sin\alpha_i - U_i)\tan\varphi_i\right]}{R\sum_i W_{\text{eff},i}\sin\alpha_i + \sum_i F_{h,i}(y_c - y_{\text{cg},i}) + P_c a_c}$$
2. **Bishop's Simplified (1955)** with $m_{\alpha,i}(F) = \cos\alpha_i + \frac{\sin\alpha_i\tan\varphi_i}{F} \ge 0.2$:
   $$F_{\text{Bishop}} = \frac{R\sum_i \frac{c_i b_i + (W_{\text{eff},i} - u_i b_i)\tan\varphi_i}{m_{\alpha,i}(F_{\text{Bishop}})}}{R\sum_i W_{\text{eff},i}\sin\alpha_i + \sum_i F_{h,i}(y_c - y_{\text{cg},i}) + P_c a_c}$$
3. **Janbu's Simplified (1954) + Official $f_0$ (1956)** (both circular and non-circular):
   $$F_0 = \frac{\sum_i \frac{c_i b_i + (W_{\text{eff},i} - u_i b_i)\tan\varphi_i}{m_{\alpha,i}(F_0)\cos\alpha_i}}{\sum_i (W_{\text{eff},i}\tan\alpha_i + F_{h,i}) + P_c}, \qquad F_{\text{Janbu}} = f_0 F_0, \quad f_0 = 1 + b_1\left[\frac{d}{L} - 1.4\left(\frac{d}{L}\right)^2\right]$$
4. **Spencer's Rigorous Method (1967 / 1973)** (circular and arbitrary non-circular / composite polygonal slip surfaces):
   With parallel interslice forces inclined at constant angle $\theta$ ($X_i = E_i\tan\theta$), slice interslice resultant $Q_i(F, \theta)$ satisfies exact 2D slice equilibrium, and $(F^*, \theta^*)$ solves simultaneous global force and moment equilibrium about any 2D origin $(x_0, y_0)$:
   $$\Phi_f(F^*, \theta^*) = \sum_i Q_i(F^*, \theta^*) = 0, \qquad \Phi_m(F^*, \theta^*) = \sum_i Q_i(F^*, \theta^*)(v_i\cos\theta^* + u_i\sin\theta^*) + \Delta M_{\text{ext}} = 0$$
   - At $\theta = 0$, $F_m(0) \equiv F_{\text{Bishop}}$ and $F_f(0) \equiv F_{\text{Janbu},0}$ identically (`< 1e-11`, verified in `invariants_wbtest.mbt`).
   - On non-circular slip surfaces, shifting $(x_0, y_0)$ by $(+100\text{ m}, +50\text{ m})$ preserves $\Phi_m = 0$ to **`< 1e-11`** (`moment_origin_invariance_err`).

---

## Input Format (`.slope` Text & Strict JSON)

Every `.slope` file declares an explicit `SLOPE_V1` header and mandatory `UNITS SI` or `UNITS IMPERIAL` directive (exact NIST/ISO 80000 scaling: $1\text{ ft} = 0.3048\text{ m}$, $1\text{ lbf} = 4.4482216152605\text{ N}$). Unknown directives, unknown keys, missing `UNITS`, non-monotonic $x$, or non-finite values fail closed with 1-based line diagnostics:

```text
SLOPE_V1
NAME Highway Embankment Seismic Check
UNITS SI
SEISMIC 0.15 0.05
TENSION_CRACK 1.5 0.75
CIRCLE 31.0 30.0 22.0
SURCHARGE Highway Traffic | 4.0 18.0 20.0

GROUND
  0.0 20.0
  18.0 20.0
  38.0 10.0
  58.0 10.0
END

LAYER Compacted Fill | c=22.0 phi=28.0 gamma=19.0 gamma_sat=20.5 ru=0.0 color=#d9b88c
END

LAYER Alluvial Clay Foundation | c=18.0 phi=22.0 gamma=18.5 gamma_sat=19.8 ru=0.0 color=#a88d71
  0.0 11.5
  58.0 11.5
END

WATER_TABLE
  0.0 15.0
  18.0 14.2
  38.0 10.0
  58.0 10.0
END
```

Strict JSON models (`{ "name": ..., "units": "SI" | "IMPERIAL", "ground": [...], "layers": [...] }`) are auto-detected by `parse_slope` and `parse_slope_bytes`.

---

## MoonBit Public API Quickstart

See [README.mbt.md](README.mbt.md) for **6 executable `mbt check` documentation tests** verified by `moon test` on all 3 backends.

```moonbit
// 1. Circular 4-method analysis + independent audit certificate
let prof = @slope.benchmark_fk77_dry()
let circ = prof.default_circle.unwrap_or({ xc: 18.288, yc: 27.432, radius: 24.384 })
match @slope.analyze_circle(prof, circ, num_slices=30) {
  Ok(an) => {
    let cert = @slope.audit_analysis(prof, an)
    // an.fellenius.fs = 1.9162, an.bishop.fs = 2.0692, an.spencer.fs = 2.0655 (theta* = 14.20 deg)
    let _ = cert.certified
  }
  Err(e) => println(e.message())
}

// 2. Non-circular composite slip surface along thin weak clay seam
let weak = @slope.benchmark_fk77_weak_layer()
let comp = @slope.benchmark_fk77_composite_slip()
match @slope.analyze_noncircular(weak, comp, num_slices=30) {
  Ok(nc) => {
    // nc.janbu.corrected_fs = 1.4141, nc.spencer.fs = 1.3933 (theta* = 10.20 deg)
    let _ = @slope.audit_noncircular(weak, nc).certified
  }
  Err(e) => println(e.message())
}

// 3. Newmark seismic yield acceleration k_y where Spencer F_s(k_y) == 1.0
let wet = @slope.benchmark_fk77_phreatic()
let cw = { xc: 18.288, yc: 27.432, radius: 24.384 }
let _ = @slope.solve_yield_acceleration(wet, cw, method_kind=Spencer) // ky = 0.227032

// 4. Water-table drawdown sensitivity sweep
let _ = @slope.sweep_water_table(wet, cw, [-4.0, -2.0, 0.0, 1.0, 2.0])
```

---

## Build, Test & Runnable Commands

### Compile & Test Across All 3 Backends (`moonc >= 1.0.0-rc1`)

```bash
python3 tools/check-moonc-version.py
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn
```

### Runnable MoonBit Executables (`cmd/*`)

```bash
moon run cmd/main --target wasm-gc
moon run cmd/audit_suite --target js
moon run cmd/render_section --target wasm-gc > section.svg
moon run cmd/render_report --target js > report.html
```

### Node.js CLI Reference (`tools/slope.cjs`, schema `moonbit.slope.v1`)

| Subcommand | Example Command | Key Output / Behavior |
|---|---|---|
| `analyze` | `node tools/slope.cjs analyze examples/fk77_dry.slope` | 4-method $F_s$, Spencer $\theta^*$, slice table, & audit JSON (`exit 0`) |
| `noncircular` | `node tools/slope.cjs noncircular --slip fk77_composite examples/fk77_weak_layer.slope` | Non-circular Janbu $f_0 F_0$ (`1.4141`), Spencer $F_s$ (`1.3933`), origin-invariance `< 1e-11` |
| `search` | `node tools/slope.cjs search --method bishop --slices 30 examples/acads_ex1a.slope` | Global critical circle via grid + Nelder-Mead (`Bishop 0.9888`, `Spencer 0.9881`) |
| `yield-accel` | `node tools/slope.cjs yield-accel --method spencer examples/fk77_phreatic.slope` | Newmark yield acceleration `ky = 0.227032` (`|Fs(ky) - 1.0| = 1.82e-14`) |
| `drawdown` | `node tools/slope.cjs drawdown --offsets -4,-2,0,1,2 examples/fk77_phreatic.slope` | Monotonic drawdown sensitivity curve across 5 water-table offsets |
| `benchmarks` | `node tools/slope.cjs benchmarks --slices 30` | All 7 built-in literature benchmarks with equilibrium certification |
| `audit` | `node tools/slope.cjs audit --strict-normal --min-fs 1.15 examples/seismic_embankment.slope` | Independent equilibrium audit (`exit 0` certified; `exit 3` violation) |
| `diff` | `node tools/slope.cjs diff examples/fk77_phreatic.slope examples/fk77_phreatic_drained.slope` | Remediation $\Delta F_s = +0.2570$ (+16.23%, `exit 0`); regression exits `3` |
| `render-svg` | `node tools/slope.cjs render-svg --mode section --search --out section.svg --exclusive examples/fk77_phreatic.slope` | Atomic write of offline 2D cross-section SVG (or `--mode spencer`) |
| `render-html` | `node tools/slope.cjs render-html --out report.html examples/seismic_embankment.slope` | Self-contained offline HTML5 geotechnical stability report |

All file-taking subcommands support `--stdin` / `-`, UTF-8 (with/without BOM), UTF-16 LE/BE BOM, and `--out <file> [--exclusive]` atomic publishing. Exit codes: `0` pass/certified, `2` usage/IO/encoding/parse/convergence error, `3` audit or diff gate failure.

---

## Independent SciPy Oracle Verification & 3-Backend Performance

Every solver mode is cross-validated against an independent Python 3 + NumPy + `scipy.optimize.brentq` solver (`verification/verify_oracle.py`) on `moonc v1.0.0-rc3+59b6157b9`:

| Verification Case | Fellenius $F_s$ | Bishop $F_s$ | Janbu $f_0 F_0$ | Spencer $F_s$ | Spencer $\theta^*$ | Max Oracle Err | Status |
|---|---:|---:|---:|---:|---:|---:|:---:|
| `fk77_dry.slope` (circular) | `1.9162` | `2.0692` | `2.0113` | `2.0655` | `14.20°` | `4.44e-16` | PASS |
| `fk77_weak_layer.slope` (circular) | `1.2341` | `1.3151` | `1.3640` | `1.3134` | `8.54°` | `1.78e-15` | PASS |
| `fk77_weak_layer.slope` (**non-circular composite**) | — | — | `1.4141` | `1.3933` | `10.20°` | `1.65e-13` | PASS |
| `fk77_phreatic.slope` (circular) | `1.4371` | `1.5827` | `1.5618` | `1.5832` | `12.60°` | `2.66e-15` | PASS |
| `fk77_phreatic_drained.slope` (circular) | `1.6984` | `1.8418` | `1.8117` | `1.8402` | `13.33°` | `1.65e-13` | PASS |
| `acads_ex1a.slope` (default / critical search) | `0.9484` | `0.9856` / `0.9888` | `0.9874` | `0.9846` / `0.9881` | `23.25°` | `7.77e-16` | PASS |
| `high_ru.slope` ($r_u = 0.35$) | `1.4389` | `1.5984` | `1.5519` | `1.5979` | `13.55°` | `4.77e-14` | PASS |
| `seismic_embankment.slope` (multi-hazard) | `1.0918` | `1.2013` | `1.1571` | `1.2002` | `22.99°` | `1.72e-13` | PASS |
| Newmark Yield $k_y$ (`fk77_dry` / `fk77_phreatic`) | — | — | — | `ky=0.4225` / `0.2270` | — | `2.03e-14` | PASS |
| Water-Table Drawdown Sweep (5 offsets) | — | — | — | monotone `[-4..+2 m]` | — | `1.24e-13` | PASS |
| SI vs Imperial & UTF-16 LE/BE BOM Invariance | — | — | — | exact parity | — | `4.44e-16` | PASS |

### Measured 3-Backend Release Timings (`tools/bench_perf.py`)

Workload: end-to-end Release `cmd/audit_suite` (7 benchmarks × 30 slices × all 4 LEM solvers including nested Brent Spencer + 8-panel quadrature audit + FIPS 180-4 SHA-256, 1 warmup + 5-run median on Windows x64, `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime | 5-Run Median | Minimum | 3-Backend Parity |
|---|---|---:|---:|:---:|
| **JS (`--target js --release`)** | Node.js `v24.18.0` | **77.46 ms** | 69.15 ms | `1.03e-13` |
| **Wasm-GC (`--target wasm-gc --release`)** | `moonrun 0.1.20261218` | **42.19 ms** | 39.67 ms | `1.03e-13` |
| **Native (`--target native --release`)** | Native x64 binary | **31.06 ms** | 29.68 ms | `1.03e-13` |

---

## Scope: In-Spec Core vs Out-of-Spec Non-Goals

- **In-Spec Core Scope (Implemented & Verified)**:
  - Complete 2D circular limit equilibrium (Fellenius, Bishop Simplified + $m_\alpha$ guard, Janbu Simplified + $f_0$, rigorous Spencer's Method) AND generalized non-circular / composite piecewise-linear limit equilibrium (Janbu Simplified + $f_0$ and rigorous origin-invariant Spencer's Method).
  - Multi-layer Mohr-Coulomb strata with pinch-outs, phreatic water tables, pore-pressure ratio $r_u$, strip surcharges, water-filled tension cracks, pseudostatic seismic $(k_h, k_v)$, Newmark yield acceleration $k_y$, water-table drawdown sweeps, global critical slip-circle search (grid + Nelder-Mead), SI/Imperial invariance, UTF-8/UTF-16 BOM raw bytes parsing, audit certificates, diff gates, and offline SVG/HTML reporting.
- **Out-of-Spec Non-Goals**:
  - 3D anisotropic column limit equilibrium; continuum finite-element strength-reduction (SSR-FEM) or elastoplastic constitutive modeling (Cam-Clay / Hardening Soil); transient unsaturated Richards-equation seepage CFD; desktop CAD GUI editors and reverse-engineering of proprietary encrypted commercial formats (`.gsz` / `.slmd`).

---

## Documentation & License

- [VALIDATION.md](VALIDATION.md) — Full test matrix (`61 / 61` × 3 backends), SciPy oracle receipts, negative-control audit receipts, and Release timings.
- [README.mbt.md](README.mbt.md) — 6 executable MoonBit `mbt check` documentation tests.
- [SOURCES.md](SOURCES.md) & [NOTICE](NOTICE) — 3-tier provenance audit and clean-room literature citations.
- [PROPOSAL.md](PROPOSAL.md) — Full 8-section MoonBit Hackathon 2026 proposal.
- [LICENSE](LICENSE) — Verbatim OSI **Apache License, Version 2.0** (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
