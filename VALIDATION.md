# Verification & Validation Dossier (`VALIDATION.md`)

All metrics below were measured directly on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`, `moonrun 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13` (`numpy 2.5.1`, `scipy 1.18.1`) with zero skipped tests and zero warnings (`--deny-warn`).

---

## 1. Automated Gate Summary

| Verification Gate | Command | Result |
|---|---|---|
| Compiler Floor (`>= 1.0.0-rc1`) | `python3 tools/check-moonc-version.py` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc1`) |
| Code Formatting | `moon fmt --check` | **PASS** (0 diffs) |
| Public API Snapshot (`.mbti`) | `moon info --target wasm-gc` + `git diff --exit-code -- '*.mbti'` | **PASS** (`// Generated file, DON'T EDIT IT`) |
| All-Target Typecheck | `moon check --target all --deny-warn` | **PASS** (0 warnings, 0 errors) |
| Unit, Invariant, Adversarial & Doc-Tests (3 Backends) | `moon test --target {js,wasm-gc,native} --deny-warn` | **61 / 61 PASS × 3 backends** (incl. 6 `README.mbt.md` `mbt check` tests) |
| 3-Backend Release Builds | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 4 `cmd/*` + `js/js.js`) |
| Mooncakes Archive & 9 Mutants | `moon package --list` + `python3 tools/ci-package.py` | **PASS** (real ZIP valid incl. `PROPOSAL.md`, `tools/bench_perf.py`, `noncircular.mbt`, `sensitivity.mbt` + **9 / 9 mutants rejected**) |
| Node.js CLI Consumer Contracts | `python3 tools/ci-consumers.py` | **36 / 36 PASS** (all 10 subcommands, exit codes `0`/`2`/`3`, `--stdin`, `--out --exclusive`, UTF-8/UTF-16 LE/BE BOM, non-ASCII paths, P0-5 negative-control `m_alpha < 0.2` exit `3`) |
| Standalone External Consumer | `python3 tools/ci-public-consumer.py` | **PASS** (circular, non-circular, `ky`, drawdown, UTF-16 LE BOM identical across `js`, `wasm-gc`, `native`) |
| Independent Python + NumPy/SciPy Oracle | `python3 verification/verify_oracle.py` | **PASS** (max $F_s$ error **`1.716e-13`**, max $\theta^*$ error **`2.278e-11°`**, non-circular err **`1.65e-13`**, $k_y$ err **`2.03e-14`**) |
| Verbatim OSI Apache-2.0 `LICENSE` | `verify_osi_license.py` & `verify_oracle.py` | **PASS** (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) |

---

## 2. Independent Python + NumPy/SciPy Oracle Cross-Validation (`verification/verify_oracle.py`)

An independent Python 3 + NumPy + `scipy.optimize.brentq` solver parses the canonical `.slope` fixtures in `examples/` from scratch and cross-checks circular 4-method LEM, non-circular composite slip surfaces, Newmark yield acceleration $k_y$, and water-table drawdown sweeps (`num_slices = 30`):

### 2.1 Circular Limit Equilibrium Benchmarks (All 4 Methods)

| Benchmark Fixture | Fellenius $F_s$ | Bishop $F_s$ | Janbu $F_0$ | Janbu $f_0$ | Janbu $f_0 F_0$ | Spencer $F_s$ | Spencer $\theta^*$ | Max Oracle $|F_s|$ Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `fk77_dry.slope` | `1.916234` | `2.069179` | `1.867407` | `1.077072` | `2.011332` | `2.065481` | `14.2035°` | `4.44e-16` |
| `fk77_weak_layer.slope` | `1.234114` | `1.315100` | `1.266442` | `1.077072` | `1.364049` | `1.313437` | `8.5361°` | `1.78e-15` |
| `fk77_phreatic.slope` | `1.437141` | `1.582708` | `1.450023` | `1.077072` | `1.561780` | `1.583168` | `12.6038°` | `2.66e-15` |
| `fk77_phreatic_drained.slope` | `1.698377` | `1.841786` | `1.682029` | `1.077072` | `1.811666` | `1.840200` | `13.3266°` | `1.65e-13` |
| `acads_ex1a.slope` | `0.948372` | `0.985646` | `0.943286` | `1.046819` | `0.987450` | `0.984631` | `23.2508°` | `7.77e-16` |
| `high_ru.slope` | `1.438923` | `1.598383` | `1.440885` | `1.077072` | `1.551937` | `1.597857` | `13.5470°` | `4.77e-14` |
| `seismic_embankment.slope` | `1.091846` | `1.201315` | `1.096869` | `1.054911` | `1.157099` | `1.200158` | `22.9901°` | `1.72e-13` |

### 2.2 Non-Circular Composite, Newmark Yield Acceleration $k_y$, & Drawdown Oracle Verification

| Advanced Capability | Fixture / Scenario | Measured Result | Oracle Error vs SciPy `brentq` |
|---|---|---|---|
| **Non-Circular Composite Weak-Layer Slip** (`analyze_noncircular`) | `fk77_weak_layer.slope` + `fk77_composite` (7-vertex polyline along weak clay seam) | Janbu $f_0 F_0 = 1.4141$, Spencer $F_s = 1.3933$ ($\theta^* = 10.20^\circ$), shifted-origin err `< 1e-11` | **`1.65e-13`** |
| **Newmark Yield Acceleration $k_y$** (`solve_yield_acceleration`) | `fk77_dry.slope` (Spencer $F_s(k_y) = 1.0$) | $k_y = \mathbf{0.422500}$, $|F_s(k_y) - 1.0| = 2.54 \times 10^{-14}$ | **`2.03e-14`** |
| **Newmark Yield Acceleration $k_y$** (`solve_yield_acceleration`) | `fk77_phreatic.slope` (Spencer $F_s(k_y) = 1.0$) | $k_y = \mathbf{0.227032}$, $|F_s(k_y) - 1.0| = 1.82 \times 10^{-14}$ | **`1.32e-14`** |
| **Water-Table Drawdown Sweep** (`sweep_water_table`) | `fk77_phreatic.slope` offsets `[-4, -2, 0, +1, +2] m` | Strict monotonic stability decrease with rising water (`monotone = true`, all certified) | **`1.241e-13`** |

- **Overall max $F_s$ discrepancy across all circular + non-circular + drawdown oracle checks**: **`1.716e-13`** (`< 1e-11`).
- **Overall max Spencer $\theta^*$ discrepancy**: **`2.278e-11 deg`** (`< 1e-10 deg`).
- **3-Backend cross-parity (`js` vs `wasm-gc` vs `native`)**: max drift **`1.030e-13`** with identical 64-char SHA-256 digests.

---

## 3. Physical Invariance, Encoding Robustness & Negative-Control (P0-5) Audit Proof

1. **SI vs Imperial Physical Unit Invariance**: `fk77_dry.slope` vs `fk77_dry_imperial.slope` produces **`4.441e-16`** drift (both CLI and SciPy oracle), and combined 3-layer multi-hazard SI↔Imperial round-trip via UTF-16 LE BOM + CRLF produces `< 1e-12` drift.
2. **Multi-Encoding Raw Bytes Invariance (`parse_slope_bytes`)**: UTF-8, UTF-8 BOM, UTF-16 LE BOM + CRLF, and UTF-16 BE BOM + CRLF produce **`< 1e-15`** $F_s$ drift across all 4 LEM methods and $\theta^*$, while malformed UTF-8, overlong sequences, UTF-8 surrogates, odd-byte UTF-16, unpaired UTF-16 surrogates, and NUL code units fail closed (`ParseError` / CLI exit `2`).
3. **Mirror-Symmetry Invariance**: Both circular (`fk77_dry`) and non-circular composite (`fk77_weak_layer`) reflections flip `RightToLeft` ↔ `LeftToRight` with **`< 1e-12`** drift.
4. **Spencer $\theta = 0$ Algebraic Reduction (`invariants_wbtest.mbt`)**: $|F_m(0) - F_{\text{Bishop}}| < 10^{-11}$ and $|F_f(0) - F_{\text{Janbu},0}| < 10^{-11}$ across 5 slopes.
5. **ACADS EX1(a) Critical Slip-Circle Search**: Grid + 3D Nelder-Mead converges to **Bishop $F_s = 0.9888$**, **Spencer $F_s = 0.9881$** (Donald & Giam 1989 referee $\approx 1.00$).
6. **Negative-Control / Anti-Illusion Audit Tests (P0-5, `advanced_adversarial_test.mbt` & `tools/ci-consumers.py` #30)**:
   - Steep dense-gravel toe geometry producing genuine Bishop $m_\alpha = 0.1447 < 0.2$ (while Spencer converges cleanly at $\theta^* = 6.44^\circ$): `audit_analysis()` returns `certified = false` with explicit `m_alpha` finding, and CLI `audit` returns deterministic **exit code `3`**.
   - Cohesionless artesian liquefaction ($c' = 0, r_u = 0.88$): fails certification / convergence fail-closed.
   - Tampered Bishop $F_s$, tampered Spencer $F_s$ (circular & non-circular shifted-origin check), tampered slice weight sum, inverted Fellenius > Bishop, and `--min-fs` / `--strict-normal` violations all return `certified = false` (CLI exit `3`).

---

## 4. Measured 3-Backend Release Performance (`tools/bench_perf.py`)

Workload: end-to-end execution of Release `cmd/audit_suite` across all 7 geotechnical benchmarks (`30` slices each × 4 LEM solvers including nested Brent Spencer + 8-panel quadrature audit + Cartesian equilibrium check + FIPS 180-4 SHA-256).

Measured on Windows x64 (`moonc v1.0.0-rc3+59b6157b9`, 1 warmup + 5 timed runs):

| Target Backend | Runtime | 5-Run Median | Minimum | Output Parity |
|---|---|---:|---:|:---:|
| **JS (`--target js --release`)** | Node.js `v24.18.0` | **77.46 ms** | 69.15 ms | Exact (`1.03e-13`) |
| **Wasm-GC (`--target wasm-gc --release`)** | `moonrun 0.1.20261218` | **42.19 ms** | 39.67 ms | Exact (`1.03e-13`) |
| **Native (`--target native --release`)** | Native x64 binary | **31.06 ms** | 29.68 ms | Exact (`1.03e-13`) |

---

## 5. Static Hygiene Verification

- **Zero forbidden runtime primitives or blanket wildcards** (`.unwrap()`, `panic()`, `abort()`, `todo()`, `Err(_) => ()`, `_ => ()`) across all non-test `.mbt` files (`types.mbt`, `sha256.mbt`, `parser.mbt`, `geometry.mbt`, `solver.mbt`, `noncircular.mbt`, `sensitivity.mbt`, `search.mbt`, `benchmarks.mbt`, `audit.mbt`, `viz.mbt`, `js/api.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/main.mbt`).
- **Zero `rc3 [0102]` violations**, zero compiler warnings under `--deny-warn`.
