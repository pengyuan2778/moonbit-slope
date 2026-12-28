# moonbit-slope (`moonport/slope`)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

Clean-room pure **MoonBit 1.0** (`moonc >= 1.0.0-rc1`, tested on `moonc v1.0.0-rc3+59b6157b9`) **Geotechnical Slope Stability Limit Equilibrium Engine** with zero C FFI and zero third-party runtime dependencies (only `moonbitlang/core`), targeting **JavaScript (`js`)**, **WebAssembly GC (`wasm-gc`)**, and **Native (`native`)**.

> **Pre-Submission Notice**: `moonport/slope` (`https://github.com/moonport/moonbit-slope`) is currently a local pre-submission placeholder namespace. Once bound to a live GitHub & `mooncakes.io` account and published, installation via `moon add` will be enabled under the published namespace.

---

## Core Engineering Capabilities

1. **Fail-Closed Multi-Unit Geotechnical Profile Codec (`types.mbt`, `parser.mbt`)**:
   - Structured `.slope` text format (`SLOPE_V1`) and strict JSON slope model input, both with 1-based line diagnostics, UTF-8 BOM & CRLF handling, and fail-closed rejection of unknown directives/keys, missing `UNITS`, non-monotonic polylines, or non-finite numbers.
   - Exact physical unit normalization: `SI` (`m`, `kPa`, `kN/m³`) and `IMPERIAL` (`ft`, `psf`, `pcf` using exact international foot `0.3048 m` and NIST `1 lbf = 4.4482216152605 N`) yield **`4.441e-16`** $F_s$ drift across all 4 methods.
   - Arbitrary piecewise-linear ground surface, arbitrary multi-layer Mohr-Coulomb soil strata ($c', \varphi', \gamma, \gamma_{\text{sat}}, r_u$) with automatic pinch-out handling, phreatic water table ($u = \gamma_w h_w$), surface strip surcharges, vertical water-filled tension cracks ($z_c, z_w$), and pseudostatic seismic loading ($k_h, k_v$).
2. **Exact Vertical Slice Discretization (`geometry.mbt`)**:
   - Automatic `LeftToRight` / `RightToLeft` sliding-direction detection with `< 1e-12` mirror-symmetry invariance.
   - Exact circle-ground quadratic intersection with upslope tension-crack truncation and 4-panel composite trapezoidal multi-strata weight & centroid integration across soil interfaces and the phreatic surface.
3. **All 4 Classical Limit Equilibrium Methods (`solver.mbt`)**:
   - **Ordinary Method of Slices (Fellenius / Swedish Circle, 1927)**: closed-form moment equilibrium.
   - **Bishop's Simplified Method (1955)**: safeguarded Brent-Dekker root finder with strict Whitman-Bailey $m_\alpha = \cos\alpha + \frac{\sin\alpha \tan\varphi'}{F_s} \ge 0.2$ physical validity guard.
   - **Janbu's Simplified Method (1954) + Official Correction Factor $f_0$ (1956)**: horizontal force equilibrium $F_0$ plus empirical $f_0(d/L, c', \varphi') = 1 + b_1[d/L - 1.4(d/L)^2]$ ($b_1 \in \{0.69, 0.31, 0.50\}$).
   - **Spencer's Rigorous Method (1967)**: nested safeguarded Brent root-finding solving coupled **force equilibrium $F_f(\theta)$** and **moment equilibrium $F_m(\theta)$** simultaneously to $|F_f(\theta^*) - F_m(\theta^*)| < 10^{-12}$, reporting both rigorous $F_s$ and interslice inclination $\theta^*$ plus full interslice force profiles $(E_i, X_i)$ and $F_f(\theta)/F_m(\theta)$ crossover curves.
4. **Global Critical Slip-Circle Optimization (`search.mbt`) & Literature Benchmarks (`benchmarks.mbt`)**:
   - 3D $(x_c, y_c, R)$ grid scan with entry/exit constraints and physical admissibility barriers, followed by continuous **3D Nelder-Mead simplex refinement**.
   - 7 built-in clean-room benchmark profiles re-encoded from factual geometry tables in Fredlund & Krahn (1977) *Can. Geotech. J.* and ACADS Donald & Giam (1989) EX1(a), plus horizontal-drainage remediation and multi-hazard seismic embankment scenarios.
5. **Independent Equilibrium Audit Certificate, Snapshot Diff & Offline Visualization (`audit.mbt`, `viz.mbt`, `sha256.mbt`)**:
   - `audit_analysis()` independently re-integrates slice weights (8-panel quadrature), re-computes Bishop moment residuals, Spencer global Cartesian $(\sum F_x, \sum F_y, \sum M_c)$ residuals, $|F_f - F_m|$ closure, $m_\alpha$ floor, effective normal stress checks, Fellenius $\le$ Bishop ordering, and FIPS 180-4 canonical SHA-256 digests.
   - `diff_analyses()` compares baseline vs remediated slope snapshots ($\Delta F_s$, $\Delta\theta^*$, $\Delta U$) with configurable regression gating.
   - Pure MoonBit offline **Cross-Section SVG** (multi-layer soil hatching, phreatic water line, critical slip circle + slice dividers, $F_s$ center contour grid, 4-method comparison bars), **Spencer $F_f(\theta)$ vs $F_m(\theta)$ Crossover SVG**, and **Self-Contained Offline HTML5 Engineering Report**.

---

## Quick Start

### Build, Test & Verify Across 3 Backends (`moonc >= 1.0.0-rc1`)

```bash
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

### Runnable MoonBit Examples

```bash
moon run cmd/main --target wasm-gc
moon run cmd/audit_suite --target js
moon run cmd/render_section --target wasm-gc > section.svg
moon run cmd/render_report --target js > report.html
```

### Node.js CLI (`tools/slope.cjs`, schema `moonbit.slope.v1`)

```bash
node tools/slope.cjs --help
node tools/slope.cjs benchmarks --slices 30
node tools/slope.cjs analyze examples/fk77_dry.slope
node tools/slope.cjs analyze examples/fk77_dry_imperial.slope
node tools/slope.cjs search --method bishop --slices 30 examples/acads_ex1a.slope
node tools/slope.cjs audit --min-fs 1.20 examples/seismic_embankment.slope
node tools/slope.cjs diff examples/fk77_phreatic.slope examples/fk77_phreatic_drained.slope
node tools/slope.cjs render-svg --mode section --search --out section.svg --exclusive examples/fk77_phreatic.slope
node tools/slope.cjs render-svg --mode spencer --out spencer.svg examples/fk77_dry.slope
node tools/slope.cjs render-html --out report.html examples/seismic_embankment.slope
```

Deterministic CLI exit codes: `0` = pass/certified/within gate; `2` = usage, I/O, UTF-8, exclusive collision, parse, or convergence error; `3` = audit certification failed or diff regression gate failed.

---

## Verified Benchmark Results & Performance (`moonc v1.0.0-rc3+59b6157b9`)

All 7 benchmarks (`num_slices = 30`) cross-validated against an independent Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) oracle (`verification/verify_oracle.py`):

| Benchmark | Fellenius $F_s$ | Bishop $F_s$ | Janbu $f_0 F_0$ | Spencer $F_s$ | Spencer $\theta^*$ | Max Oracle Err | Audit |
|---|---:|---:|---:|---:|---:|---:|:---:|
| `fk77_dry` | `1.9162` | `2.0692` | `2.0113` | `2.0655` | `14.20°` | `4.44e-16` | PASS |
| `fk77_weak_layer` | `1.2341` | `1.3151` | `1.3640` | `1.3134` | `8.54°` | `1.78e-15` | PASS |
| `fk77_phreatic` | `1.4371` | `1.5827` | `1.5618` | `1.5832` | `12.60°` | `2.66e-15` | PASS |
| `fk77_phreatic_drained` | `1.6984` | `1.8418` | `1.8117` | `1.8402` | `13.33°` | `1.65e-13` | PASS |
| `acads_ex1a` (default circle) | `0.9484` | `0.9856` | `0.9874` | `0.9846` | `23.25°` | `7.77e-16` | PASS |
| `high_ru` ($r_u = 0.35$) | `1.4389` | `1.5984` | `1.5519` | `1.5979` | `13.55°` | `4.77e-14` | PASS |
| `seismic_embankment` | `1.0918` | `1.2013` | `1.1571` | `1.2002` | `22.99°` | `1.72e-13` | PASS |

- **ACADS EX1(a) Global Critical Search**: Bishop $F_s = \mathbf{0.9888}$, Spencer $F_s = \mathbf{0.9881}$ (Nelder-Mead refined; Donald & Giam 1989 referee $\approx 1.00$).
- **Release Benchmark (`tools/bench_perf.py`, `cmd/audit_suite`, 5-run median)**: **JS `89.00 ms`**, **Wasm-GC `51.80 ms`**, **Native `47.66 ms`**.

See [VALIDATION.md](VALIDATION.md), [README.mbt.md](README.mbt.md), [SOURCES.md](SOURCES.md), [NOTICE](NOTICE), and [PROPOSAL.md](PROPOSAL.md) for complete documentation.

---

## License

Licensed under the verbatim OSI **Apache License, Version 2.0** ([LICENSE](LICENSE), LF SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
