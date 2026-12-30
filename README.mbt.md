# MoonBit Slope Executable Public API Guide (`README.mbt.md`)

Package: [`pengyuan2778/slope`](https://mooncakes.io/docs/pengyuan2778/slope) (`moon add pengyuan2778/slope`) | Repository: [`https://github.com/pengyuan2778/moonbit-slope`](https://github.com/pengyuan2778/moonbit-slope) | Minimum toolchain: `moonc >= 1.0.0-rc3`.

All code blocks below are executable MoonBit documentation tests (`mbt check`) compiled and verified automatically by `moon test` (debug & `--release`) across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Four-Method Limit Equilibrium Analysis (Fredlund & Krahn 1977 Benchmark)

```mbt check
///|
test "readme Fredlund & Krahn 1977 4-method analysis and Spencer equilibrium closure" {
  let profile = @slope.benchmark_fk77_dry()
  let circle = match profile.default_circle {
    Some(c) => c
    None => fail("missing default circle")
  }
  let analysis = match @slope.analyze_circle(profile, circle, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true(analysis.fellenius.fs < analysis.bishop.fs)
  assert_true(analysis.bishop.fs > 2.0 && analysis.bishop.fs < 2.15)
  assert_true(analysis.spencer.closure_gap < 1.0e-10)
  assert_true(analysis.spencer.force_x_residual_rel < 1.0e-11)
  assert_true(analysis.spencer.moment_residual_rel < 1.0e-11)
}
```

## 2. Physical Unit Invariance (SI `m/kPa/kN·m⁻³` vs Imperial `ft/psf/pcf`)

```mbt check
///|
test "readme SI vs Imperial unit invariance under 1e-12 Fs drift" {
  let si_profile = @slope.benchmark_fk77_dry()
  let imp_text = @slope.serialize_slope(si_profile, units=Imperial)
  let imp_profile = match @slope.parse_slope(imp_text) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  let c_si = match si_profile.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let c_imp = match imp_profile.default_circle {
    Some(c) => c
    None => fail("missing imperial circle")
  }
  let a_si = match @slope.analyze_circle(si_profile, c_si, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_imp = match @slope.analyze_circle(imp_profile, c_imp, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a_si.bishop.fs - a_imp.bishop.fs).abs() < 1.0e-12)
  assert_true((a_si.spencer.fs - a_imp.spencer.fs).abs() < 1.0e-12)
}
```

## 3. Global Critical Slip-Circle Search (ACADS EX1(a) Benchmark)

```mbt check
///|
test "readme ACADS EX1(a) critical slip circle grid plus Nelder-Mead optimization" {
  let acads = @slope.benchmark_acads_ex1a()
  let result = match
    @slope.search_critical_circle(
      acads,
      method_kind=BishopSimplified,
      num_slices=25,
      refine_nelder_mead=true,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(result.critical_fs >= 0.96 && result.critical_fs <= 1.015)
  assert_true(result.analysis.spencer.closure_gap < 1.0e-9)
}
```

## 4. Horizontal Drainage Remediation Snapshot Diff Gate

```mbt check
///|
test "readme phreatic drainage remediation diff quantifies Fs improvement" {
  let baseline = @slope.benchmark_fk77_phreatic()
  let remediated = @slope.benchmark_fk77_phreatic_drained()
  let circle = match baseline.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_base = match @slope.analyze_circle(baseline, circle, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_rem = match @slope.analyze_circle(remediated, circle, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let diff = @slope.diff_analyses(baseline, a_base, remediated, a_rem)
  assert_true(diff.within_gate)
  assert_true(diff.delta_spencer > 0.15)
  assert_true(diff.delta_pore_force_kn < 0.0)
}
```

## 5. Independent Equilibrium Audit Certificate, Cross-Section SVG & HTML5 Report

```mbt check
///|
test "readme audit certificate, cross-section SVG, and offline HTML report" {
  let profile = @slope.benchmark_seismic_embankment()
  let circle = match profile.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let analysis = match @slope.analyze_circle(profile, circle, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let cert = @slope.audit_analysis(profile, analysis)
  assert_true(cert.certified)
  assert_eq(cert.canonical_sha256_hex.length(), 64)

  let svg = @slope.render_cross_section_svg(profile, analysis, cert)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("AUDIT CERTIFIED"))

  let html = @slope.render_report_html(profile, analysis, cert)
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains(cert.canonical_sha256_hex))
}
```

## 6. Non-Circular Composite Slip, Newmark Yield Acceleration `k_y` & Drawdown Sweep

```mbt check
///|
test "readme non-circular weak-layer Spencer, seismic yield acceleration ky, and water-table drawdown" {
  // 1. Non-circular composite slip surface along Fredlund & Krahn weak clay seam
  let weak = @slope.benchmark_fk77_weak_layer()
  let comp = @slope.benchmark_fk77_composite_slip()
  let nc = match @slope.analyze_noncircular(weak, comp, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true(nc.spencer.closure_gap < 1.0e-10)
  assert_true(nc.moment_origin_invariance_err < 1.0e-11)
  assert_true(@slope.audit_noncircular(weak, nc).certified)

  // 2. Newmark seismic yield acceleration k_y where Spencer F_s(k_y) == 1.0
  let wet = @slope.benchmark_fk77_phreatic()
  let circ = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let ky = match
    @slope.solve_yield_acceleration(wet, circ, method_kind=Spencer) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true((ky.fs_at_yield - 1.0).abs() < 1.0e-10)
  assert_true(ky.yield_kh > 0.15 && ky.yield_kh < 0.4)

  // 3. Water-table drawdown sensitivity sweep
  let sweep = match
    @slope.sweep_water_table(wet, circ, [-3.0, -1.5, 0.0, 1.5]) {
    Ok(s) => s
    Err(e) => fail(e.message())
  }
  assert_true(sweep.monotone_decreasing_with_rise)
  assert_true(sweep.points[0].spencer_fs > sweep.points[3].spencer_fs)
}
```

## 7. Morgenstern-Price (1965) GLE, Non-Circular Optimization & Probabilistic Reliability (`beta`, `P_f`)

```mbt check
///|
test "readme Morgenstern-Price GLE HalfSine, non-circular search/HTML, and FOSM + Monte Carlo reliability" {
  // 1. Morgenstern-Price (1965) GLE with HalfSine interslice function + independent audit
  let dry = @slope.benchmark_fk77_dry()
  let circ = match dry.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let disc = match @slope.slice_circle(dry, circ, num_slices=30) {
    Ok(d) => d
    Err(e) => fail(e.message())
  }
  let mp = match @slope.solve_morgenstern_price(disc, interslice_fn=HalfSine) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(mp.closure_gap < 1.0e-10)
  assert_true(mp.moment_origin_invariance_err < 1.0e-11)
  assert_true(@slope.audit_morgenstern_price(dry, disc, mp).certified)

  // 2. Embedded SLIP_SURFACE non-circular search + offline SVG/HTML report
  let comp = @slope.benchmark_fk77_weak_layer_composite()
  let nc_sr = match
    @slope.search_critical_noncircular(
      comp,
      comp.default_slip_surface,
      method_kind=Spencer,
      num_slices=20,
      max_passes=3,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  let nc_cert = @slope.audit_noncircular(comp, nc_sr.analysis)
  assert_true(nc_cert.certified)
  let nc_svg = @slope.render_noncircular_section_svg(
    comp,
    nc_sr.analysis,
    nc_cert,
  )
  assert_true(nc_svg.has_prefix("<svg "))

  // 3. Duncan (2000) FOSM & deterministic SplitMix64 Monte Carlo reliability
  let uncs : Array[@slope.LayerUncertainty] = [
    {
      layer_index: 0,
      cov_cohesion: 0.2,
      cov_friction: 0.1,
      cov_unit_weight: 0.05,
      cov_ru: 0.0,
    },
  ]
  let fosm = match
    @slope.analyze_reliability_fosm(
      dry,
      circ,
      uncs,
      method_kind=BishopSimplified,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(fosm.beta_lognormal > 2.5 && fosm.pf_lognormal < 0.01)

  let mc = match
    @slope.analyze_reliability_mc(
      dry,
      circ,
      uncs,
      method_kind=BishopSimplified,
      samples=40,
      seed=20261228UL,
      num_slices=20,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_eq(mc.valid_samples, 40)
  assert_true(mc.mean_fs > 1.8 && mc.mean_fs < 2.3)
}
```
