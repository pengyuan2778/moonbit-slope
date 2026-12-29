# Provenance & Licensing Audit (`SOURCES.md`)

Every source file, mathematical formulation, and geotechnical benchmark fixture in `moonbit-slope` (`pengyuan2778/slope@0.1.0`) is classified under a strict 3-tier legal provenance model. No proprietary software files (e.g., SLOPE/W `.gsz`, Slide2 `.slmd`), no third-party source code, and no GPL/LGPL assets are copied or bundled.

## 3-Tier Provenance Table

| Asset / Component | Tier | Provenance & Basis | License / Status |
|---|---|---|---|
| Core MoonBit library (`*.mbt`, `js/*.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/*.mbt`) | **Tier 1: Original Clean-Room Work** | Written from scratch in MoonBit 1.0 (`moonc v1.0.0-rc3`) using only `moonbitlang/core` | Apache-2.0 (`LICENSE` verbatim OSI SHA-256 `cfc7749b...`) |
| `examples/seismic_embankment.slope` | **Tier 1: Original Synthetic Engineering Fixture** | Clean-room multi-layer embankment combining phreatic seepage, crest surcharge (`20 kPa`), water-filled tension crack (`z_c = 1.5 m`, `z_w = 0.75 m`), and pseudostatic seismic loading (`k_h = 0.15`, `k_v = 0.05`) | Apache-2.0 |
| `examples/fk77_phreatic_drained.slope` | **Tier 1: Original Remediation Variant** | Clean-room horizontal-drainage remediation scenario lowering the phreatic water table of `fk77_phreatic.slope` for quantitative `diff` verification | Apache-2.0 |
| `examples/fk77_dry_imperial.slope` | **Tier 1: Original Unit-Invariance Twin Fixture** | Exact Imperial (`ft` / `psf` / `pcf`, international foot `0.3048 m`, exact NIST `lbf = 4.4482216152605 N`) expression of `fk77_dry.slope` verifying `< 1e-12` SI-vs-Imperial physical unit invariance | Apache-2.0 |
| `sha256.mbt` constants & test vectors | **Tier 2: Public Domain Specification** | NIST FIPS PUB 180-4 SHA-256 initial hash values, round constants, and test vectors (U.S. federal government work, 17 U.S.C. § 105) | Public Domain |
| `examples/fk77_dry.slope`, `examples/fk77_weak_layer.slope`, `examples/fk77_weak_layer_composite.slope`, `examples/fk77_phreatic.slope`, `examples/high_ru.slope` | **Tier 3: Original Re-Encoding of Uncopyrightable Factual Literature Tables** | Clean-room `.slope` encodings of classical 2H:1V slope geometry (`H = 40 ft = 12.192 m`), weak clay seam composite slip surface, and soil strength parameters published in Fredlund & Krahn (1977), *Canadian Geotechnical Journal* 14(3): 429–439 (DOI: `10.1139/t77-045`) and Bishop & Morgenstern (1960), *Géotechnique* 10(4): 129–150 | Clean-Room Factual Re-Encoding (Apache-2.0 file encoding) |
| `examples/acads_ex1a.slope` | **Tier 3: Original Re-Encoding of Uncopyrightable Factual Literature Tables** | Clean-room `.slope` encoding of ACADS Example 1(a) (`H = 10 m`, 2H:1V, `c' = 3.0 kPa`, `phi' = 19.6 deg`, `gamma = 20.0 kN/m^3`, referee `F_s ≈ 1.00`) published in Donald & Giam (1989), *ACADS Soil Slope Stability Programs Review* | Clean-Room Factual Re-Encoding (Apache-2.0 file encoding) |
| Limit Equilibrium, Seismic & Reliability equations (Fellenius 1927, Bishop 1955, Janbu 1954/1956, Morgenstern-Price 1965, Newmark 1965, Spencer 1967/1973, Duncan 2000) | **Tier 3: Published Scientific & Engineering Equations** | Uncopyrightable static force/moment equilibrium, GLE interslice marching, yield-acceleration, and FOSM reliability equations implemented cleanly from published geotechnical literature | Clean-Room Scientific Implementation |
| `verification/verify_oracle.py` | **Offline Verification Only (Excluded from Package)** | Independent Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) numerical verification oracle executed offline in local/CI checks; excluded from `moon package` via `.moonignore` and enforced by `tools/verify-package.py` + `tools/ci-package.py` | Apache-2.0 script calling external Python/NumPy/SciPy |

## License & Archive Integrity Pinning

- `LICENSE` is installed verbatim from the official OSI Apache-2.0 text (`11358` bytes, LF line endings).
- Exact SHA-256 digest: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`.
- `.gitattributes` pins `LICENSE text eol=lf` so cross-platform Git checkouts never alter line endings or SHA-256.
- `.moonignore` excludes `verification/` from the Mooncakes package archive; `tools/verify-package.py` and `tools/ci-package.py` (10 adversarial mutants) mechanically reject any altered `LICENSE` or leaked `verification/` entry.
