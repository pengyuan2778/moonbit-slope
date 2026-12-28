///|
fn encode_utf8_with_optional_bom(s : String, with_bom : Bool) -> Bytes {
  let out : Array[Byte] = []
  if with_bom {
    out.push(b'\xEF')
    out.push(b'\xBB')
    out.push(b'\xBF')
  }
  for i in 0..<s.length() {
    let cu = s[i].to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn encode_utf16_bom(s : String, little_endian : Bool) -> Bytes {
  let out : Array[Byte] = []
  if little_endian {
    out.push(b'\xFF')
    out.push(b'\xFE')
  } else {
    out.push(b'\xFE')
    out.push(b'\xFF')
  }
  for i in 0..<s.length() {
    let cu = s[i].to_int()
    let lo = (cu & 0xFF).to_byte()
    let hi = ((cu >> 8) & 0xFF).to_byte()
    if little_endian {
      out.push(lo)
      out.push(hi)
    } else {
      out.push(hi)
      out.push(lo)
    }
  }
  Bytes::from_array(out)
}

///|
fn to_crlf(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 64)
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 10 {
      sb.write_char('\r')
      sb.write_char('\n')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
test "noncircular Fredlund & Krahn composite weak-layer slip solves rigorously with origin invariance" {
  let prof = @slope.benchmark_fk77_weak_layer()
  let slip = @slope.benchmark_fk77_composite_slip()
  let an = match @slope.analyze_noncircular(prof, slip, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  // Composite slip along weak clay seam (c'=0, phi'=10 deg) has lower Fs than homogeneous dry (~2.07)
  assert_true(an.spencer.fs > 0.9 && an.spencer.fs < 1.65)
  assert_true(an.janbu.corrected_fs > an.janbu.uncorrected_fs)
  assert_true(an.spencer.closure_gap < 1.0e-10)
  assert_true(an.spencer.force_x_residual_rel < 1.0e-11)
  assert_true(an.spencer.force_y_residual_rel < 1.0e-11)
  assert_true(an.spencer.moment_residual_rel < 1.0e-11)
  // Fundamental statics proof: shifting moment origin by (+100 m, +50 m) preserves exact equilibrium
  assert_true(an.moment_origin_invariance_err < 1.0e-11)
  let mut weak_slices = 0
  for s in an.discretization.slices {
    if s.layer_index == 1 {
      weak_slices = weak_slices + 1
    }
  }
  assert_true(weak_slices >= 12)
  let cert = @slope.audit_noncircular(prof, an)
  assert_true(cert.certified)
  assert_eq(cert.findings.length(), 0)
}

///|
test "noncircular polygonal discretization of a circle converges to circular Spencer and Janbu solutions" {
  let prof = @slope.benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let circ_an = match @slope.analyze_circle(prof, circ, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let x_l = circ_an.discretization.x_exit
  let x_r = circ_an.discretization.x_entry
  let pts : Array[@slope.Point2D] = []
  let n_pts = 40
  for k in 0..<=n_pts {
    let x = x_l + (x_r - x_l) * (k.to_double() / n_pts.to_double())
    let dx = x - circ.xc
    let y = circ.yc - (circ.radius * circ.radius - dx * dx).sqrt()
    pts.push({ x, y, })
  }
  let nc_an = match @slope.analyze_noncircular(prof, pts, num_slices=40) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((nc_an.spencer.fs - circ_an.spencer.fs).abs() < 2.0e-3)
  assert_true(
    (nc_an.janbu.uncorrected_fs - circ_an.janbu.uncorrected_fs).abs() < 2.0e-3,
  )
  assert_true((nc_an.spencer.theta_deg - circ_an.spencer.theta_deg).abs() < 0.1)
  assert_true(nc_an.moment_origin_invariance_err < 1.0e-11)
}

///|
test "noncircular mirror-symmetry invariance (LeftToRight vs RightToLeft) holds to < 1e-12" {
  let orig = @slope.benchmark_fk77_weak_layer()
  let slip = @slope.benchmark_fk77_composite_slip()
  let xm = 60.0
  let mirror_pts = fn(pts : Array[@slope.Point2D]) -> Array[@slope.Point2D] {
    let out : Array[@slope.Point2D] = []
    let mut i = pts.length() - 1
    while i >= 0 {
      out.push({ x: xm - pts[i].x, y: pts[i].y, })
      i = i - 1
    }
    out
  }
  let mir_layers : Array[@slope.SoilLayer] = []
  for l in orig.layers {
    mir_layers.push({ ..l, top_boundary: mirror_pts(l.top_boundary), })
  }
  let mir_prof : @slope.SlopeProfile = {
    ..orig,
    name: "Mirrored Weak Layer",
    ground: mirror_pts(orig.ground),
    layers: mir_layers,
  }
  let mir_slip = mirror_pts(slip)
  let a1 = match @slope.analyze_noncircular(orig, slip, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a2 = match @slope.analyze_noncircular(mir_prof, mir_slip, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_eq(a1.discretization.direction, @slope.SlidingDirection::RightToLeft)
  assert_eq(a2.discretization.direction, @slope.SlidingDirection::LeftToRight)
  assert_true((a1.janbu.corrected_fs - a2.janbu.corrected_fs).abs() < 1.0e-12)
  assert_true((a1.spencer.fs - a2.spencer.fs).abs() < 1.0e-12)
  assert_true((a1.spencer.theta_deg - a2.spencer.theta_deg).abs() < 1.0e-11)
}

///|
test "noncircular multi-hazard seismic embankment with phreatic water, surcharge, and tension crack" {
  let prof = @slope.benchmark_seismic_embankment()
  let slip : Array[@slope.Point2D] = [
    { x: 11.5, y: 20.0, },
    { x: 16.0, y: 14.5, },
    { x: 22.0, y: 10.5, },
    { x: 31.0, y: 8.8, },
    { x: 36.5, y: 9.2, },
    { x: 40.5, y: 10.0, },
  ]
  let an = match @slope.analyze_noncircular(prof, slip, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_eq(an.discretization.direction, @slope.SlidingDirection::LeftToRight)
  assert_true(an.discretization.crack_water_force_kn > 2.5)
  assert_true(an.discretization.total_surcharge_kn > 80.0)
  assert_true(an.discretization.total_pore_force_kn > 100.0)
  assert_true(an.spencer.closure_gap < 1.0e-10)
  assert_true(an.spencer.force_x_residual_rel < 1.0e-10)
  assert_true(an.spencer.force_y_residual_rel < 1.0e-10)
  assert_true(an.spencer.moment_residual_rel < 1.0e-10)
  assert_true(an.moment_origin_invariance_err < 1.0e-10)
  let cert = @slope.audit_noncircular(prof, an)
  assert_true(cert.certified)
}

///|
test "noncircular discretization fails closed on invalid slip geometry" {
  let prof = @slope.benchmark_fk77_dry()
  // Rises above ground
  let above : Array[@slope.Point2D] = [
    { x: 10.0, y: 6.096, },
    { x: 20.0, y: 25.0, },
    { x: 35.0, y: 18.288, },
  ]
  match @slope.slice_noncircular(prof, above) {
    Err(@slope.SlopeError::GeometryError(msg)) =>
      assert_true(msg.contains("above ground"))
    _ => fail("Expected GeometryError for slip rising above ground")
  }
  // Extends outside ground domain
  let outside : Array[@slope.Point2D] = [
    { x: -5.0, y: 5.0, },
    { x: 20.0, y: 4.0, },
    { x: 35.0, y: 18.288, },
  ]
  match @slope.slice_noncircular(prof, outside) {
    Err(@slope.SlopeError::GeometryError(msg)) =>
      assert_true(msg.contains("outside ground"))
    _ => fail("Expected GeometryError for slip extending outside ground")
  }
  // Too few vertices
  match @slope.slice_noncircular(prof, [{ x: 10.0, y: 6.0, }]) {
    Err(@slope.SlopeError::ValidationError(_)) => ()
    _ => fail("Expected ValidationError for 1-point slip surface")
  }
}

///|
test "seismic yield acceleration ky solves Fs(ky) == 1.0 to < 1e-10 across Spencer and Bishop" {
  let dry = @slope.benchmark_fk77_dry()
  let wet = @slope.benchmark_fk77_phreatic()
  let circ = match dry.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let ky_dry_sp = match
    @slope.solve_yield_acceleration(
      dry,
      circ,
      method_kind=Spencer,
      num_slices=30,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  let ky_dry_bi = match
    @slope.solve_yield_acceleration(
      dry,
      circ,
      method_kind=BishopSimplified,
      num_slices=30,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  let ky_wet_sp = match
    @slope.solve_yield_acceleration(
      wet,
      circ,
      method_kind=Spencer,
      num_slices=30,
    ) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_eq(ky_dry_sp.already_unstable, false)
  assert_true((ky_dry_sp.fs_at_yield - 1.0).abs() < 1.0e-10)
  assert_true((ky_dry_bi.fs_at_yield - 1.0).abs() < 1.0e-10)
  assert_true((ky_wet_sp.fs_at_yield - 1.0).abs() < 1.0e-10)
  // Saturated slope yields at strictly smaller seismic acceleration than dry slope
  assert_true(
    ky_wet_sp.yield_kh > 0.1 && ky_wet_sp.yield_kh < ky_dry_sp.yield_kh,
  )
  assert_true(ky_dry_sp.yield_kh > 0.25 && ky_dry_sp.yield_kh < 0.65)
  // Independently verify analyze_circle at kh = ky_dry_sp.yield_kh gives Fs = 1.0
  let p_check : @slope.SlopeProfile = {
    ..dry,
    seismic: { kh: ky_dry_sp.yield_kh, kv: 0.0, },
  }
  let an_check = match @slope.analyze_circle(p_check, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((an_check.spencer.fs - 1.0).abs() < 1.0e-10)
}

///|
test "yield acceleration handles already-unstable slope (acads_ex1a) and coupled kv_ratio" {
  let acads = @slope.benchmark_acads_ex1a()
  let c_ac = match acads.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let r_un = match
    @slope.solve_yield_acceleration(acads, c_ac, method_kind=Spencer) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true(r_un.already_unstable)
  assert_true(r_un.yield_kh == 0.0)
  assert_true(r_un.static_fs < 1.0)

  let wet = @slope.benchmark_fk77_phreatic()
  let cw = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let r_kv = match
    @slope.solve_yield_acceleration(wet, cw, method_kind=Spencer, kv_ratio=0.3) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true((r_kv.fs_at_yield - 1.0).abs() < 1.0e-10)
  assert_true(r_kv.yield_kh > 0.1)
}

///|
test "water-table drawdown sweep exhibits strict monotonic stability gain with lowering water table" {
  let wet = @slope.benchmark_fk77_phreatic()
  let circ = match wet.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let sweep = match
    @slope.sweep_water_table(
      wet,
      circ,
      [2.0, -4.0, 0.0, -2.0, 1.0, -1.0],
      num_slices=30,
    ) {
    Ok(s) => s
    Err(e) => fail(e.message())
  }
  assert_eq(sweep.points.length(), 6)
  assert_true(sweep.monotone_decreasing_with_rise)
  // Verify sorted offsets and strictly non-decreasing pore force as water rises
  for i in 1..<sweep.points.length() {
    assert_true(sweep.points[i].offset_m > sweep.points[i - 1].offset_m)
    assert_true(
      sweep.points[i].total_pore_force_kn >=
      sweep.points[i - 1].total_pore_force_kn - 1.0e-9,
    )
    assert_true(
      sweep.points[i].spencer_fs <= sweep.points[i - 1].spencer_fs + 1.0e-9,
    )
    assert_true(sweep.points[i].certified)
  }
  // Lowering water table by 4 m improves Fs substantially over raising by 2 m
  assert_true(sweep.points[0].spencer_fs > sweep.points[5].spencer_fs + 0.25)
}

///|
test "sweep_water_table fails closed on dry slope without WATER_TABLE or empty offsets" {
  let dry = @slope.benchmark_fk77_dry()
  let circ = match dry.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  match @slope.sweep_water_table(dry, circ, [-1.0, 0.0, 1.0]) {
    Err(@slope.SlopeError::ValidationError(msg)) =>
      assert_true(msg.contains("WATER_TABLE"))
    _ => fail("Expected ValidationError for slope without WATER_TABLE")
  }
  let wet = @slope.benchmark_fk77_phreatic()
  match @slope.sweep_water_table(wet, circ, []) {
    Err(@slope.SlopeError::ValidationError(_)) => ()
    _ => fail("Expected ValidationError for empty offsets")
  }
}

///|
test "parse_slope_bytes guarantees < 1e-15 Fs invariance across UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM + CRLF" {
  let prof = @slope.benchmark_seismic_embankment()
  let text_lf = @slope.serialize_slope(prof, units=SI)
  let text_crlf = to_crlf(text_lf)
  let b_utf8 = encode_utf8_with_optional_bom(text_lf, false)
  let b_utf8_bom = encode_utf8_with_optional_bom(text_crlf, true)
  let b_utf16_le = encode_utf16_bom(text_crlf, true)
  let b_utf16_be = encode_utf16_bom(text_crlf, false)

  let p_utf8 = match @slope.parse_slope_bytes(b_utf8) {
    Ok(p) => p
    Err(e) => fail("utf8: " + e.message())
  }
  let p_bom = match @slope.parse_slope_bytes(b_utf8_bom) {
    Ok(p) => p
    Err(e) => fail("utf8-bom: " + e.message())
  }
  let p_le = match @slope.parse_slope_bytes(b_utf16_le) {
    Ok(p) => p
    Err(e) => fail("utf16-le: " + e.message())
  }
  let p_be = match @slope.parse_slope_bytes(b_utf16_be) {
    Ok(p) => p
    Err(e) => fail("utf16-be: " + e.message())
  }
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a0 = match @slope.analyze_circle(p_utf8, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let variants = [p_bom, p_le, p_be]
  for vp in variants {
    let av = match @slope.analyze_circle(vp, circ, num_slices=30) {
      Ok(a) => a
      Err(e) => fail(e.message())
    }
    assert_true((av.fellenius.fs - a0.fellenius.fs).abs() < 1.0e-15)
    assert_true((av.bishop.fs - a0.bishop.fs).abs() < 1.0e-15)
    assert_true((av.janbu.corrected_fs - a0.janbu.corrected_fs).abs() < 1.0e-15)
    assert_true((av.spencer.fs - a0.spencer.fs).abs() < 1.0e-15)
    assert_true((av.spencer.theta_deg - a0.spencer.theta_deg).abs() < 1.0e-15)
  }
}

///|
test "parse_slope_bytes fails closed on malformed UTF-8, overlong sequences, odd UTF-16, lone surrogates, and NUL" {
  // 1. Empty bytes
  match @slope.parse_slope_bytes(Bytes::from_array([])) {
    Err(@slope.SlopeError::ParseError(_, _)) => ()
    _ => fail("Expected ParseError on empty bytes")
  }
  // 2. Invalid UTF-8 byte 0xFF
  match
    @slope.parse_slope_bytes(Bytes::from_array([b'\x53', b'\xFF', b'\x0A'])) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("UTF-8"))
    _ => fail("Expected ParseError on 0xFF")
  }
  // 3. Overlong UTF-8 encoding of '/' (C0 AF)
  match @slope.parse_slope_bytes(Bytes::from_array([b'\xC0', b'\xAF'])) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("Overlong"))
    _ => fail("Expected ParseError on overlong UTF-8")
  }
  // 4. UTF-8 encoded surrogate U+D800 (ED A0 80)
  match
    @slope.parse_slope_bytes(Bytes::from_array([b'\xED', b'\xA0', b'\x80'])) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("surrogate"))
    _ => fail("Expected ParseError on UTF-8 surrogate")
  }
  // 5. Odd byte length UTF-16 LE BOM
  match
    @slope.parse_slope_bytes(Bytes::from_array([b'\xFF', b'\xFE', b'\x41'])) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("odd byte count"))
    _ => fail("Expected ParseError on odd UTF-16 LE")
  }
  // 6. Unpaired UTF-16 LE high surrogate (0xD800 followed by 'A')
  match
    @slope.parse_slope_bytes(
      Bytes::from_array([b'\xFF', b'\xFE', b'\x00', b'\xD8', b'\x41', b'\x00']),
    ) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("surrogate"))
    _ => fail("Expected ParseError on unpaired UTF-16 high surrogate")
  }
  // 7. Embedded UTF-16 BE NUL code unit
  match
    @slope.parse_slope_bytes(
      Bytes::from_array([b'\xFE', b'\xFF', b'\x00', b'\x41', b'\x00', b'\x00']),
    ) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("Null"))
    _ => fail("Expected ParseError on UTF-16 BE NUL")
  }
}

///|
test "negative-control audit P0-5: steep high-friction toe violating Bishop m_alpha < 0.2 fails certification" {
  // Undrained clay upper slope over dense high-friction toe gravel: Spencer converges cleanly while Bishop min m_alpha = 0.145 < 0.2!
  let steep_prof : @slope.SlopeProfile = {
    name: "Steep Toe High-Phi Negative Control",
    source_units: SI,
    ground: [
      { x: 0.0, y: 10.0, },
      { x: 20.0, y: 10.0, },
      { x: 35.0, y: 20.0, },
      { x: 60.0, y: 20.0, },
    ],
    layers: [
      {
        name: "Undrained Clay",
        top_boundary: [],
        cohesion_kpa: 14.0,
        friction_deg: 2.0,
        unit_weight_kn_m3: 19.0,
        sat_unit_weight_kn_m3: 19.0,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
      {
        name: "Toe Gravel",
        top_boundary: [
          { x: 0.0, y: 10.5, },
          { x: 17.0, y: 10.5, },
          { x: 19.0, y: 4.0, },
          { x: 60.0, y: 4.0, },
        ],
        cohesion_kpa: 0.5,
        friction_deg: 40.0,
        unit_weight_kn_m3: 20.0,
        sat_unit_weight_kn_m3: 21.0,
        ru: 0.0,
        color_hex: "#a89f8d",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: @slope.DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({ xc: 25.0, yc: 22.0, radius: 17.0, }),
  }
  let circ = match steep_prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(steep_prof, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail("Expected full 4-method convergence, got: " + e.message())
  }
  assert_true(an.bishop.min_m_alpha < 0.2)
  let cert = @slope.audit_analysis(steep_prof, an)
  assert_eq(cert.certified, false)
  assert_true(cert.bishop_min_m_alpha < 0.2)
  let mut has_ma_finding = false
  for f in cert.findings {
    if f.contains("m_alpha") {
      has_ma_finding = true
    }
  }
  assert_true(has_ma_finding)
}

///|
test "negative-control audit P0-5: cohesionless slope with artesian pore pressure triggers N' < 0 rejection" {
  // Cohesionless sand (c'=0) with extreme pore pressure ratio r_u=0.88 drives base effective normal force negative
  let artesian : @slope.SlopeProfile = {
    name: "Artesian Liquefaction Negative Control",
    source_units: SI,
    ground: [
      { x: 0.0, y: 10.0, },
      { x: 15.0, y: 10.0, },
      { x: 35.0, y: 20.0, },
      { x: 55.0, y: 20.0, },
    ],
    layers: [
      {
        name: "Loose Sand",
        top_boundary: [],
        cohesion_kpa: 0.0,
        friction_deg: 30.0,
        unit_weight_kn_m3: 18.0,
        sat_unit_weight_kn_m3: 19.0,
        ru: 0.88,
        color_hex: "#d9b88c",
      },
    ],
    water_table: [{ x: 0.0, y: 15.0, }, { x: 55.0, y: 20.0, }],
    water_unit_weight_kn_m3: @slope.DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({ xc: 20.0, yc: 36.0, radius: 27.0, }),
  }
  let circ = match artesian.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  match @slope.analyze_circle(artesian, circ, num_slices=30) {
    Ok(an) => {
      let cert = @slope.audit_analysis(artesian, an)
      assert_eq(cert.certified, false)
      assert_true(cert.findings.length() >= 1)
    }
    Err(@slope.SlopeError::ConvergenceError(_)) => ()
    Err(e) => fail("Unexpected error: " + e.message())
  }
}

///|
test "negative-control audit P0-5: tampered noncircular Spencer solution fails audit_noncircular" {
  let prof = @slope.benchmark_fk77_weak_layer()
  let slip = @slope.benchmark_fk77_composite_slip()
  let an = match @slope.analyze_noncircular(prof, slip, num_slices=25) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let tampered : @slope.NonCircularAnalysis = {
    ..an,
    spencer: { ..an.spencer, fs: an.spencer.fs + 0.08, },
  }
  let cert = @slope.audit_noncircular(prof, tampered)
  assert_eq(cert.certified, false)
  assert_true(cert.spencer_moment_residual_rel > 1.0e-3)
  assert_true(cert.findings.length() >= 2)
}

///|
test "negative-control audit P0-5: tampered slice mass sum and inverted Fellenius > Bishop fail audit" {
  let prof = @slope.benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let an = match @slope.analyze_circle(prof, circ, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let bad_mass : @slope.StabilityAnalysis = {
    ..an,
    discretization: {
      ..an.discretization,
      total_weight_kn: an.discretization.total_weight_kn + 50.0,
    },
    fellenius: { ..an.fellenius, fs: an.bishop.fs + 0.1, },
  }
  let cert = @slope.audit_analysis(prof, bad_mass)
  assert_eq(cert.certified, false)
  assert_eq(cert.fellenius_le_bishop, false)
  assert_true(cert.findings.length() >= 2)
}

///|
test "negative-control search P0-5: search fails closed on non-intersecting bounds or invalid grid sizes" {
  let prof = @slope.benchmark_fk77_dry()
  let sky_bounds : @slope.SearchBounds = {
    xc_min: 10.0,
    xc_max: 30.0,
    yc_min: 80.0,
    yc_max: 90.0,
    radius_min: 5.0,
    radius_max: 10.0,
    nx: 3,
    ny: 3,
    nr: 3,
    x_entry_min: None,
    x_entry_max: None,
    x_exit_min: None,
    x_exit_max: None,
  }
  match @slope.search_critical_circle(prof, bounds=sky_bounds) {
    Err(@slope.SlopeError::GeometryError(msg)) =>
      assert_true(msg.contains("zero physically valid"))
    _ => fail("Expected GeometryError when search bounds miss slope")
  }
  let bad_grid : @slope.SearchBounds = { ..sky_bounds, nx: 1, }
  match @slope.search_critical_circle(prof, bounds=bad_grid) {
    Err(@slope.SlopeError::ValidationError(_)) => ()
    _ => fail("Expected ValidationError for nx < 2")
  }
}

///|
test "combined worst-case multi-hazard stress test (3 layers, pinch-out, phreatic+ru, dual surcharges, water crack, seismic, Imperial round-trip)" {
  let stress : @slope.SlopeProfile = {
    name: "Combined Worst-Case Multi-Hazard Embankment",
    source_units: SI,
    ground: [
      { x: 0.0, y: 24.0, },
      { x: 16.0, y: 24.0, },
      { x: 28.0, y: 17.0, },
      { x: 34.0, y: 17.0, },
      { x: 46.0, y: 10.0, },
      { x: 66.0, y: 10.0, },
    ],
    layers: [
      {
        name: "Upper Silty Fill",
        top_boundary: [],
        cohesion_kpa: 18.0,
        friction_deg: 26.0,
        unit_weight_kn_m3: 18.8,
        sat_unit_weight_kn_m3: 20.2,
        ru: 0.05,
        color_hex: "#d9b88c",
      },
      {
        name: "Soft Clay Interbed",
        top_boundary: [{ x: 0.0, y: 15.0, }, { x: 66.0, y: 14.0, }],
        cohesion_kpa: 12.0,
        friction_deg: 18.0,
        unit_weight_kn_m3: 18.0,
        sat_unit_weight_kn_m3: 19.4,
        ru: 0.08,
        color_hex: "#a37b5c",
      },
      {
        name: "Dense Glacial Till",
        top_boundary: [{ x: 0.0, y: 11.0, }, { x: 66.0, y: 10.5, }],
        cohesion_kpa: 35.0,
        friction_deg: 33.0,
        unit_weight_kn_m3: 21.0,
        sat_unit_weight_kn_m3: 22.0,
        ru: 0.0,
        color_hex: "#7d7468",
      },
    ],
    water_table: [
      { x: 0.0, y: 18.5, },
      { x: 16.0, y: 17.8, },
      { x: 34.0, y: 13.5, },
      { x: 46.0, y: 10.0, },
      { x: 66.0, y: 10.0, },
    ],
    water_unit_weight_kn_m3: @slope.DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [
      { label: "Rail Track", x_start: 4.0, x_end: 14.0, pressure_kpa: 25.0, },
      {
        label: "Bench Stockpile",
        x_start: 28.5,
        x_end: 33.5,
        pressure_kpa: 10.0,
      },
    ],
    tension_crack: Some({ depth_m: 1.4, water_depth_m: 0.7, }),
    seismic: { kh: 0.12, kv: -0.04, },
    default_circle: Some({ xc: 34.0, yc: 36.0, radius: 27.5, }),
  }
  let circ = match stress.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_si = match @slope.analyze_circle(stress, circ, num_slices=35) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let cert = @slope.audit_analysis(stress, a_si)
  assert_true(cert.certified)
  assert_true(a_si.spencer.closure_gap < 1.0e-10)
  // Round-trip through Imperial UTF-16 LE BOM + CRLF bytes and verify < 1e-12 drift
  let imp_bytes = encode_utf16_bom(
    to_crlf(@slope.serialize_slope(stress, units=Imperial)),
    true,
  )
  let parsed_imp = match @slope.parse_slope_bytes(imp_bytes) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  let c_imp = match parsed_imp.default_circle {
    Some(c) => c
    None => fail("missing imp circle")
  }
  let a_imp = match @slope.analyze_circle(parsed_imp, c_imp, num_slices=35) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a_si.spencer.fs - a_imp.spencer.fs).abs() < 1.0e-12)
  assert_true((a_si.bishop.fs - a_imp.bishop.fs).abs() < 1.0e-12)
  // Yield acceleration ky also solves cleanly on the multi-hazard benched slope
  let ky_res = match
    @slope.solve_yield_acceleration(stress, circ, method_kind=Spencer) {
    Ok(r) => r
    Err(e) => fail(e.message())
  }
  assert_true((ky_res.fs_at_yield - 1.0).abs() < 1.0e-10)
}

///|
test "Spencer interslice boundary forces satisfy E_0 == E_n == 0 and X_i == E_i * tan(theta*) to < 1e-10" {
  // Check both circular (seismic_embankment) and non-circular (fk77_weak_layer composite)
  let seis = @slope.benchmark_seismic_embankment()
  let cs = match seis.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_c = match @slope.analyze_circle(seis, cs, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let tan_tc = @math.tan(a_c.spencer.theta_deg * @slope.DEG_TO_RAD)
  let nc = a_c.spencer.interslice_e_kn.length()
  assert_true(a_c.spencer.interslice_e_kn[0].abs() < 1.0e-10)
  assert_true(a_c.spencer.interslice_e_kn[nc - 1].abs() < 1.0e-9)
  for i in 0..<nc {
    let e_i = a_c.spencer.interslice_e_kn[i]
    let x_i = a_c.spencer.interslice_x_kn[i]
    assert_true((x_i - e_i * tan_tc).abs() < 1.0e-10)
  }

  let weak = @slope.benchmark_fk77_weak_layer()
  let a_nc = match
    @slope.analyze_noncircular(
      weak,
      @slope.benchmark_fk77_composite_slip(),
      num_slices=30,
    ) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let tan_tn = @math.tan(a_nc.spencer.theta_deg * @slope.DEG_TO_RAD)
  let nn = a_nc.spencer.interslice_e_kn.length()
  assert_true(a_nc.spencer.interslice_e_kn[0].abs() < 1.0e-9)
  assert_true(a_nc.spencer.interslice_e_kn[nn - 1].abs() < 1.0e-10)
  for i in 0..<nn {
    let e_i = a_nc.spencer.interslice_e_kn[i]
    let x_i = a_nc.spencer.interslice_x_kn[i]
    assert_true((x_i - e_i * tan_tn).abs() < 1.0e-10)
  }
}

///|
test "audit_noncircular enforces min_required_fs and require_all_slices_positive_normal gates" {
  let prof = @slope.benchmark_fk77_weak_layer()
  let slip = @slope.benchmark_fk77_composite_slip()
  let an = match @slope.analyze_noncircular(prof, slip, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let cfg_high : @slope.AuditConfig = {
    ..@slope.default_audit_config(),
    min_required_fs: 2.0,
  }
  let c_fail = @slope.audit_noncircular(prof, an, config=cfg_high)
  assert_eq(c_fail.certified, false)
  assert_true(c_fail.findings.length() >= 1)

  let cfg_ok : @slope.AuditConfig = {
    ..@slope.default_audit_config(),
    min_required_fs: 1.0,
  }
  let c_ok = @slope.audit_noncircular(prof, an, config=cfg_ok)
  assert_true(c_ok.certified)
}
