///|
test "wb mathematical identity: Spencer at theta=0 equals Bishop (moment) and Janbu F0 (force) to < 1e-12" {
  let profiles = [
    benchmark_fk77_dry(),
    benchmark_fk77_weak_layer(),
    benchmark_fk77_phreatic(),
    benchmark_high_ru(),
    benchmark_acads_ex1a(),
  ]
  for prof in profiles {
    let circ = match prof.default_circle {
      Some(c) => c
      None => fail("missing circle")
    }
    let disc = match slice_circle(prof, circ, num_slices=30) {
      Ok(d) => d
      Err(e) => fail(e.message())
    }
    let bish = match solve_bishop(disc) {
      Ok(r) => r
      Err(e) => fail(e.message())
    }
    let janbu = match solve_janbu(disc) {
      Ok(r) => r
      Err(e) => fail(e.message())
    }
    let (ff0, fm0) = match spencer_solve_at_theta(disc, 0.0, 1.0e-13, 100) {
      Some(pair) => pair
      None => fail("Spencer theta=0 failed for " + prof.name)
    }
    assert_true((fm0 - bish.fs).abs() < 1.0e-11)
    assert_true((ff0 - janbu.uncorrected_fs).abs() < 1.0e-11)
  }
}

///|
test "wb geometric slice identities hold to machine precision" {
  let prof = benchmark_seismic_embankment()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let disc = match slice_circle(prof, circ, num_slices=30) {
    Ok(d) => d
    Err(e) => fail(e.message())
  }
  let sgn = disc.direction.angle_sign()
  for sl in disc.slices {
    let sin_a = @math.sin(sl.alpha_rad)
    let cos_a = @math.cos(sl.alpha_rad)
    assert_true((sin_a * sin_a + cos_a * cos_a - 1.0).abs() < 1.0e-14)
    assert_true((sl.base_length * cos_a - sl.width).abs() < 1.0e-13)
    let expected_sin = sgn * (sl.x_mid - circ.xc) / circ.radius
    assert_true((sin_a - expected_sin).abs() < 1.0e-13)
    let expected_cos = (circ.yc - sl.y_base) / circ.radius
    assert_true((cos_a - expected_cos).abs() < 1.0e-13)
  }
}

///|
test "wb stratigraphic layer pinch-out yields exact vertical column weight integration" {
  let prof : SlopeProfile = {
    name: "Pinch-Out Check",
    source_units: SI,
    ground: [{ x: 0.0, y: 10.0, }, { x: 10.0, y: 20.0, }],
    layers: [
      {
        name: "Upper",
        top_boundary: [],
        cohesion_kpa: 10.0,
        friction_deg: 20.0,
        unit_weight_kn_m3: 18.0,
        sat_unit_weight_kn_m3: 20.0,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
      {
        name: "Lower",
        top_boundary: [{ x: 0.0, y: 15.0, }, { x: 10.0, y: 15.0, }],
        cohesion_kpa: 30.0,
        friction_deg: 30.0,
        unit_weight_kn_m3: 22.0,
        sat_unit_weight_kn_m3: 22.0,
        ru: 0.0,
        color_hex: "#7d7468",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: None,
  }
  // At x=2, ground=12 < top_boundary_1=15 -> Upper layer pinched out, only Lower from y_base=8 to y=12 (h=4, gamma=22)
  let (w_toe, my_toe) = column_weight_and_moment(prof, 2.0, 8.0)
  assert_true((w_toe - 88.0).abs() < 1.0e-12)
  assert_true((my_toe / w_toe - 10.0).abs() < 1.0e-12)
  // At x=8, ground=18 > 15 -> Upper [15,18] (h=3, gam=18 => 54) + Lower [8,15] (h=7, gam=22 => 154) = 208
  let (w_crest, _) = column_weight_and_moment(prof, 8.0, 8.0)
  assert_true((w_crest - 208.0).abs() < 1.0e-12)
}

///|
test "wb brent_root converges accurately and rejects same-sign brackets" {
  let cubic = fn(x : Double) -> Double { x * x * x - 2.0 }
  let (root, iters) = match brent_root(cubic, 1.0, 2.0, 1.0e-14, 100) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  assert_true((root * root * root - 2.0).abs() < 1.0e-12)
  assert_true(iters <= 15)
  match brent_root(cubic, 2.0, 3.0, 1.0e-12, 50) {
    Err(ConvergenceError(_)) => ()
    _ => fail("Expected ConvergenceError for same-sign bracket")
  }
}

///|
test "wb janbu_correction_f0 formula matches Abramson/Janbu (1956) curve" {
  let prof = benchmark_fk77_dry()
  let circ = match prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let disc = match slice_circle(prof, circ, num_slices=30) {
    Ok(d) => d
    Err(e) => fail(e.message())
  }
  let (f0, b1) = janbu_correction_f0(disc)
  assert_true((b1 - 0.5).abs() < 1.0e-12)
  let dl = disc.d_over_l
  let expected = 1.0 + 0.5 * (dl - 1.4 * dl * dl)
  assert_true((f0 - expected).abs() < 1.0e-14)
}
