# Verification & Validation Dossier (`VALIDATION.md`)

All metrics below were measured directly on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`, `moonrun 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13` (`numpy 2.5.1`, `scipy 1.18.1`) with zero skipped tests and zero warnings (`--deny-warn`).

---

## 1. Automated Gate Summary

| Verification Gate | Command | Result |
|---|---|---|
| Compiler Floor (`>= 1.0.0-rc3`) | `python3 tools/check-moonc-version.py` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc3`) |
| Code Formatting | `moon fmt --check` | **PASS** (0 diffs) |
| Public API Snapshot (`.mbti`) | `moon info --target wasm-gc` + `git diff --exit-code -- '*.mbti'` | **PASS** (`// Generated file, DON'T EDIT IT`) |
| All-Target Typecheck | `moon check --target all --deny-warn` | **PASS** (0 warnings, 0 errors) |
| Unit, Invariant, Adversarial & Doc-Tests (Debug, 3 Backends) | `moon test --target {js,wasm-gc,native} --deny-warn` | **69 / 69 PASS × 3 backends** (incl. 7 `README.mbt.md` `mbt check` tests) |
| Unit, Invariant, Adversarial & Doc-Tests (Release, 3 Backends) | `moon test --target {js,wasm-gc,native} --release --deny-warn` | **69 / 69 PASS × 3 backends** (`--release --deny-warn`) |
| 3-Backend Release Builds | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 4 `cmd/*` + `js/js.js`) |
| Mooncakes Archive & 10 Mutants | `moon package --list` + `python3 tools/ci-package.py` | **PASS** (real ZIP valid, `verification/` excluded via `.moonignore` + **10 / 10 mutants rejected**) |
| Node.js CLI Consumer Contracts | `python3 tools/ci-consumers.py` | **46 / 46 PASS** (all 12 subcommands, exit codes `0`/`2`/`3`, `--stdin`, `--out --exclusive`, UTF-8/UTF-16 LE/BE BOM, 16 MiB guard, non-ASCII paths, P0-5 `m_alpha < 0.2` exit `3`, GLE, non-circular search/SVG/HTML, FOSM & MC reliability) |
| Standalone External Consumer | `python3 tools/ci-public-consumer.py` | **PASS** (circular, non-circular, GLE HalfSine, `ky`, drawdown, FOSM/MC, SVG/HTML, UTF-16 LE BOM identical across `js`, `wasm-gc`, `native`) |
| Independent Python + NumPy/SciPy Oracle | `python3 verification/verify_oracle.py` | **PASS** (global max $F_s$ error **`1.716e-13`**, GLE HalfSine err **`8.88e-15`**, non-circular $k_y$ err **`5.00e-16`**, FOSM $\beta_{\ln}$ err **`1.78e-15`**) |
| Verbatim OSI Apache-2.0 `LICENSE` | `verify_osi_license.py` & `verify_oracle.py` | **PASS** (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) |

---

## 2. Independent Python + NumPy/SciPy Oracle Cross-Validation (`verification/verify_oracle.py`)

An independent Python 3 + NumPy + `scipy.optimize.brentq` solver parses the canonical `.slope` fixtures in `examples/` from scratch and cross-checks circular 5-method LEM (Fellenius, Bishop, Janbu + $f_0$, Spencer, Morgenstern-Price GLE), non-circular composite slip surfaces, circular & non-circular Newmark yield acceleration $k_y$, water-table drawdown sweeps, and Duncan (2000) FOSM reliability (`num_slices = 30`):

### 2.1 Circular Limit Equilibrium Benchmarks (All 4 Core Methods)

| Benchmark Fixture | Fellenius $F_s$ | Bishop $F_s$ | Janbu $F_0$ | Janbu $f_0$ | Janbu $f_0 F_0$ | Spencer $F_s$ | Spencer $\theta^*$ | Max Oracle $|F_s|$ Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `fk77_dry.slope` | `1.916234` | `2.069179` | `1.867407` | `1.077072` | `2.011332` | `2.065481` | `14.2035°` | `4.44e-16` |
| `fk77_weak_layer.slope` | `1.234114` | `1.315100` | `1.266442` | `1.077072` | `1.364049` | `1.313437` | `8.5361°` | `1.78e-15` |
| `fk77_phreatic.slope` | `1.437141` | `1.582708` | `1.450023` | `1.077072` | `1.561780` | `1.583168` | `12.6038°` | `2.66e-15` |
| `fk77_phreatic_drained.slope` | `1.698377` | `1.841786` | `1.682029` | `1.077072` | `1.811666` | `1.840200` | `13.3266°` | `1.65e-13` |
| `acads_ex1a.slope` | `0.948372` | `0.985646` | `0.943286` | `1.046819` | `0.987450` | `0.984631` | `23.2508°` | `7.77e-16` |
| `high_ru.slope` | `1.438923` | `1.598383` | `1.440885` | `1.077072` | `1.551937` | `1.597857` | `13.5470°` | `4.77e-14` |
| `seismic_embankment.slope` | `1.091846` | `1.201315` | `1.096869` | `1.054911` | `1.157099` | `1.200158` | `22.9901°` | `1.72e-13` |

### 2.2 Morgenstern-Price (1965) GLE, Non-Circular Composite, Yield Acceleration $k_y$, Drawdown & FOSM Reliability

| Advanced Capability | Fixture / Scenario | Measured Result | Oracle Error vs SciPy `brentq` |
|---|---|---|---|
| **Morgenstern-Price GLE (`HalfSine`) — Circular** | `fk77_dry` / `fk77_phreatic` / `seismic_embankment` | `2.0652` ($\lambda^*=0.3158$) / `1.5822` ($\lambda^*=0.2750$) / `1.2001` ($\lambda^*=0.5423$) | **`8.88e-15`** ($\lambda$ err `3.02e-14`) |
| **Morgenstern-Price GLE (`HalfSine`) — Non-Circular** | `fk77_weak_layer_composite.slope` (embedded `SLIP_SURFACE`) | $F_s = \mathbf{1.3835}$, $\lambda^* = 0.2196$, gap `0.00e+00`, origin inv `3.45e-16` | **`< 8.88e-15`** |
| **Non-Circular Composite Weak-Layer Spencer & Janbu** | `fk77_weak_layer_composite.slope` (7-vertex composite) | Janbu $f_0 F_0 = 1.4141$, Spencer $F_s = 1.3933$ ($\theta^* = 10.20^\circ$) | **`1.65e-13`** |
| **Non-Circular Critical Slip Optimization** | `fk77_weak_layer.slope` (suboptimal 6-vertex start) | Spencer $F_s$ drops **`2.2372 -> 1.2280`** in 93 evaluations (`audit_noncircular` certified) | Certified (`< 1e-11` balance) |
| **Newmark Yield Acceleration $k_y$ (Circular)** | `fk77_dry.slope` / `fk77_phreatic.slope` (Spencer) | $k_y = \mathbf{0.422500}$ / $k_y = \mathbf{0.227032}$ | **`2.03e-14`** / **`1.32e-14`** |
| **Newmark Yield Acceleration $k_y$ (Non-Circular)** | `fk77_weak_layer_composite.slope` (Spencer) | $k_y = \mathbf{0.150378}$ | **`5.00e-16`** |
| **Water-Table Drawdown Sweep** | `fk77_phreatic.slope` offsets `[-4, -2, 0, +1, +2] m` | Strict monotonic decrease with water rise (`monotone = true`) | **`1.241e-13`** |
| **Duncan (2000) FOSM Probabilistic Reliability** | `fk77_dry.slope` (`COV c=0.2, phi=0.1, gamma=0.05`) | $\beta_{\ln} = \mathbf{6.789079}$, $P_{f,\ln} = \mathbf{5.643 \times 10^{-12}}$ | **`1.78e-15`** ($P_f$ err `9.21e-26`) |
| **SplitMix64 Monte Carlo Reliability (200 runs)** | `fk77_phreatic.slope` (`seed=20261228`) | $\bar{F}_s = 1.5925, s_F = 0.1908$ (matches FOSM `1.5827 / 0.1863`), identical 3-backend | Bit-exact deterministic |

- **Overall max $F_s$ discrepancy across all circular + non-circular + GLE + drawdown oracle checks**: **`1.716e-13`** (`< 1e-11`).
- **Overall max Spencer $\theta^*$ discrepancy**: **`2.278e-11 deg`** (`< 1e-10 deg`).
- **3-Backend cross-parity (`js` vs `wasm-gc` vs `native`)**: max drift **`1.030e-13`** with identical 64-char SHA-256 digests.

---

## 3. Physical Invariance, Encoding Robustness & Negative-Control (P0-5) Audit Proof

1. **SI vs Imperial Physical Unit Invariance**: `fk77_dry.slope` vs `fk77_dry_imperial.slope` produces **`4.441e-16`** drift; embedded `SLIP_SURFACE` SI↔Imperial round-trip produces `< 1e-12` drift; combined 3-layer multi-hazard SI↔Imperial + UTF-16 LE BOM + CRLF produces `< 1e-12` drift.
2. **Multi-Encoding Raw Bytes Invariance (`parse_slope_bytes`) & 16 MiB Guard**: UTF-8, UTF-8 BOM, UTF-16 LE BOM + CRLF, and UTF-16 BE BOM + CRLF produce **`< 1e-15`** $F_s$ drift; malformed UTF-8, overlong sequences, UTF-8 surrogates, odd-byte UTF-16, unpaired UTF-16 surrogates, NUL code units, and inputs `> 16 MiB` fail closed (`ParseError` / CLI exit `2`).
3. **Mirror-Symmetry Invariance**: Circular, non-circular composite, and Morgenstern-Price GLE reflections flip `RightToLeft` ↔ `LeftToRight` with **`< 1e-12`** drift.
4. **Algebraic Reduction Identities (`invariants_wbtest.mbt`)**:
   - Spencer $\theta = 0$: $|F_m(0) - F_{\text{Bishop}}| < 10^{-11}$ and $|F_f(0) - F_{\text{Janbu},0}| < 10^{-11}$ across 5 slopes.
   - Morgenstern-Price `Constant` ($f(\xi) = 1$): matches Spencer $F_s$ (`< 1e-11`) and $\theta^* = \arctan\lambda^*$ (`< 1e-10°`) across ALL 7 circular benchmarks and non-circular composite weak-layer slope.
5. **ACADS EX1(a) Critical Slip-Circle Search**: Grid + 3D Nelder-Mead converges to **Bishop $F_s = 0.9888$**, **Spencer $F_s = 0.9881$** (Donald & Giam 1989 referee $\approx 1.00$).
6. **Negative-Control / Anti-Illusion Audit Tests (P0-5, `advanced_adversarial_test.mbt` & `tools/ci-consumers.py`)**:
   - Steep dense-gravel toe producing genuine Bishop $m_\alpha = 0.1447 < 0.2$: `audit_analysis()` returns `certified = false` and CLI exits `3`.
   - `NaN` injection into `spencer.closure_gap`, `spencer.fs`, or `morgenstern_price.lambda`: ALL audit functions (`audit_analysis`, `audit_noncircular`, `audit_morgenstern_price*`) fail closed (`certified = false`), eliminating IEEE-754 `NaN` comparison bypasses.
   - Independently tampered Janbu `uncorrected_fs` (circular & non-circular), tampered Bishop/Spencer/GLE $F_s$, tampered slice weight sum, inverted Fellenius > Bishop, artesian liquefaction ($c' = 0, r_u = 0.88$), and `--min-fs` / `--strict-normal` violations all return `certified = false` (CLI exit `3`).

---

## 4. Measured 3-Backend Release Performance (`tools/bench_perf.py`)

Workload: end-to-end execution of Release `cmd/audit_suite` across all 7 geotechnical benchmarks (`30` slices each × 4 LEM solvers including nested Brent Spencer + hardened 8-panel quadrature + independent Bishop/Janbu/Spencer equilibrium audit + FIPS 180-4 SHA-256).

Measured on Windows x64 (`moonc v1.0.0-rc3+59b6157b9`, 1 warmup + 5 timed runs):

| Target Backend | Runtime | 5-Run Median | Minimum | Output Parity |
|---|---|---:|---:|:---:|
| **JS (`--target js --release`)** | Node.js `v24.18.0` | **80.83 ms** | 79.90 ms | Exact (`1.03e-13`) |
| **Wasm-GC (`--target wasm-gc --release`)** | `moonrun 0.1.20261218` | **45.09 ms** | 44.05 ms | Exact (`1.03e-13`) |
| **Native (`--target native --release`)** | Native x64 binary | **34.03 ms** | 33.74 ms | Exact (`1.03e-13`) |

---

## 5. Static Hygiene Verification

- **Zero forbidden runtime primitives or blanket wildcards** (`.unwrap()`, `panic()`, `abort()`, `todo()`, `Err(_) => ()`, `_ => ()`) across all 19 non-test `.mbt` files (out of 24 `.mbt` files total).
- **Zero `rc3 [0102]` violations**, zero compiler warnings under `--deny-warn`.
