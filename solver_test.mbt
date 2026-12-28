///|
test "Fredlund & Krahn (1977) Ex 1 homogeneous dry slope matches published 4-method equilibrium" {
  let prof = @slope.benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing default circle")
  }
  let an = match @slope.analyze_circle(prof, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // Published Fredlund & Krahn (1977) Table 1 neighborhood: Fell ~1.92, Bishop ~2.07, Spencer ~2.07
  assert_true(an.fellenius.fs > 1.88 && an.fellenius.fs < 1.96)
  assert_true(an.bishop.fs > 2.03 && an.bishop.fs < 2.11)
  assert_true(an.spencer.fs > 2.03 && an.spencer.fs < 2.11)
  assert_true(an.fellenius.fs < an.bishop.fs)
  assert_true(an.janbu.correction_f0 > 1.02 && an.janbu.correction_f0 < 1.14)
  assert_true(an.janbu.corrected_fs > an.janbu.uncorrected_fs)
  // Rigorous equilibrium residuals < 1e-11
  assert_true(an.bishop.moment_residual_rel < 1.0e-11)
  assert_true(an.spencer.closure_gap < 1.0e-10)
  assert_true(an.spencer.force_x_residual_rel < 1.0e-11)
  assert_true(an.spencer.force_y_residual_rel < 1.0e-11)
  assert_true(an.spencer.moment_residual_rel < 1.0e-11)
}

///|
test "Fredlund & Krahn (1977) Ex 2 weak clay seam significantly reduces Fs vs dry homogeneous slope" {
  let dry = @slope.benchmark_fk77_dry()
  let weak = @slope.benchmark_fk77_weak_layer()
  let circ = match dry.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_dry = match @slope.analyze_circle(dry, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_weak = match @slope.analyze_circle(weak, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // Weak clay seam (c'=0, phi'=10 deg) cuts across base -> large stability drop
  assert_true(a_weak.spencer.fs < a_dry.spencer.fs - 0.35)
  assert_true(a_weak.bishop.fs < a_dry.bishop.fs - 0.35)
  let mut weak_slices = 0
  for s in a_weak.discretization.slices {
    if s.layer_index == 1 {
      weak_slices = weak_slices + 1
    }
  }
  assert_true(weak_slices >= 8)
  assert_true(a_weak.spencer.closure_gap < 1.0e-10)
}

///|
test "Fredlund & Krahn (1977) Ex 3 phreatic water table vs horizontal drainage remediation" {
  let dry = @slope.benchmark_fk77_dry()
  let wet = @slope.benchmark_fk77_phreatic()
  let drained = @slope.benchmark_fk77_phreatic_drained()
  let circ = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_dry = match @slope.analyze_circle(dry, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_wet = match @slope.analyze_circle(wet, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_drn = match @slope.analyze_circle(drained, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true(a_wet.discretization.total_pore_force_kn > 500.0)
  assert_true(
    a_drn.discretization.total_pore_force_kn <
    a_wet.discretization.total_pore_force_kn * 0.6,
  )
  assert_true(a_wet.spencer.fs < a_drn.spencer.fs)
  assert_true(a_drn.spencer.fs < a_dry.spencer.fs)
  assert_true(a_wet.spencer.closure_gap < 1.0e-10)
  assert_true(a_drn.spencer.closure_gap < 1.0e-10)
}

///|
test "ACADS Benchmark EX1(a) critical circle search converges to published referee Fs ~ 0.99-1.00" {
  let acads = @slope.benchmark_acads_ex1a()
  let res = match
    @slope.search_critical_circle(
      acads,
      method_kind=BishopSimplified,
      num_slices=30,
      refine_nelder_mead=true,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(res.valid_circles > 20)
  assert_true(res.grid_points.length() >= 10)
  // Donald & Giam (1989) ACADS EX1(a) referee value is 1.00 (circular Bishop/Spencer ~0.98-1.00)
  assert_true(res.critical_fs >= 0.96 && res.critical_fs <= 1.015)
  assert_true(res.critical_fs <= res.grid_best_fs + 1.0e-9)
  assert_true(
    res.analysis.spencer.fs >= 0.96 && res.analysis.spencer.fs <= 1.015,
  )
  assert_true(res.analysis.spencer.closure_gap < 1.0e-9)
}

///|
test "high pore-pressure ratio r_u=0.35 embankment reduces Fs cleanly" {
  let dry = @slope.benchmark_fk77_dry()
  let hru = @slope.benchmark_high_ru()
  let circ = match hru.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_dry = match @slope.analyze_circle(dry, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_ru = match @slope.analyze_circle(hru, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true(a_ru.discretization.total_pore_force_kn > 800.0)
  assert_true(a_ru.spencer.fs < a_dry.spencer.fs - 0.3)
  assert_true(a_ru.fellenius.fs < a_ru.bishop.fs)
  assert_true(a_ru.spencer.closure_gap < 1.0e-10)
}

///|
test "multi-hazard seismic embankment (LeftToRight, 2 layers, water, surcharge, crack, kh=0.15) solves rigorously" {
  let prof = @slope.benchmark_seismic_embankment()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(prof, circ, num_slices=35) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_eq(an.discretization.direction, @slope.SlidingDirection::LeftToRight)
  assert_true(an.discretization.crack_water_force_kn > 2.5)
  assert_true(an.discretization.total_surcharge_kn > 100.0)
  assert_true(an.discretization.total_pore_force_kn > 100.0)
  assert_true(an.bishop.min_m_alpha >= 0.2)
  assert_true(an.spencer.closure_gap < 1.0e-10)
  assert_true(an.spencer.force_x_residual_rel < 1.0e-10)
  assert_true(an.spencer.force_y_residual_rel < 1.0e-10)
  assert_true(an.spencer.moment_residual_rel < 1.0e-10)
  let cert = @slope.audit_analysis(prof, an)
  assert_true(cert.certified)
}

///|
test "mirror symmetry invariance (LeftToRight vs RightToLeft reflection) yields < 1e-12 Fs drift" {
  let orig = @slope.benchmark_fk77_dry()
  let x_mirror = 60.0
  // Reflect ground x -> x_mirror - x and reverse order so x remains strictly increasing
  let rev_ground : Array[@slope.Point2D] = []
  let mut i = orig.ground.length() - 1
  while i >= 0 {
    let p = orig.ground[i]
    rev_ground.push({ x: x_mirror - p.x, y: p.y, })
    i = i - 1
  }
  let orig_c = match orig.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let mir_c : @slope.SlipCircle = {
    xc: x_mirror - orig_c.xc,
    yc: orig_c.yc,
    radius: orig_c.radius,
  }
  let mirrored : @slope.SlopeProfile = {
    ..orig,
    name: "Mirrored FK77 Dry",
    ground: rev_ground,
    default_circle: Some(mir_c),
  }
  let a1 = match @slope.analyze_circle(orig, orig_c, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a2 = match @slope.analyze_circle(mirrored, mir_c, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_eq(a1.discretization.direction, @slope.SlidingDirection::RightToLeft)
  assert_eq(a2.discretization.direction, @slope.SlidingDirection::LeftToRight)
  assert_true((a1.fellenius.fs - a2.fellenius.fs).abs() < 1.0e-12)
  assert_true((a1.bishop.fs - a2.bishop.fs).abs() < 1.0e-12)
  assert_true((a1.janbu.corrected_fs - a2.janbu.corrected_fs).abs() < 1.0e-12)
  assert_true((a1.spencer.fs - a2.spencer.fs).abs() < 1.0e-12)
  assert_true((a1.spencer.theta_deg - a2.spencer.theta_deg).abs() < 1.0e-11)
}

///|
test "purely cohesive undrained clay (phi=0) gives exact Fellenius == Bishop == Spencer Fs and Janbu b1=0.69" {
  let undrained : @slope.SlopeProfile = {
    name: "Undrained Clay Phi=0",
    source_units: SI,
    ground: [
      { x: 0.0, y: 10.0, },
      { x: 15.0, y: 10.0, },
      { x: 35.0, y: 20.0, },
      { x: 55.0, y: 20.0, },
    ],
    layers: [
      {
        name: "Undrained Clay",
        top_boundary: [],
        cohesion_kpa: 40.0,
        friction_deg: 0.0,
        unit_weight_kn_m3: 18.0,
        sat_unit_weight_kn_m3: 18.0,
        ru: 0.0,
        color_hex: "#a88d71",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: @slope.DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({ xc: 20.0, yc: 34.0, radius: 26.0, }),
    default_slip_surface: [],
  }
  let circ = match undrained.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(undrained, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // When phi=0, m_alpha = cos(alpha), so Bishop, Fellenius, and Spencer moment equation are identically equal!
  assert_true((an.fellenius.fs - an.bishop.fs).abs() < 1.0e-11)
  assert_true((an.spencer.fs - an.bishop.fs).abs() < 1.0e-10)
  assert_true((an.janbu.b1_coeff - 0.69).abs() < 1.0e-12)
}

///|
test "purely frictional dry sand (c=0) satisfies infinite-slope lower bound and Janbu b1=0.31" {
  let sand : @slope.SlopeProfile = {
    name: "Dry Sand c=0",
    source_units: SI,
    ground: [
      { x: 0.0, y: 10.0, },
      { x: 20.0, y: 10.0, },
      { x: 40.0, y: 20.0, },
      { x: 60.0, y: 20.0, },
    ],
    layers: [
      {
        name: "Cohesionless Sand",
        top_boundary: [],
        cohesion_kpa: 0.0,
        friction_deg: 35.0,
        unit_weight_kn_m3: 19.0,
        sat_unit_weight_kn_m3: 19.0,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: @slope.DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({ xc: 25.0, yc: 36.0, radius: 26.0, }),
    default_slip_surface: [],
  }
  let circ = match sand.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(sand, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // Infinite-slope lower bound for 2H:1V (tan beta = 0.5) and phi=35 deg is tan(35)/0.5 = 1.4004
  assert_true(an.bishop.fs >= 1.40)
  assert_true(an.spencer.fs >= 1.40)
  assert_true((an.janbu.b1_coeff - 0.31).abs() < 1.0e-12)
}

///|
test "seismic coefficient kh and crest surcharge monotonically decrease Factor of Safety" {
  let base = @slope.benchmark_fk77_dry()
  let circ = match base.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let with_kh1 : @slope.SlopeProfile = {
    ..base,
    seismic: { kh: 0.10, kv: 0.0, },
  }
  let with_kh2 : @slope.SlopeProfile = {
    ..base,
    seismic: { kh: 0.20, kv: 0.0, },
  }
  let with_q : @slope.SlopeProfile = {
    ..base,
    surcharges: [
      { label: "Crest Load", x_start: 34.0, x_end: 46.0, pressure_kpa: 40.0, },
    ],
  }
  let a0 = match @slope.analyze_circle(base, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a1 = match @slope.analyze_circle(with_kh1, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a2 = match @slope.analyze_circle(with_kh2, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let aq = match @slope.analyze_circle(with_q, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true(a0.spencer.fs > a1.spencer.fs)
  assert_true(a1.spencer.fs > a2.spencer.fs)
  assert_true(a0.spencer.fs > aq.spencer.fs)
}

///|
test "critical search honors explicit entry/exit bounds and Spencer objective" {
  let prof = @slope.benchmark_fk77_dry()
  let b : @slope.SearchBounds = {
    xc_min: 14.0,
    xc_max: 24.0,
    yc_min: 24.0,
    yc_max: 36.0,
    radius_min: 18.0,
    radius_max: 30.0,
    nx: 5,
    ny: 5,
    nr: 7,
    x_entry_min: Some(32.0),
    x_entry_max: Some(52.0),
    x_exit_min: Some(2.0),
    x_exit_max: Some(15.0),
  }
  let res = match
    @slope.search_critical_circle(
      prof,
      method_kind=Spencer,
      bounds=b,
      num_slices=20,
      refine_nelder_mead=true,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(res.analysis.discretization.x_entry >= 32.0 - 1.0e-6)
  assert_true(res.analysis.discretization.x_entry <= 52.0 + 1.0e-6)
  assert_true(res.analysis.discretization.x_exit >= 2.0 - 1.0e-6)
  assert_true(res.analysis.discretization.x_exit <= 15.0 + 1.0e-6)
  assert_true(res.critical_fs > 1.5 && res.critical_fs < 2.2)
}

///|
test "slice convergence stability between 20, 40, and 80 slices is smooth and tight" {
  let prof = @slope.benchmark_fk77_phreatic()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a20 = match @slope.analyze_circle(prof, circ, num_slices=20) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a40 = match @slope.analyze_circle(prof, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a80 = match @slope.analyze_circle(prof, circ, num_slices=80) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a40.spencer.fs - a20.spencer.fs).abs() < 0.015)
  assert_true((a80.spencer.fs - a40.spencer.fs).abs() < 0.006)
}
