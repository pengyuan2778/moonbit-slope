///|
test "all 7 built-in geotechnical benchmarks pass strict independent SlopeAuditCertificate" {
  for name in @slope.benchmark_names() {
    let prof = match @slope.benchmark_by_name(name) {
      Ok(p) => p
      Err(e) => fail(e.message())
    }
    let circ = match prof.default_circle {
      Some(c) => c
      None => fail("benchmark missing default circle: " + name)
    }
    let an = match @slope.analyze_circle(prof, circ, num_slices=30) {
      Ok(a) => a
      Err(e) => fail(name + ": " + e.message())
    }
    let cert = @slope.audit_analysis(prof, an)
    assert_true(cert.certified)
    assert_eq(cert.findings.length(), 0)
    assert_eq(cert.canonical_sha256_hex.length(), 64)
    assert_true(cert.bishop_moment_residual_rel < 1.0e-9)
    assert_true(cert.spencer_closure_gap < 1.0e-9)
    assert_true(cert.spencer_force_x_residual_rel < 1.0e-9)
    assert_true(cert.spencer_force_y_residual_rel < 1.0e-9)
    assert_true(cert.spencer_moment_residual_rel < 1.0e-9)
  }
}

///|
test "audit_analysis fails closed on tampered equilibrium residuals and min_required_fs violation" {
  let prof = @slope.benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(prof, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // 1. Tamper Bishop Fs by +0.05 -> independent moment residual check MUST fail
  let tampered_bishop : @slope.StabilityAnalysis = {
    ..an,
    bishop: { ..an.bishop, fs: an.bishop.fs + 0.05, },
  }
  let c1 = @slope.audit_analysis(prof, tampered_bishop)
  assert_eq(c1.certified, false)
  assert_true(c1.bishop_moment_residual_rel > 0.01)

  // 2. Tamper Spencer closure gap -> audit MUST fail
  let tampered_spencer : @slope.StabilityAnalysis = {
    ..an,
    spencer: { ..an.spencer, closure_gap: 1.0e-4, },
  }
  let c2 = @slope.audit_analysis(prof, tampered_spencer)
  assert_eq(c2.certified, false)

  // 3. Enforce strict design threshold min_required_fs = 2.5 -> audit MUST fail
  let strict_cfg : @slope.AuditConfig = {
    ..@slope.default_audit_config(),
    min_required_fs: 2.5,
  }
  let c3 = @slope.audit_analysis(prof, an, config=strict_cfg)
  assert_eq(c3.certified, false)
  assert_true(c3.findings.length() >= 1)

  // 4. Enforce strict zero-tension guard -> uncracked cohesive crest triggers finding, while cracked seismic embankment passes
  let zero_tension_cfg : @slope.AuditConfig = {
    ..@slope.default_audit_config(),
    require_all_slices_positive_normal: true,
  }
  let c4 = @slope.audit_analysis(prof, an, config=zero_tension_cfg)
  assert_eq(c4.certified, false)
  let seis = @slope.benchmark_seismic_embankment()
  let sc = match seis.default_circle {
    Some(c) => c
    None => fail("missing seismic circle")
  }
  let an_s = match @slope.analyze_circle(seis, sc, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let c5 = @slope.audit_analysis(seis, an_s, config=zero_tension_cfg)
  assert_true(c5.certified)
}

///|
test "diff_analyses passes on horizontal drainage remediation and rejects stability regression" {
  let wet = @slope.benchmark_fk77_phreatic()
  let drained = @slope.benchmark_fk77_phreatic_drained()
  let dry = @slope.benchmark_fk77_dry()
  let circ = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_wet = match @slope.analyze_circle(wet, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_drn = match @slope.analyze_circle(drained, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_dry = match @slope.analyze_circle(dry, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let improved = @slope.diff_analyses(
    wet,
    a_wet,
    drained,
    a_drn,
    max_fs_drop=0.02,
  )
  assert_true(improved.within_gate)
  assert_true(improved.delta_spencer > 0.15)
  assert_true(improved.delta_pore_force_kn < -400.0)

  let regressed = @slope.diff_analyses(dry, a_dry, wet, a_wet, max_fs_drop=0.05)
  assert_eq(regressed.within_gate, false)
  assert_true(regressed.delta_spencer < -0.25)
}

///|
test "NIST FIPS 180-4 SHA-256 standard test vectors match exactly" {
  assert_eq(
    @slope.sha256_string_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @slope.sha256_string_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    @slope.sha256_string_hex(
      "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
}

///|
test "render_cross_section_svg emits valid SVG with soil hatches, phreatic line, contour grid, and XML escaping" {
  let prof = @slope.benchmark_seismic_embankment()
  let search = match
    @slope.search_critical_circle(
      prof,
      method_kind=BishopSimplified,
      num_slices=20,
      refine_nelder_mead=true,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  let cert = @slope.audit_analysis(prof, search.analysis)
  let svg = @slope.render_cross_section_svg(
    prof,
    search.analysis,
    cert,
    search~,
    title="Embankment <A&B>",
  )
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("</svg>"))
  assert_true(svg.contains("Embankment &lt;A&amp;B&gt;"))
  assert_true(svg.contains("AUDIT CERTIFIED"))
  assert_true(svg.contains("hatch0"))
  assert_true(svg.contains("Spencer Rigorous"))
  assert_true(svg.contains("Highway Traffic"))
}

///|
test "render_spencer_curve_svg emits valid Spencer F_f vs F_m crossover SVG" {
  let prof = @slope.benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(prof, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let svg = @slope.render_spencer_curve_svg(an)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("</svg>"))
  assert_true(svg.contains("Ff(theta)"))
  assert_true(svg.contains("Fm(theta)"))
  assert_true(svg.contains("theta*="))
}

///|
test "render_report_html emits self-contained offline HTML5 report with embedded SVGs, diff, and SHA-256" {
  let wet = @slope.benchmark_fk77_phreatic()
  let drained = @slope.benchmark_fk77_phreatic_drained()
  let circ = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_wet = match @slope.analyze_circle(wet, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_drn = match @slope.analyze_circle(drained, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let cert = @slope.audit_analysis(drained, a_drn)
  let diff = @slope.diff_analyses(wet, a_wet, drained, a_drn)
  let html = @slope.render_report_html(drained, a_drn, cert, diff~)
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains("</html>"))
  assert_true(html.contains("<svg "))
  assert_true(html.contains(cert.canonical_sha256_hex))
  assert_true(html.contains("Remediation Snapshot Comparison"))
  assert_true(html.contains("Slice-by-Slice Equilibrium Summary"))
}

///|
test "slice_circle fails closed on non-intersecting circle, excess tension crack, and invalid num_slices" {
  let prof = @slope.benchmark_fk77_dry()
  // Circle high in the sky -> GeometryError
  match @slope.slice_circle(prof, { xc: 20.0, yc: 80.0, radius: 10.0, }) {
    Err(@slope.SlopeError::GeometryError(_)) => ()
    _ => fail("Expected GeometryError for non-intersecting circle")
  }
  // Invalid num_slices -> ValidationError
  match
    @slope.slice_circle(
      prof,
      { xc: 18.288, yc: 27.432, radius: 24.384, },
      num_slices=2,
    ) {
    Err(@slope.SlopeError::ValidationError(_)) => ()
    _ => fail("Expected ValidationError for num_slices < 5")
  }
  // Excessive tension crack depth -> GeometryError
  let deep_crack : @slope.SlopeProfile = {
    ..prof,
    tension_crack: Some({ depth_m: 40.0, water_depth_m: 0.0, }),
  }
  match
    @slope.slice_circle(deep_crack, { xc: 18.288, yc: 27.432, radius: 24.384, }) {
    Err(@slope.SlopeError::GeometryError(_)) => ()
    _ => fail("Expected GeometryError when tension crack exceeds slip depth")
  }
}

///|
test "benchmark_by_name returns clear error for unknown identifier" {
  assert_eq(@slope.benchmark_names().length(), 7)
  match @slope.benchmark_by_name("nonexistent_benchmark") {
    Err(@slope.SlopeError::AuditError(msg)) =>
      assert_true(msg.contains("Unknown benchmark"))
    _ => fail("Expected AuditError for unknown benchmark")
  }
}
