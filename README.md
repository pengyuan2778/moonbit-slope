# moonbit-slope (`pengyuan2778/slope`)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)
[![MoonBit 1.0](https://img.shields.io/badge/MoonBit-moonc%20v1.0.0--rc3-purple.svg)](VALIDATION.md)
[![Targets: JS | Wasm-GC | Native](https://img.shields.io/badge/Targets-JS%20%7C%20Wasm--GC%20%7C%20Native-teal.svg)](VALIDATION.md)

Clean-room pure **MoonBit 1.0** (`moonc >= 1.0.0-rc3`, verified on `moonc v1.0.0-rc3+59b6157b9`) **2D Geotechnical Slope Stability Limit Equilibrium & Reliability Engine** implementing all **5 classical Limit Equilibrium methods** (**Fellenius / OMS**, **Bishop Simplified**, **Janbu Simplified + $f_0$**, **Spencer's Rigorous Method**, and **Morgenstern-Price / GLE**) across both **circular** and **arbitrary non-circular / composite piecewise-linear slip surfaces**, with **critical circular & non-circular optimization**, **Newmark seismic yield acceleration ($k_y$)**, **water-table drawdown sweeps**, **Duncan (2000) FOSM & deterministic SplitMix64 Monte Carlo probabilistic reliability ($\beta, P_f$)**, **hardened independent static equilibrium audit certificates**, and **offline SVG/HTML5 engineering reports** — with **zero C FFI** and **zero third-party runtime dependencies** (only `moonbitlang/core`).

> **Install & Live Publication**: Published on `mooncakes.io` as [`pengyuan2778/slope@0.1.2`](https://mooncakes.io/docs/pengyuan2778/slope) (`moon add pengyuan2778/slope` / `moon add pengyuan2778/slope@0.1.2`). Official repository: [`https://github.com/pengyuan2778/moonbit-slope`](https://github.com/pengyuan2778/moonbit-slope) (green GitHub Actions CI on `moonc >= 1.0.0-rc3`, covering 3-backend debug & `--release` tests).

---

## Feature Matrix

| Capability / Standard Method | Circular | Non-Circular / Composite | CLI Subcommand | SciPy Oracle / Audit Status |
|---|:---:|:---:|---|---|
| **Fellenius / OMS (1927)** | Yes | — | `analyze`, `benchmarks` | `<= 1.72e-13` vs SciPy, certified |
| **Bishop's Simplified (1955) + $m_\alpha \ge 0.2$ Guard** | Yes | — | `analyze`, `search`, `audit` | `<= 1.72e-13` vs SciPy, P0-5 fail-closed |
| **Janbu's Simplified (1954) + Official $f_0$ (1956)** | Yes | Yes | `analyze`, `noncircular` | `<= 1.65e-13` vs SciPy, independent audit |
| **Spencer's Rigorous Method (1967 / 1973)** | Yes | Yes | `analyze`, `noncircular` | `<= 1.72e-13` vs SciPy, origin inv `< 1e-11` |
| **Morgenstern-Price (1965) / GLE (`Constant` / `HalfSine` / `ClippedSine` / `Trapezoidal`)** | Yes | Yes | `gle` (`--noncircular`) | **`<= 8.88e-15`** vs SciPy, `Constant == Spencer` |
| **Critical Slip Optimization (Grid + Nelder-Mead / Multi-Scale Vertex)** | Yes | Yes | `search`, `noncircular --search` | ACADS `0.9888` / weak seam `2.2372 -> 1.2280` |
| **Newmark Seismic Yield Acceleration ($k_y$)** | Yes | Yes | `yield-accel` (`--noncircular`) | `<= 2.03e-14` circular / **`5.00e-16`** composite |
| **Water-Table Drawdown Sensitivity Sweep** | Yes | Yes | `drawdown` (`--noncircular`) | `1.24e-13` vs SciPy, monotonic check |
| **Probabilistic Reliability (Duncan 2000 FOSM & SplitMix64 Monte Carlo)** | Yes | — | `reliability` (`--mode fosm\|mc`) | **`1.78e-15`** FOSM vs SciPy, 3-backend identical |
| **Multi-Unit (`SI`↔`IMPERIAL`), Native `SLIP_SURFACE`, UTF-8/UTF-16 BOM & 16 MiB Guard** | Yes | Yes | All file subcommands | `4.44e-16` unit drift, `< 1e-15` BOM drift |
| **Hardened `NaN`-Proof Audit Certificate, Remediation Diff & Offline SVG/HTML5** | Yes | Yes | `audit`, `diff`, `render-svg`, `render-html` | FIPS 180-4 SHA-256 + atomic `--out --exclusive` |

---

## Key Capabilities

- **All 5 Classical Limit Equilibrium Methods (Fredlund & Krahn 1977 Suite) — Circular & Non-Circular**:
  - **Ordinary Method of Slices (Fellenius / Swedish Circle, 1927)**: closed-form moment equilibrium.
  - **Bishop's Simplified Method (1955)**: safeguarded Brent-Dekker root finder (`brent_root`) with strict Whitman–Bailey (1967) $m_\alpha = \cos\alpha + \frac{\sin\alpha\tan\varphi'}{F_s} \ge 0.2$ physical guard.
  - **Janbu's Simplified Method (1954) + Official Correction Factor $f_0$ (1956)**: horizontal force equilibrium $F_0$ plus empirical $f_0(d/L, c', \varphi') = 1 + b_1[d/L - 1.4(d/L)^2]$ ($b_1 \in \{0.69, 0.31, 0.50\}$) on both circular and non-circular slip surfaces.
  - **Spencer's Rigorous Method (1967 / 1973)**: simultaneous force equilibrium $F_f(\theta)$ and moment equilibrium $F_m(\theta)$ on circular and arbitrary non-circular/composite polygonal slip surfaces, with direct shifted-origin moment invariance (`< 1e-11`).
  - **Morgenstern-Price (1965) / Generalized Limit Equilibrium (GLE)**: exact interslice force marching ($X_i = \lambda f(\xi_i) E_i$, $E_0 = E_n = 0$) supporting `Constant` (exact Spencer reduction `< 1e-11`), `HalfSine` ($f(\xi) = \sin(\pi\xi)$), `ClippedSine`, and `Trapezoidal` shear functions on BOTH circular and non-circular slip surfaces, with independent `audit_morgenstern_price*` certification and `< 8.88e-15` agreement vs SciPy `brentq`.
- **Complete 2D Multi-Layer Geotechnical Physics & Native `SLIP_SURFACE` Format**:
  - Arbitrary piecewise-linear ground polylines with automatic `LeftToRight` / `RightToLeft` sliding-direction detection (`< 1e-12` mirror-symmetry invariance).
  - Arbitrary multi-layer Mohr-Coulomb strata ($c', \varphi', \gamma, \gamma_{\text{sat}}, r_u$) with automatic slope-face pinch-out resolution and composite trapezoidal column weight & centroid integration.
  - Hydrostatic phreatic water tables ($u = \gamma_w h_w$), pore-pressure ratio ($r_u$), strip surface surcharges ($q$), upslope vertical water-filled tension cracks ($z_c, z_w$), and pseudostatic seismic loading ($k_h, k_v$).
  - Native `SLIP_SURFACE ... END` block in `.slope` (`SLOPE_V1`) and `"slip_surface"` in strict JSON with exact `SI` ↔ `IMPERIAL` unit scaling (`< 1e-12` drift).
- **Critical Search, Seismic Yield, Hydrogeologic Drawdown & Probabilistic Reliability**:
  - **Global Critical Slip-Circle Search (`search_critical_circle`)**: 3D $(x_c, y_c, R)$ grid scan with optional entry/exit bounds + continuous **3D Nelder-Mead simplex refinement**.
  - **Critical Non-Circular / Composite Slip Optimizer (`search_critical_noncircular`)**: multi-scale alternating vertex coordinate search pulling interior & ground-snapped endpoints onto weak seams (e.g., drops `fk77_weak_layer` Spencer $F_s$ from `2.2372` to `1.2280` in 93 evaluations while maintaining certified equilibrium).
  - **Newmark Yield Acceleration (`solve_yield_acceleration`, `solve_yield_acceleration_noncircular`)**: solves $F_s(k_h = k_y) = 1.0$ on circular & non-circular slips (`|ky_err| <= 2.03e-14`), with optional coupled vertical ratio $k_v = r \cdot k_h$.
  - **Water-Table Drawdown Sweeps (`sweep_water_table`, `sweep_water_table_noncircular`)**: multi-offset groundwater lowering/rise curves with automatic monotonicity & per-offset audit certification.
  - **Probabilistic Reliability (`analyze_reliability_fosm`, `analyze_reliability_mc`, `normal_cdf`)**: Duncan (2000) First-Order Second-Moment ($\pm 1\sigma$ normal & lognormal $\beta$, $P_f$, parameter variance shares, `< 1.78e-15` vs SciPy) plus deterministic SplitMix64 + Box-Muller lognormal Monte Carlo simulation (identical across `js`, `wasm-gc`, and `native`).
- **Fail-Closed Parsing, Hardened Equilibrium Audit & Offline Reporting**:
  - Pure-MoonBit `parse_slope_bytes(Bytes)` supporting **UTF-8**, **UTF-8 BOM**, **UTF-16 LE BOM (`FF FE`)**, and **UTF-16 BE BOM (`FE FF`)** + CRLF/LF (`< 1e-15` $F_s$ invariance) with strict **16 MiB (`MAX_SLOPE_INPUT_BYTES`)** DoS protection and 1-based line diagnostics.
  - Hardened `NaN`-proof `audit_analysis()`, `audit_noncircular()`, and `audit_morgenstern_price*()` independently re-verifying 8-panel slice weights, Bishop/Janbu/Spencer/GLE denominators & Cartesian $(\sum F_x, \sum F_y, \sum M_O)$ + shifted-origin invariance, normal-stress admissibility, and FIPS 180-4 SHA-256 canonical digests.
  - Pure-MoonBit offline **Circular & Non-Circular Cross-Section SVGs**, **Spencer Crossover SVG**, and **Self-Contained Offline HTML5 Reports** (with optional embedded Morgenstern-Price GLE & `diff` remediation tables).

---

## Module Architecture & Reusable Ecosystem Primitives

| Path | Responsibility | Key Public Exports |
|---|---|---|
| `types.mbt` | SI-normalized domain structs, enums, constants (`MAX_SLOPE_INPUT_BYTES`), `SlopeError`, `#derive(ToJson)` | `SlopeProfile`, `SoilLayer`, `SlipCircle`, `IntersliceFunction`, `StabilityAnalysis`, `NonCircularAnalysis`, `MorgensternPriceResult`, `NonCircularSearchResult`, `FosmReliabilityResult`, `MonteCarloReliabilityResult`, `SlopeAuditCertificate`, `SlopeDiffReport` |
| `sha256.mbt` | Pure-MoonBit FIPS PUB 180-4 SHA-256 digester | `sha256_bytes_hex`, `sha256_string_hex` |
| `parser.mbt` | Fail-closed `.slope` (`CIRCLE` + `SLIP_SURFACE`) / JSON / raw `Bytes` (UTF-8, UTF-16 LE/BE BOM, 16 MiB cap) codec & validator | `parse_slope`, `parse_slope_bytes`, `serialize_slope`, `validate_profile` |
| `geometry.mbt` | Polyline interpolation, multi-strata pinch-out integration, circular discretization | `eval_polyline`, `layer_index_at`, `integrate_slice_weight`, `slice_circle` |
| `solver.mbt` | Reusable safeguarded Brent-Dekker root finder & 4 core circular LEM solvers | `brent_root`, `solve_fellenius`, `solve_bishop`, `solve_janbu`, `solve_spencer`, `analyze_circle` |
| `gle.mbt` | Morgenstern-Price (1965) / GLE exact interslice-marching solver & independent GLE auditor (circular + non-circular) | `eval_interslice_fn`, `solve_morgenstern_price`, `solve_morgenstern_price_noncircular`, `audit_morgenstern_price`, `audit_morgenstern_price_noncircular` |
| `noncircular.mbt` | Non-circular / composite slice discretization, Janbu + $f_0$, generalized Spencer (1967/1973), origin-invariant audit & critical slip optimizer | `slice_noncircular`, `solve_janbu_noncircular`, `solve_spencer_noncircular`, `analyze_noncircular`, `audit_noncircular`, `search_critical_noncircular` |
| `sensitivity.mbt` | Circular & non-circular Newmark yield acceleration ($k_y$) & water-table drawdown sweeps | `solve_yield_acceleration`, `sweep_water_table`, `solve_yield_acceleration_noncircular`, `sweep_water_table_noncircular` |
| `search.mbt` | 3D $(x_c, y_c, R)$ critical circle grid sweep + continuous Nelder-Mead simplex refinement | `default_search_bounds`, `search_critical_circle` |
| `reliability.mbt` | High-precision `normal_cdf` (`< 1e-14`), Duncan (2000) FOSM & deterministic SplitMix64 + Box-Muller Monte Carlo reliability | `normal_cdf`, `analyze_reliability_fosm`, `analyze_reliability_mc` |
| `benchmarks.mbt` | 7 literature/engineering circular benchmarks + `benchmark_fk77_weak_layer_composite` + Imperial twin | `benchmark_fk77_dry`, `benchmark_fk77_weak_layer`, `benchmark_fk77_weak_layer_composite`, `benchmark_fk77_composite_slip`, `benchmark_fk77_phreatic`, `benchmark_fk77_phreatic_drained`, `benchmark_acads_ex1a`, `benchmark_high_ru`, `benchmark_seismic_embankment`, `benchmark_by_name`, `benchmark_names` |
| `audit.mbt` | Hardened `NaN`-proof independent equilibrium certification & remediation snapshot diff gate | `audit_analysis`, `diff_analyses`, `default_audit_config` |
| `viz.mbt` | Offline circular & non-circular cross-section SVGs, Spencer crossover SVG & HTML5 engineering reports | `render_cross_section_svg`, `render_noncircular_section_svg`, `render_spencer_result_svg`, `render_spencer_curve_svg`, `render_report_html`, `render_noncircular_report_html` |
| `js/api.mbt` | Node.js CJS foreign-library bindings (`schema: "moonbit.slope.v1"`) | `analyze_json`, `gle_json`, `noncircular_json`, `noncircular_search_json`, `search_json`, `yield_accel_json`, `noncircular_yield_accel_json`, `drawdown_json`, `noncircular_drawdown_json`, `reliability_json`, `benchmarks_json`, `audit_json`, `audit_noncircular_json`, `diff_json`, `render_svg_*`, `render_html_*`, `render_noncircular_*` |
| `tools/slope.cjs` | Production Node.js CLI with 12 subcommands, `--stdin`/`-`, `--out --exclusive`, UTF-8/UTF-16 BOM, 16 MiB cap, exit codes `0`/`2`/`3` | CLI entry point |
| `cmd/*` | 4 runnable MoonBit executables (`main`, `audit_suite`, `render_section`, `render_report`) | Cross-backend runnable demos |
| `examples/public_consumer/` | Standalone external MoonBit package consumer verified on `js`, `wasm-gc`, `native` | End-to-end public API consumer |
| `verification/verify_oracle.py` | Offline Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) oracle & 3-backend parity harness | Offline only (excluded via `.moonignore`) |

---

## Governing Limit Equilibrium & Reliability Formulations

For vertical slice $i$ of width $b_i$, base inclination $\alpha_i$, base length $l_i = b_i/\cos\alpha_i$, effective vertical load $W_{\text{eff},i} = (1 + k_v) W_i + Q_i$, horizontal seismic inertia $F_{h,i} = k_h W_i$, base pore force $U_i = u_i l_i$, and upslope tension crack thrust $P_c = \frac{1}{2}\gamma_w z_w^2$:

1. **Fellenius (OMS, 1927)**: closed-form moment ratio $F_{\text{OMS}} = M_{\text{res}}/M_{\text{drv}}$.
2. **Bishop's Simplified (1955)**: nonlinear moment balance with $m_{\alpha,i}(F) = \cos\alpha_i + \frac{\sin\alpha_i\tan\varphi_i}{F} \ge 0.2$.
3. **Janbu's Simplified (1954) + $f_0$ (1956)** (circular & non-circular): horizontal force equilibrium $F_0$ multiplied by $f_0 = 1 + b_1[d/L - 1.4(d/L)^2]$.
4. **Spencer's Rigorous Method (1967 / 1973)** (circular & non-circular): constant interslice inclination $\theta^*$ ($X_i = E_i\tan\theta^*$) simultaneously solving $\Phi_f(F^*, \theta^*) = 0$ and $\Phi_m(F^*, \theta^*) = 0$ with shifted-origin moment invariance (`< 1e-11`).
5. **Morgenstern-Price (1965) / GLE** (circular & non-circular): variable interslice shear relation $X_j = \lambda f(\xi_j) E_j$ solved by exact upslope-to-downslope interslice marching:
   $$E_{j+1} = \frac{E_j[A_j(F) + \lambda f_j B_j(F)] + P_j(F)}{A_j(F) + \lambda f_{j+1} B_j(F)}, \qquad E_0 = 0, \quad E_n(F^*, \lambda^*) = 0, \quad \sum M_O(F^*, \lambda^*) = 0$$
   - For `Constant` ($f(\xi) = 1$), reduces identically to Spencer's Method ($F^* = F_{\text{Spencer}}$, $\lambda^* = \tan\theta^*$, verified `< 1e-11` across all 7 circular benchmarks and non-circular composite slip).
6. **Duncan (2000) FOSM & Lognormal Reliability**:
   $$\sigma_F = \sqrt{\sum_k \left(\frac{F_k^+ - F_k^-}{2}\right)^2}, \qquad V_F = \frac{\sigma_F}{F_{\text{mean}}}, \qquad \beta_{\ln} = \frac{\ln(F_{\text{mean}} / \sqrt{1 + V_F^2})}{\sqrt{\ln(1 + V_F^2)}}, \qquad P_{f,\ln} = \Phi(-\beta_{\ln})$$

---

## MoonBit Public API Quickstart

See [README.mbt.md](README.mbt.md) for **7 executable `mbt check` documentation tests** verified by `moon test` on all 3 backends (`js`, `wasm-gc`, `native`).

```moonbit
// 1. 4-method circular analysis + Morgenstern-Price (1965) GLE HalfSine + audit
let prof = @slope.benchmark_fk77_dry()
let circ = prof.default_circle.unwrap_or({ xc: 18.288, yc: 27.432, radius: 24.384 })
match @slope.analyze_circle(prof, circ, num_slices=30) {
  Ok(an) => {
    let cert = @slope.audit_analysis(prof, an)
    let _ = @slope.solve_morgenstern_price(an.discretization, interslice_fn=HalfSine)
    // Fellenius 1.9162 | Bishop 2.0692 | Janbu 2.0113 | Spencer 2.0655 | GLE HalfSine 2.0652
    let _ = cert.certified
  }
  Err(e) => println(e.message())
}

// 2. Embedded SLIP_SURFACE composite weak-layer analysis, search & offline SVG/HTML
let comp = @slope.benchmark_fk77_weak_layer_composite()
match @slope.analyze_noncircular(comp, comp.default_slip_surface, num_slices=30) {
  Ok(nc) => {
    let cert = @slope.audit_noncircular(comp, nc)
    let _ = @slope.render_noncircular_section_svg(comp, nc, cert)
  }
  Err(e) => println(e.message())
}

// 3. Duncan (2000) FOSM & deterministic SplitMix64 Monte Carlo reliability
let uncs : Array[@slope.LayerUncertainty] = [
  { layer_index: 0, cov_cohesion: 0.2, cov_friction: 0.1, cov_unit_weight: 0.05, cov_ru: 0.0 },
]
let _ = @slope.analyze_reliability_fosm(prof, circ, uncs, method_kind=BishopSimplified)
let _ = @slope.analyze_reliability_mc(prof, circ, uncs, samples=200, seed=20261228UL)
```

---

## Build, Test & Node.js CLI Reference

### Compile, Test (Debug & Release) & Run Demos Across All 3 Backends (`moonc >= 1.0.0-rc3`)

```bash
python3 tools/check-moonc-version.py
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon test --target js --release --deny-warn
moon test --target wasm-gc --release --deny-warn
moon test --target native --release --deny-warn
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn

# Runnable MoonBit demos & standalone external consumer
moon run cmd/main --target js
moon run cmd/audit_suite --target wasm-gc
moon run cmd/render_section --target wasm-gc > section.svg
moon run cmd/render_report --target js > report.html
python3 tools/ci-public-consumer.py
```

### Node.js CLI Reference (`tools/slope.cjs`, 12 subcommands, schema `moonbit.slope.v1`)

| Subcommand | Example Command | Key Output / Behavior |
|---|---|---|
| `analyze` | `node tools/slope.cjs analyze examples/fk77_dry.slope` | 4-method $F_s$, Spencer $\theta^*$, slice table, & audit JSON (`exit 0`) |
| `gle` | `node tools/slope.cjs gle --fn half_sine examples/fk77_dry.slope` | Morgenstern-Price GLE (`Fs=2.0652, lam=0.3158`, supports `--noncircular`) |
| `noncircular` | `node tools/slope.cjs noncircular examples/fk77_weak_layer_composite.slope` | Reads embedded `SLIP_SURFACE` (Janbu `1.4141`, Spencer `1.3933`); add `--search` to optimize vertices |
| `search` | `node tools/slope.cjs search --method bishop --slices 30 examples/acads_ex1a.slope` | Global critical circle via grid + Nelder-Mead (`Bishop 0.9888`, `Spencer 0.9881`) |
| `yield-accel` | `node tools/slope.cjs yield-accel --method spencer examples/fk77_phreatic.slope` | Newmark $k_y$ (`0.227032` circular; add `--noncircular` for composite `0.150378`) |
| `drawdown` | `node tools/slope.cjs drawdown --offsets -4,-2,0,1,2 examples/fk77_phreatic.slope` | Monotonic groundwater sensitivity curve (supports `--noncircular` / `--slip`) |
| `reliability` | `node tools/slope.cjs reliability --mode fosm examples/fk77_phreatic.slope` | Duncan (2000) FOSM ($\beta_{\ln}=3.8549, P_f=5.79\times 10^{-5}$) or `--mode mc --samples 200 --seed 20261228` |
| `benchmarks` | `node tools/slope.cjs benchmarks --slices 30` | All 7 built-in circular literature benchmarks with equilibrium certification |
| `audit` | `node tools/slope.cjs audit --strict-normal --min-fs 1.15 examples/seismic_embankment.slope` | Independent equilibrium audit (`exit 0` certified; `exit 3` violation; supports `--noncircular`) |
| `diff` | `node tools/slope.cjs diff examples/fk77_phreatic.slope examples/fk77_phreatic_drained.slope` | Remediation $\Delta F_s = +0.2570$ (+16.23%, `exit 0`); regression exits `3` |
| `render-svg` | `node tools/slope.cjs render-svg --noncircular --with-gle --out nc.svg --exclusive examples/fk77_weak_layer_composite.slope` | Atomic write of circular (`--search`) or non-circular (`--noncircular --with-gle`) SVG |
| `render-html` | `node tools/slope.cjs render-html --noncircular --with-gle --out report.html examples/fk77_weak_layer_composite.slope` | Self-contained offline HTML5 geotechnical engineering report |

All file-taking subcommands support `--stdin` / `-`, UTF-8 (with/without BOM), UTF-16 LE/BE BOM, 16 MiB size cap, and `--out <file> [--exclusive]` atomic publishing. Exit codes: `0` pass/certified, `2` usage/IO/encoding/parse/convergence error, `3` audit or diff gate failure.

---

## Independent SciPy Oracle Verification & 3-Backend Performance

Every solver mode is cross-validated against an independent Python 3 + NumPy + `scipy.optimize.brentq` solver (`verification/verify_oracle.py`, excluded from published archive via `.moonignore`) on `moonc v1.0.0-rc3+59b6157b9`:

| Verification Case | Key Measured Result | Max Oracle Err vs SciPy | Status |
|---|---|---:|:---:|
| 7 Circular Benchmarks × 4 Core Methods | `fk77_dry` Spencer `2.0655`, `seismic` `1.2002`, `acads` `0.9846` | `1.72e-13` | PASS |
| Morgenstern-Price GLE (`HalfSine`) — Circular (3 slopes) | `fk77_dry 2.0652`, `phreatic 1.5822`, `seismic 1.2001` | **`8.88e-15`** | PASS |
| Morgenstern-Price GLE (`HalfSine`) — Non-Circular Composite | `fk77_weak_layer_composite`: `Fs=1.3835`, `lam=0.2196`, origin inv `3.45e-16` | **`< 8.88e-15`** | PASS |
| Non-Circular Composite Weak-Layer (Janbu + Spencer) | Janbu `1.4141`, Spencer `1.3933` ($\theta^*=10.20^\circ$) | `1.65e-13` | PASS |
| Newmark Yield $k_y$ — Circular & Non-Circular | `dry 0.422500`, `phreatic 0.227032`, `composite 0.150378` | `2.03e-14` / **`5.00e-16`** | PASS |
| Water-Table Drawdown Sweep (5 offsets) | Strict monotonic `[-4..+2 m]` | `1.24e-13` | PASS |
| Duncan (2000) FOSM Probabilistic Reliability | `fk77_dry`: $\beta_{\ln}=6.7891$, $P_{f,\ln}=5.643\times 10^{-12}$ | **`1.78e-15`** | PASS |
| SI vs Imperial (`CIRCLE` & `SLIP_SURFACE`) & UTF-16 BOM | Exact physical unit & encoding parity | `4.44e-16` | PASS |

### Measured 3-Backend Release Timings (`tools/bench_perf.py`)

Workload: end-to-end Release `cmd/audit_suite` (7 benchmarks × 30 slices × 4 LEM solvers incl. nested Brent Spencer + hardened independent Bishop/Janbu/Spencer audit + FIPS 180-4 SHA-256, 1 warmup + 5-run median on Windows x64, `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime | 5-Run Median | Minimum | 3-Backend Parity |
|---|---|---:|---:|:---:|
| **JS (`--target js --release`)** | Node.js `v24.18.0` | **80.83 ms** | 79.90 ms | `1.03e-13` |
| **Wasm-GC (`--target wasm-gc --release`)** | `moonrun 0.1.20261218` | **45.09 ms** | 44.05 ms | `1.03e-13` |
| **Native (`--target native --release`)** | Native x64 binary | **34.03 ms** | 33.74 ms | `1.03e-13` |

---

## Scope: In-Spec Core vs Out-of-Spec Non-Goals

- **In-Spec Core Scope (Implemented & Verified)**:
  - Complete 5-method 2D circular & non-circular/composite limit equilibrium (Fellenius, Bishop Simplified + $m_\alpha$ guard, Janbu Simplified + $f_0$, rigorous Spencer, Morgenstern-Price / GLE with `Constant`/`HalfSine`/`ClippedSine`/`Trapezoidal`).
  - Multi-layer Mohr-Coulomb strata with pinch-outs, phreatic water tables, pore-pressure ratio $r_u$, strip surcharges, water-filled tension cracks, pseudostatic seismic $(k_h, k_v)$, circular & non-circular critical slip optimization, circular & non-circular Newmark yield acceleration $k_y$ and drawdown sweeps, Duncan (2000) FOSM & deterministic SplitMix64 Monte Carlo reliability ($\beta, P_f$), SI/Imperial + `SLIP_SURFACE` invariance, UTF-8/UTF-16 BOM raw bytes parsing (16 MiB cap), hardened audit certificates, diff gates, and offline circular/non-circular SVG & HTML5 reporting.
- **Out-of-Spec Non-Goals**:
  - 3D anisotropic column limit equilibrium; continuum finite-element strength-reduction (SSR-FEM) or elastoplastic constitutive modeling (Cam-Clay / Hardening Soil); transient unsaturated Richards-equation seepage CFD; desktop CAD GUI editors and reverse-engineering of proprietary encrypted commercial formats (`.gsz` / `.slmd`).

---

## Documentation & License

- [VALIDATION.md](VALIDATION.md) — Full test matrix (`69 / 69` × 3 backends), 46 CLI contracts, 10 package mutants, SciPy oracle receipts, and Release timings.
- [README.mbt.md](README.mbt.md) — 7 executable MoonBit `mbt check` documentation tests.
- [SOURCES.md](SOURCES.md) & [NOTICE](NOTICE) — 3-tier provenance audit, `.moonignore` isolation, and clean-room literature citations.
- [PROPOSAL.md](PROPOSAL.md) — Full 8-section MoonBit Hackathon 2026 proposal.
- [LICENSE](LICENSE) — Verbatim OSI **Apache License, Version 2.0** (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
