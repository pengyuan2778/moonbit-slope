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
| Unit, Invariant & Doc-Tests (3 Backends) | `moon test --target {js,wasm-gc,native} --deny-warn` | **41 / 41 PASS × 3 backends** (incl. 5 `README.mbt.md` `mbt check` tests) |
| 3-Backend Release Builds | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 4 `cmd/*` + `js/js.js`) |
| Mooncakes Archive & 9 Mutants | `moon package --list` + `python3 tools/ci-package.py` | **PASS** (real ZIP valid + **9 / 9 mutants rejected**) |
| Node.js CLI Consumer Contracts | `python3 tools/ci-consumers.py` | **30 / 30 PASS** (exit codes `0`/`2`/`3`, `--stdin`, `--out --exclusive`, UTF-8/BOM, non-ASCII paths) |
| Standalone External Consumer | `python3 tools/ci-public-consumer.py` | **PASS** (identical across `js`, `wasm-gc`, `native`) |
| Independent Python + NumPy/SciPy Oracle | `python3 verification/verify_oracle.py` | **PASS** (max $F_s$ error **`1.716e-13`**, max $\theta^*$ error **`2.278e-11°`**) |
| Verbatim OSI Apache-2.0 `LICENSE` | `verify_osi_license.py` & `verify_oracle.py` | **PASS** (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) |

---

## 2. Independent Python + NumPy/SciPy Oracle Cross-Validation (`verification/verify_oracle.py`)

An independent Python 3 + NumPy + `scipy.optimize.brentq` Limit Equilibrium solver parses the 7 canonical `.slope` benchmark files in `examples/` from scratch and compares all 4 methods against MoonBit Release outputs (`num_slices = 30`):

| Benchmark Fixture | Fellenius $F_s$ | Bishop $F_s$ | Janbu $F_0$ | Janbu $f_0$ | Janbu $f_0 F_0$ | Spencer $F_s$ | Spencer $\theta^*$ | Max Oracle $|F_s|$ Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `fk77_dry.slope` | `1.916234` | `2.069179` | `1.867407` | `1.077072` | `2.011332` | `2.065481` | `14.2035°` | `4.44e-16` |
| `fk77_weak_layer.slope` | `1.234114` | `1.315100` | `1.266442` | `1.077072` | `1.364049` | `1.313437` | `8.5361°` | `1.78e-15` |
| `fk77_phreatic.slope` | `1.437141` | `1.582708` | `1.450023` | `1.077072` | `1.561780` | `1.583168` | `12.6038°` | `2.66e-15` |
| `fk77_phreatic_drained.slope` | `1.698377` | `1.841786` | `1.682029` | `1.077072` | `1.811666` | `1.840200` | `13.3266°` | `1.65e-13` |
| `acads_ex1a.slope` | `0.948372` | `0.985646` | `0.943286` | `1.046819` | `0.987450` | `0.984631` | `23.2508°` | `7.77e-16` |
| `high_ru.slope` | `1.438923` | `1.598383` | `1.440885` | `1.077072` | `1.551937` | `1.597857` | `13.5470°` | `4.77e-14` |
| `seismic_embankment.slope` | `1.091846` | `1.201315` | `1.096869` | `1.054911` | `1.157099` | `1.200158` | `22.9901°` | `1.72e-13` |

- **Overall max $F_s$ discrepancy vs SciPy oracle**: **`1.716e-13`** (requirement: `< 1e-11`).
- **Overall max $\theta^*$ discrepancy vs SciPy oracle**: **`2.278e-11 deg`** (requirement: `< 1e-10 deg`).
- **3-Backend cross-parity (`js` vs `wasm-gc` vs `native`)**: max drift **`5.151e-14`** across all 7 benchmarks and exact 64-char SHA-256 digest match.

---

## 3. Physical Invariance, Algebraic Identities & Literature Convergence

1. **SI vs Imperial Physical Unit Invariance**:
   - Identical physical geometry and soil parameters expressed in `SI` (`examples/fk77_dry.slope`) vs `IMPERIAL` (`examples/fk77_dry_imperial.slope`, `ft`/`psf`/`pcf`) produce:
     - MoonBit CLI max drift: **`4.441e-16`** (2 ULP of IEEE-754 `Double`).
     - Independent SciPy oracle max drift: **`4.441e-16`**.
   - Also verified on the full multi-hazard seismic + phreatic + surcharge + water-filled tension crack embankment (`< 1e-12`).
2. **Left-to-Right / Right-to-Left Mirror Symmetry Invariance**:
   - Reflecting `fk77_dry` horizontally flips `SlidingDirection::RightToLeft` to `LeftToRight` with **`< 1e-12`** drift across all 4 methods and $\theta^*$.
3. **Exact Spencer $\theta = 0$ Algebraic Reduction Proof (`invariants_wbtest.mbt`)**:
   - Verified across 5 benchmark slopes that Spencer's moment equation at $\theta = 0$ equals Bishop's Simplified ($|F_m(0) - F_{\text{Bishop}}| < 10^{-11}$) and Spencer's force equation at $\theta = 0$ equals Janbu's uncorrected force equilibrium ($|F_f(0) - F_{\text{Janbu},0}| < 10^{-11}$).
4. **Purely Cohesive ($\varphi' = 0$) Analytical Limit**:
   - Verified Fellenius == Bishop == Spencer $F_s$ (`< 1e-10`) and Janbu $b_1 = 0.69$.
5. **ACADS Benchmark EX1(a) Global Critical Circle Search**:
   - Grid scan + 3D Nelder-Mead simplex refinement converges to **Bishop $F_s = 0.9888$**, **Spencer $F_s = 0.9881$** (`refined = true`), matching Donald & Giam (1989) ACADS referee stability benchmark ($\approx 1.00$).
6. **Horizontal Drainage Remediation Snapshot Diff**:
   - Comparing `fk77_phreatic.slope` vs `fk77_phreatic_drained.slope` confirms Spencer $F_s$ rises from `1.5832` to `1.8402` ($\Delta F_s = \mathbf{+0.2570}$, **+16.23%**), with total base pore-water force reduced by over `400 kN/m` and `within_gate = true` (exit code `0`). Reversing the comparison (`fk77_dry` -> `fk77_phreatic`) triggers deterministic regression rejection (exit code `3`).

---

## 4. Measured 3-Backend Release Performance (`tools/bench_perf.py`)

Workload: end-to-end execution of `cmd/audit_suite` across all 7 geotechnical benchmarks (`30` slices each × 4 Limit Equilibrium methods including nested Brent Spencer solver + independent 8-panel quadrature audit + Cartesian equilibrium verification + FIPS 180-4 SHA-256 canonical digest).

Measured on Windows x64 (`moonc v1.0.0-rc3+59b6157b9`, 1 warmup + 5 timed runs):

| Target Backend | Runtime | 5-Run Median | Minimum | Output Parity |
|---|---|---:|---:|:---:|
| **JS (`--target js --release`)** | Node.js `v24.18.0` | **89.00 ms** | 85.61 ms | Exact (`5.15e-14`) |
| **Wasm-GC (`--target wasm-gc --release`)** | `moonrun 0.1.20261218` | **51.80 ms** | 45.63 ms | Exact (`5.15e-14`) |
| **Native (`--target native --release`)** | Native x64 binary | **47.66 ms** | 32.88 ms | Exact (`5.15e-14`) |

*(Note: measurements include full OS process startup and JSONL serialization overhead per run.)*

---

## 5. Static Hygiene Verification

- **Zero forbidden runtime primitives** (`.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`) across all non-test `.mbt` files (`types.mbt`, `sha256.mbt`, `parser.mbt`, `geometry.mbt`, `solver.mbt`, `search.mbt`, `benchmarks.mbt`, `audit.mbt`, `viz.mbt`, `js/api.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/main.mbt`).
- **Zero `rc3 [0102]` violations**, zero compiler warnings under `--deny-warn`.
