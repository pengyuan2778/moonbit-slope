///|
test "parse_slope and serialize_slope SI round-trip preserves exact parameters" {
  let orig = @slope.benchmark_seismic_embankment()
  let text = @slope.serialize_slope(orig, units=SI)
  let parsed = match @slope.parse_slope(text) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  assert_eq(parsed.name, orig.name)
  assert_eq(parsed.ground.length(), orig.ground.length())
  assert_eq(parsed.layers.length(), orig.layers.length())
  assert_eq(parsed.water_table.length(), orig.water_table.length())
  assert_eq(parsed.surcharges.length(), orig.surcharges.length())
  assert_true((parsed.seismic.kh - orig.seismic.kh).abs() < 1.0e-12)
  assert_true((parsed.seismic.kv - orig.seismic.kv).abs() < 1.0e-12)
  assert_eq(
    @slope.sha256_string_hex(@slope.serialize_slope(parsed, units=SI)),
    @slope.sha256_string_hex(text),
  )
}

///|
test "SI vs Imperial unit invariance yields < 1e-12 Fs drift across all 4 LEM methods" {
  let si_prof = @slope.benchmark_fk77_dry()
  let imp_text = @slope.benchmark_fk77_dry_imperial_text()
  assert_true(imp_text.contains("UNITS IMPERIAL"))
  let imp_prof = match @slope.parse_slope(imp_text) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  assert_eq(imp_prof.source_units, @slope.UnitSystem::Imperial)
  let c_si = match si_prof.default_circle {
    Some(c) => c
    None => fail("missing default circle")
  }
  let c_imp = match imp_prof.default_circle {
    Some(c) => c
    None => fail("missing imperial default circle")
  }
  let a_si = match @slope.analyze_circle(si_prof, c_si, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_imp = match @slope.analyze_circle(imp_prof, c_imp, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a_si.fellenius.fs - a_imp.fellenius.fs).abs() < 1.0e-12)
  assert_true((a_si.bishop.fs - a_imp.bishop.fs).abs() < 1.0e-12)
  assert_true(
    (a_si.janbu.uncorrected_fs - a_imp.janbu.uncorrected_fs).abs() < 1.0e-12,
  )
  assert_true(
    (a_si.janbu.corrected_fs - a_imp.janbu.corrected_fs).abs() < 1.0e-12,
  )
  assert_true((a_si.spencer.fs - a_imp.spencer.fs).abs() < 1.0e-12)
  assert_true(
    (a_si.spencer.theta_deg - a_imp.spencer.theta_deg).abs() < 1.0e-11,
  )
}

///|
test "SI vs Imperial unit invariance holds on multi-hazard seismic + phreatic + surcharge + crack model" {
  let si_prof = @slope.benchmark_seismic_embankment()
  let imp_text = @slope.serialize_slope(si_prof, units=Imperial)
  let imp_prof = match @slope.parse_slope(imp_text) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  let c_si = match si_prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let c_imp = match imp_prof.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let a_si = match @slope.analyze_circle(si_prof, c_si, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a_imp = match @slope.analyze_circle(imp_prof, c_imp, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a_si.fellenius.fs - a_imp.fellenius.fs).abs() < 1.0e-12)
  assert_true((a_si.bishop.fs - a_imp.bishop.fs).abs() < 1.0e-12)
  assert_true(
    (a_si.janbu.corrected_fs - a_imp.janbu.corrected_fs).abs() < 1.0e-12,
  )
  assert_true((a_si.spencer.fs - a_imp.spencer.fs).abs() < 1.0e-12)
}

///|
test "strict JSON slope parser handles SI and Imperial models with exact parity" {
  let json_imp =
    #|{
    #|  "name": "FK77 Dry JSON Imperial",
    #|  "units": "IMPERIAL",
    #|  "ground": [[0, 20], [30, 20], [110, 60], [180, 60]],
    #|  "layers": [
    #|    {
    #|      "name": "Homogeneous Soil",
    #|      "cohesion": 600.0,
    #|      "friction_deg": 20.0,
    #|      "unit_weight": 120.0
    #|    }
    #|  ],
    #|  "default_circle": {"xc": 60.0, "yc": 90.0, "radius": 80.0}
    #|}
  let parsed = match @slope.parse_slope(json_imp) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  let ref_prof = @slope.benchmark_fk77_dry()
  let c1 = match parsed.default_circle {
    Some(c) => c
    None => fail("missing circle")
  }
  let c2 = match ref_prof.default_circle {
    Some(c) => c
    None => fail("missing ref circle")
  }
  let a1 = match @slope.analyze_circle(parsed, c1, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let a2 = match @slope.analyze_circle(ref_prof, c2, num_slices=30) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  assert_true((a1.spencer.fs - a2.spencer.fs).abs() < 1.0e-12)
  assert_true((a1.bishop.fs - a2.bishop.fs).abs() < 1.0e-12)
}

///|
test "parser handles UTF-8 BOM and CRLF line endings cleanly" {
  let base = @slope.serialize_slope(@slope.benchmark_acads_ex1a(), units=SI)
  let sb = StringBuilder()
  sb.write_char('\uFEFF')
  for i in 0..<base.length() {
    let c = base[i].to_int()
    if c == 10 {
      sb.write_char('\r')
      sb.write_char('\n')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  let parsed = match @slope.parse_slope(sb.to_string()) {
    Ok(p) => p
    Err(e) => fail(e.message())
  }
  assert_eq(parsed.name, "ACADS Benchmark EX1(a) (Donald & Giam 1989)")
  assert_eq(parsed.ground.length(), 4)
}

///|
test "parser fails closed with 1-based line diagnostics on missing or unknown UNITS" {
  let bad_units =
    #|SLOPE_V1
    #|NAME Bad Units Slope
    #|UNITS METRIC_KGF
    #|GROUND
    #|  0 0
    #|  10 5
    #|END
  match @slope.parse_slope(bad_units) {
    Err(@slope.SlopeError::ParseError(line, msg)) => {
      assert_eq(line, 3)
      assert_true(msg.contains("Unsupported UNITS"))
    }
    _ => fail("Expected ParseError at line 3 for unsupported UNITS")
  }
  let no_units =
    #|SLOPE_V1
    #|NAME Missing Units
    #|GROUND
    #|  0 0
    #|  10 5
    #|END
  match @slope.parse_slope(no_units) {
    Err(@slope.SlopeError::ParseError(line, _)) => assert_eq(line, 3)
    _ => fail("Expected ParseError when GROUND precedes UNITS")
  }
}

///|
test "parser fails closed on unknown directives and unknown LAYER parameters" {
  let bad_dir =
    #|SLOPE_V1
    #|NAME Unknown Directive Test
    #|UNITS SI
    #|DATUM WGS84
    #|GROUND
    #|  0 0
    #|  10 5
    #|END
  match @slope.parse_slope(bad_dir) {
    Err(@slope.SlopeError::ParseError(line, msg)) => {
      assert_eq(line, 4)
      assert_true(msg.contains("DATUM"))
    }
    _ => fail("Expected ParseError at line 4 for unknown directive DATUM")
  }
  let bad_kv =
    #|SLOPE_V1
    #|NAME Unknown Layer Param
    #|UNITS SI
    #|GROUND
    #|  0 0
    #|  10 5
    #|END
    #|LAYER Clay | c=10 phi=20 gamma=19 viscosity=5
    #|END
  match @slope.parse_slope(bad_kv) {
    Err(@slope.SlopeError::ParseError(line, msg)) => {
      assert_eq(line, 8)
      assert_true(msg.contains("VISCOSITY"))
    }
    _ => fail("Expected ParseError at line 8 for unknown LAYER parameter")
  }
}

///|
test "JSON parser fails closed on unknown keys and missing units" {
  let bad_json =
    #|{
    #|  "name": "Bad JSON",
    #|  "units": "SI",
    #|  "coordinate_mode": "3D",
    #|  "ground": [[0, 0], [10, 5]],
    #|  "layers": [{"name": "A", "cohesion": 5, "friction_deg": 20, "unit_weight": 19}]
    #|}
  match @slope.parse_slope(bad_json) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("coordinate_mode"))
    _ => fail("Expected ParseError for unknown JSON key")
  }
}

///|
test "validation rejects non-monotonic ground x, invalid r_u, and tension crack water > depth" {
  let bad_x =
    #|SLOPE_V1
    #|NAME Bad X
    #|UNITS SI
    #|GROUND
    #|  0 10
    #|  15 10
    #|  12 20
    #|END
    #|LAYER Soil | c=5 phi=20 gamma=19
    #|END
  match @slope.parse_slope(bad_x) {
    Err(@slope.SlopeError::ValidationError(msg)) =>
      assert_true(msg.contains("strictly increasing"))
    _ => fail("Expected ValidationError for non-increasing ground x")
  }
  let bad_ru =
    #|SLOPE_V1
    #|NAME Bad Ru
    #|UNITS SI
    #|GROUND
    #|  0 10
    #|  20 20
    #|END
    #|LAYER Soil | c=5 phi=20 gamma=19 ru=1.05
    #|END
  match @slope.parse_slope(bad_ru) {
    Err(@slope.SlopeError::ValidationError(msg)) =>
      assert_true(msg.contains("r_u"))
    _ => fail("Expected ValidationError for r_u >= 0.99")
  }
  let bad_crack =
    #|SLOPE_V1
    #|NAME Bad Crack
    #|UNITS SI
    #|TENSION_CRACK 1.0 1.5
    #|GROUND
    #|  0 10
    #|  20 20
    #|END
    #|LAYER Soil | c=5 phi=20 gamma=19
    #|END
  match @slope.parse_slope(bad_crack) {
    Err(@slope.SlopeError::ValidationError(msg)) =>
      assert_true(msg.contains("water_depth"))
    _ => fail("Expected ValidationError for water_depth > depth")
  }
}

///|
test "parser rejects NUL bytes and non-numeric tokens fail-closed" {
  let with_nul = "SLOPE_V1\nNAME Nul\u{0000}Test\nUNITS SI\n"
  match @slope.parse_slope(with_nul) {
    Err(@slope.SlopeError::ParseError(_, msg)) =>
      assert_true(msg.contains("Null byte"))
    _ => fail("Expected ParseError on NUL byte")
  }
  let bad_num =
    #|SLOPE_V1
    #|NAME Bad Num
    #|UNITS SI
    #|GROUND
    #|  0 NaN
    #|  10 5
    #|END
    #|LAYER Soil | c=5 phi=20 gamma=19
    #|END
  match @slope.parse_slope(bad_num) {
    Err(@slope.SlopeError::ParseError(line, _)) => assert_eq(line, 5)
    _ => fail("Expected ParseError at line 5 for NaN")
  }
}
