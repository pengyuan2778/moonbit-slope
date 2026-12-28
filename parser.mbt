///|
fn is_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
fn strip_bom(input : String) -> String {
  if input.length() > 0 && input[0].to_int() == 0xFEFF {
    slice_str(input, 1, input.length())
  } else {
    input
  }
}

///|
fn slice_str(s : String, start : Int32, end : Int32) -> String {
  let sb = StringBuilder(capacity=if end > start { end - start } else { 0 })
  for i in start..<end {
    sb.write_char(s[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn is_space_code(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 11 || c == 12
}

///|
fn trim_ascii(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n &&
        (is_space_code(s[start].to_int()) || s[start].to_int() == 13) {
    start = start + 1
  }
  let mut end = n
  while end > start &&
        (is_space_code(s[end - 1].to_int()) || s[end - 1].to_int() == 13) {
    end = end - 1
  }
  slice_str(s, start, end)
}

///|
fn to_ascii_upper(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c >= 97 && c <= 122 {
      sb.write_char((c - 32).unsafe_to_char())
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn split_ws(s : String) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    while i < n && is_space_code(s[i].to_int()) {
      i = i + 1
    }
    let start = i
    while i < n && !is_space_code(s[i].to_int()) {
      i = i + 1
    }
    if i > start {
      out.push(slice_str(s, start, i))
    }
  }
  out
}

///|
fn find_char(s : String, target : Int32) -> Int32 {
  for i in 0..<s.length() {
    if s[i].to_int() == target {
      return i
    }
  }
  -1
}

///|
fn split_lines_1based(
  raw : String,
) -> Result[Array[(Int32, String)], SlopeError] {
  let text = strip_bom(raw)
  let n = text.length()
  for i in 0..<n {
    if text[i].to_int() == 0 {
      return Err(
        ParseError(1, "Null byte (U+0000) is not permitted in slope input"),
      )
    }
  }
  let lines : Array[(Int32, String)] = []
  let mut line_start = 0
  let mut line_no = 1
  let mut i = 0
  while i < n {
    let c = text[i].to_int()
    if c == 13 {
      lines.push((line_no, slice_str(text, line_start, i)))
      if i + 1 < n && text[i + 1].to_int() == 10 {
        i = i + 2
      } else {
        i = i + 1
      }
      line_start = i
      line_no = line_no + 1
    } else if c == 10 {
      lines.push((line_no, slice_str(text, line_start, i)))
      i = i + 1
      line_start = i
      line_no = line_no + 1
    } else {
      i = i + 1
    }
  }
  if line_start < n || lines.length() == 0 {
    lines.push((line_no, slice_str(text, line_start, n)))
  }
  Ok(lines)
}

///|
fn parse_finite_double(
  token : String,
  line : Int32,
  field : String,
) -> Result[Double, SlopeError] {
  let t = trim_ascii(token)
  let n = t.length()
  if n == 0 {
    return Err(ParseError(line, "Empty numeric value for " + field))
  }
  let mut i = 0
  if t[i].to_int() == 43 || t[i].to_int() == 45 {
    i = 1
  }
  let mut has_digits = false
  while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
    has_digits = true
    i = i + 1
  }
  if i < n && t[i].to_int() == 46 {
    i = i + 1
    while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
      has_digits = true
      i = i + 1
    }
  }
  if !has_digits {
    return Err(
      ParseError(line, "Invalid number for " + field + ": '" + token + "'"),
    )
  }
  if i < n && (t[i].to_int() == 101 || t[i].to_int() == 69) {
    i = i + 1
    if i < n && (t[i].to_int() == 43 || t[i].to_int() == 45) {
      i = i + 1
    }
    let mut has_exp_digits = false
    while i < n && t[i].to_int() >= 48 && t[i].to_int() <= 57 {
      has_exp_digits = true
      i = i + 1
    }
    if !has_exp_digits {
      return Err(
        ParseError(line, "Invalid exponent for " + field + ": '" + token + "'"),
      )
    }
  }
  if i != n {
    return Err(
      ParseError(line, "Trailing characters in " + field + ": '" + token + "'"),
    )
  }
  try @string.parse_double(t[:]) catch {
    _ =>
      Err(
        ParseError(
          line,
          "Failed to parse number for " + field + ": '" + token + "'",
        ),
      )
  } noraise {
    v =>
      if is_finite(v) {
        Ok(v)
      } else {
        Err(
          ParseError(
            line,
            "Non-finite number for " + field + ": '" + token + "'",
          ),
        )
      }
  }
}

///|
fn default_layer_color(index : Int32) -> String {
  let palette : FixedArray[String] = [
    "#d9b88c", "#b8956a", "#9c8064", "#7d7468", "#a89f8d", "#c7a278",
  ]
  palette[index % palette.length()]
}

///|
fn is_valid_hex_color(s : String) -> Bool {
  if s.length() != 7 || s[0].to_int() != 35 {
    return false
  }
  for i in 1..<7 {
    let c = s[i].to_int()
    let ok = (c >= 48 && c <= 57) ||
      (c >= 65 && c <= 70) ||
      (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
fn validate_polyline(
  pts : Array[Point2D],
  label : String,
) -> Result[Unit, SlopeError] {
  if pts.length() < 2 {
    return Err(
      ValidationError(label + " polyline must contain at least 2 points"),
    )
  }
  for i in 0..<pts.length() {
    let p = pts[i]
    if !is_finite(p.x) || !is_finite(p.y) {
      return Err(ValidationError(label + " contains non-finite coordinates"))
    }
    if i > 0 && p.x <= pts[i - 1].x {
      return Err(
        ValidationError(
          label +
          " x-coordinates must be strictly increasing (at index " +
          i.to_string() +
          ")",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Validate all physical, geometric, and geotechnical bounds of a normalized SI `SlopeProfile`.
pub fn validate_profile(profile : SlopeProfile) -> Result[Unit, SlopeError] {
  if trim_ascii(profile.name).length() == 0 {
    return Err(ValidationError("Profile name must be non-empty"))
  }
  match validate_polyline(profile.ground, "ground") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if profile.layers.length() == 0 {
    return Err(ValidationError("Profile must define at least one soil layer"))
  }
  for idx in 0..<profile.layers.length() {
    let layer = profile.layers[idx]
    let tag = "layer[" + idx.to_string() + "] '" + layer.name + "'"
    if trim_ascii(layer.name).length() == 0 {
      return Err(ValidationError(tag + " must have a non-empty name"))
    }
    if !is_finite(layer.cohesion_kpa) || layer.cohesion_kpa < 0.0 {
      return Err(ValidationError(tag + " cohesion c' must be finite and >= 0"))
    }
    if !is_finite(layer.friction_deg) ||
      layer.friction_deg < 0.0 ||
      layer.friction_deg >= 85.0 {
      return Err(
        ValidationError(tag + " friction angle phi' must be in [0, 85) deg"),
      )
    }
    if !is_finite(layer.unit_weight_kn_m3) || layer.unit_weight_kn_m3 <= 0.0 {
      return Err(ValidationError(tag + " unit weight gamma must be > 0"))
    }
    if !is_finite(layer.sat_unit_weight_kn_m3) ||
      layer.sat_unit_weight_kn_m3 <= 0.0 {
      return Err(
        ValidationError(tag + " saturated unit weight gamma_sat must be > 0"),
      )
    }
    if !is_finite(layer.ru) || layer.ru < 0.0 || layer.ru >= 0.99 {
      return Err(
        ValidationError(tag + " pore-pressure ratio r_u must be in [0, 0.99)"),
      )
    }
    if idx >= 1 {
      match validate_polyline(layer.top_boundary, tag + " top_boundary") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    } else if layer.top_boundary.length() > 0 {
      match validate_polyline(layer.top_boundary, tag + " top_boundary") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  if profile.water_table.length() > 0 {
    match validate_polyline(profile.water_table, "water_table") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if !is_finite(profile.water_unit_weight_kn_m3) ||
    profile.water_unit_weight_kn_m3 <= 0.0 {
    return Err(
      ValidationError("water_unit_weight_kn_m3 must be finite and > 0"),
    )
  }
  for idx in 0..<profile.surcharges.length() {
    let s = profile.surcharges[idx]
    if !is_finite(s.x_start) ||
      !is_finite(s.x_end) ||
      !is_finite(s.pressure_kpa) {
      return Err(ValidationError("Surcharge contains non-finite values"))
    }
    if s.x_end <= s.x_start {
      return Err(
        ValidationError("Surcharge '" + s.label + "' requires x_end > x_start"),
      )
    }
    if s.pressure_kpa < 0.0 {
      return Err(
        ValidationError("Surcharge '" + s.label + "' pressure must be >= 0"),
      )
    }
  }
  match profile.tension_crack {
    None => ()
    Some(tc) => {
      if !is_finite(tc.depth_m) || !is_finite(tc.water_depth_m) {
        return Err(ValidationError("Tension crack contains non-finite values"))
      }
      if tc.depth_m <= 0.0 {
        return Err(ValidationError("Tension crack depth must be > 0"))
      }
      if tc.water_depth_m < 0.0 || tc.water_depth_m > tc.depth_m + 1.0e-12 {
        return Err(
          ValidationError("Tension crack water_depth must be in [0, depth]"),
        )
      }
    }
  }
  if !is_finite(profile.seismic.kh) ||
    !is_finite(profile.seismic.kv) ||
    profile.seismic.kh < 0.0 ||
    profile.seismic.kh >= 1.0 ||
    profile.seismic.kv <= -0.5 ||
    profile.seismic.kv >= 0.5 {
    return Err(
      ValidationError(
        "Seismic coefficients must satisfy 0 <= kh < 1.0 and -0.5 < kv < 0.5",
      ),
    )
  }
  match profile.default_circle {
    None => ()
    Some(c) =>
      if !is_finite(c.xc) ||
        !is_finite(c.yc) ||
        !is_finite(c.radius) ||
        c.radius <= 0.0 {
        return Err(
          ValidationError(
            "Default slip circle must have finite xc, yc and radius > 0",
          ),
        )
      }
  }
  if profile.default_slip_surface.length() > 0 {
    match validate_polyline(profile.default_slip_surface, "slip_surface") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let g_xmin = profile.ground[0].x
    let g_xmax = profile.ground[profile.ground.length() - 1].x
    let s_xmin = profile.default_slip_surface[0].x
    let s_xmax = profile.default_slip_surface[profile.default_slip_surface.length() -
      1].x
    if s_xmin < g_xmin - 1.0e-6 || s_xmax > g_xmax + 1.0e-6 {
      return Err(
        ValidationError(
          "Default slip_surface x-range must lie within ground profile domain",
        ),
      )
    }
  }
  Ok(())
}

///|
fn parse_unit_keyword(
  raw : String,
  line : Int32,
) -> Result[UnitSystem, SlopeError] {
  match to_ascii_upper(trim_ascii(raw)) {
    "SI" => Ok(SI)
    "IMPERIAL" => Ok(Imperial)
    other =>
      Err(
        ParseError(
          line,
          "Unsupported UNITS '" + other + "' (expected SI or IMPERIAL)",
        ),
      )
  }
}

///|
fn unit_scales(u : UnitSystem) -> (Double, Double, Double) {
  match u {
    SI => (1.0, 1.0, 1.0)
    Imperial => (FT_TO_METERS, PSF_TO_KPA, PCF_TO_KN_M3)
  }
}

///|
fn parse_polyline_block(
  lines : Array[(Int32, String)],
  start_idx : Int32,
  len_scale : Double,
  block_name : String,
  allow_empty : Bool,
) -> Result[(Array[Point2D], Int32), SlopeError] {
  let pts : Array[Point2D] = []
  let mut idx = start_idx
  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = trim_ascii(raw_line)
    if trimmed.length() == 0 || trimmed[0].to_int() == 35 {
      idx = idx + 1
      continue
    }
    if to_ascii_upper(trimmed) == "END" {
      if !allow_empty && pts.length() < 2 {
        return Err(
          ParseError(
            line_no,
            block_name + " block must contain at least 2 points before END",
          ),
        )
      }
      return Ok((pts, idx + 1))
    }
    let toks = split_ws(trimmed)
    if toks.length() != 2 {
      return Err(
        ParseError(
          line_no,
          block_name + " vertex line must have exactly 2 numbers: <x> <y>",
        ),
      )
    }
    let x = match parse_finite_double(toks[0], line_no, block_name + ".x") {
      Ok(v) => v * len_scale
      Err(e) => return Err(e)
    }
    let y = match parse_finite_double(toks[1], line_no, block_name + ".y") {
      Ok(v) => v * len_scale
      Err(e) => return Err(e)
    }
    pts.push({ x, y, })
    idx = idx + 1
  }
  let end_line = if lines.length() > 0 {
    lines[lines.length() - 1].0
  } else {
    1
  }
  Err(
    ParseError(end_line, "Unterminated " + block_name + " block (missing END)"),
  )
}

///|
fn parse_layer_header(
  rest : String,
  line_no : Int32,
  layer_idx : Int32,
  stress_scale : Double,
  gamma_scale : Double,
) -> Result[
  (String, Double, Double, Double, Double, Double, String),
  SlopeError,
] {
  let pipe_idx = find_char(rest, 124)
  if pipe_idx < 0 {
    return Err(
      ParseError(
        line_no, "LAYER header must use format: LAYER <name> | c=<val> phi=<deg> gamma=<val> [gamma_sat=<val>] [ru=<val>] [color=#RRGGBB]",
      ),
    )
  }
  let name = trim_ascii(slice_str(rest, 0, pipe_idx))
  if name.length() == 0 {
    return Err(ParseError(line_no, "LAYER name must be non-empty"))
  }
  let kv_str = trim_ascii(slice_str(rest, pipe_idx + 1, rest.length()))
  let toks = split_ws(kv_str)
  if toks.length() == 0 {
    return Err(
      ParseError(line_no, "LAYER header missing soil parameters after '|'"),
    )
  }
  let mut c_opt : Double? = None
  let mut phi_opt : Double? = None
  let mut gam_opt : Double? = None
  let mut gamsat_opt : Double? = None
  let mut ru_val = 0.0
  let mut has_ru = false
  let mut color_val = default_layer_color(layer_idx)
  for tok in toks {
    let eq_idx = find_char(tok, 61)
    if eq_idx <= 0 || eq_idx + 1 >= tok.length() {
      return Err(
        ParseError(
          line_no,
          "Invalid LAYER parameter token '" + tok + "' (expected key=value)",
        ),
      )
    }
    let key = to_ascii_upper(slice_str(tok, 0, eq_idx))
    let val_str = slice_str(tok, eq_idx + 1, tok.length())
    match key {
      "C" => {
        if c_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate LAYER parameter 'c'"))
        }
        match parse_finite_double(val_str, line_no, "layer.c") {
          Ok(v) => c_opt = Some(v * stress_scale)
          Err(e) => return Err(e)
        }
      }
      "PHI" => {
        if phi_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate LAYER parameter 'phi'"))
        }
        match parse_finite_double(val_str, line_no, "layer.phi") {
          Ok(v) => phi_opt = Some(v)
          Err(e) => return Err(e)
        }
      }
      "GAMMA" => {
        if gam_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate LAYER parameter 'gamma'"))
        }
        match parse_finite_double(val_str, line_no, "layer.gamma") {
          Ok(v) => gam_opt = Some(v * gamma_scale)
          Err(e) => return Err(e)
        }
      }
      "GAMMA_SAT" => {
        if gamsat_opt is Some(_) {
          return Err(
            ParseError(line_no, "Duplicate LAYER parameter 'gamma_sat'"),
          )
        }
        match parse_finite_double(val_str, line_no, "layer.gamma_sat") {
          Ok(v) => gamsat_opt = Some(v * gamma_scale)
          Err(e) => return Err(e)
        }
      }
      "RU" => {
        if has_ru {
          return Err(ParseError(line_no, "Duplicate LAYER parameter 'ru'"))
        }
        match parse_finite_double(val_str, line_no, "layer.ru") {
          Ok(v) => {
            ru_val = v
            has_ru = true
          }
          Err(e) => return Err(e)
        }
      }
      "COLOR" =>
        if is_valid_hex_color(val_str) {
          color_val = val_str
        } else {
          return Err(
            ParseError(
              line_no,
              "Invalid hex color '" + val_str + "' (expected #RRGGBB)",
            ),
          )
        }
      other =>
        return Err(
          ParseError(line_no, "Unknown LAYER parameter '" + other + "'"),
        )
    }
  }
  let c = match c_opt {
    Some(v) => v
    None => return Err(ParseError(line_no, "LAYER missing required 'c='"))
  }
  let phi = match phi_opt {
    Some(v) => v
    None => return Err(ParseError(line_no, "LAYER missing required 'phi='"))
  }
  let gam = match gam_opt {
    Some(v) => v
    None => return Err(ParseError(line_no, "LAYER missing required 'gamma='"))
  }
  let gamsat = match gamsat_opt {
    Some(v) => v
    None => gam
  }
  Ok((name, c, phi, gam, gamsat, ru_val, color_val))
}

///|
fn parse_slope_text(raw : String) -> Result[SlopeProfile, SlopeError] {
  let lines = match split_lines_1based(raw) {
    Ok(ls) => ls
    Err(e) => return Err(e)
  }
  let mut idx = 0
  // Locate mandatory version header `SLOPE_V1`
  let mut found_header = false
  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = trim_ascii(raw_line)
    if trimmed.length() == 0 || trimmed[0].to_int() == 35 {
      idx = idx + 1
      continue
    }
    if to_ascii_upper(trimmed) != "SLOPE_V1" {
      return Err(
        ParseError(
          line_no,
          "Expected 'SLOPE_V1' header on first non-empty line, got '" +
          trimmed +
          "'",
        ),
      )
    }
    found_header = true
    idx = idx + 1
    break
  }
  if !found_header {
    return Err(ParseError(1, "Empty slope input (missing SLOPE_V1 header)"))
  }

  let mut name_opt : String? = None
  let mut units_opt : UnitSystem? = None
  let mut water_gamma_opt : Double? = None
  let mut seismic_opt : SeismicLoad? = None
  let mut crack_opt : TensionCrack? = None
  let mut circle_opt : SlipCircle? = None
  let mut ground_opt : Array[Point2D]? = None
  let mut water_table_opt : Array[Point2D]? = None
  let mut slip_surface_opt : Array[Point2D]? = None
  let layers : Array[SoilLayer] = []
  let surcharges : Array[SurchargeLoad] = []

  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = trim_ascii(raw_line)
    if trimmed.length() == 0 || trimmed[0].to_int() == 35 {
      idx = idx + 1
      continue
    }
    // Extract directive keyword (first whitespace-delimited token)
    let mut sp = 0
    while sp < trimmed.length() && !is_space_code(trimmed[sp].to_int()) {
      sp = sp + 1
    }
    let kw = to_ascii_upper(slice_str(trimmed, 0, sp))
    let rest = trim_ascii(slice_str(trimmed, sp, trimmed.length()))

    match kw {
      "NAME" => {
        if name_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate NAME directive"))
        }
        if rest.length() == 0 {
          return Err(
            ParseError(line_no, "NAME directive requires a non-empty value"),
          )
        }
        name_opt = Some(rest)
        idx = idx + 1
      }
      "UNITS" => {
        if units_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate UNITS directive"))
        }
        if ground_opt is Some(_) ||
          layers.length() > 0 ||
          water_table_opt is Some(_) ||
          slip_surface_opt is Some(_) ||
          surcharges.length() > 0 ||
          circle_opt is Some(_) ||
          crack_opt is Some(_) ||
          water_gamma_opt is Some(_) {
          return Err(
            ParseError(
              line_no, "UNITS directive must appear before geometric or soil sections",
            ),
          )
        }
        match parse_unit_keyword(rest, line_no) {
          Ok(u) => units_opt = Some(u)
          Err(e) => return Err(e)
        }
        idx = idx + 1
      }
      "WATER_GAMMA" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before WATER_GAMMA"),
            )
        }
        if water_gamma_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate WATER_GAMMA directive"))
        }
        let (_, _, gam_s) = unit_scales(u)
        match parse_finite_double(rest, line_no, "WATER_GAMMA") {
          Ok(v) => water_gamma_opt = Some(v * gam_s)
          Err(e) => return Err(e)
        }
        idx = idx + 1
      }
      "SEISMIC" => {
        if seismic_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate SEISMIC directive"))
        }
        let toks = split_ws(rest)
        if toks.length() != 2 {
          return Err(
            ParseError(line_no, "SEISMIC requires exactly 2 values: <kh> <kv>"),
          )
        }
        let kh = match parse_finite_double(toks[0], line_no, "SEISMIC.kh") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let kv = match parse_finite_double(toks[1], line_no, "SEISMIC.kv") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        seismic_opt = Some({ kh, kv, })
        idx = idx + 1
      }
      "TENSION_CRACK" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before TENSION_CRACK"),
            )
        }
        if crack_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate TENSION_CRACK directive"))
        }
        let toks = split_ws(rest)
        if toks.length() != 2 {
          return Err(
            ParseError(
              line_no, "TENSION_CRACK requires 2 values: <depth> <water_depth>",
            ),
          )
        }
        let (len_s, _, _) = unit_scales(u)
        let depth = match
          parse_finite_double(toks[0], line_no, "TENSION_CRACK.depth") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        let wdepth = match
          parse_finite_double(toks[1], line_no, "TENSION_CRACK.water_depth") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        crack_opt = Some({ depth_m: depth, water_depth_m: wdepth, })
        idx = idx + 1
      }
      "CIRCLE" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before CIRCLE"),
            )
        }
        if circle_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate CIRCLE directive"))
        }
        let toks = split_ws(rest)
        if toks.length() != 3 {
          return Err(
            ParseError(line_no, "CIRCLE requires 3 values: <xc> <yc> <radius>"),
          )
        }
        let (len_s, _, _) = unit_scales(u)
        let xc = match parse_finite_double(toks[0], line_no, "CIRCLE.xc") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        let yc = match parse_finite_double(toks[1], line_no, "CIRCLE.yc") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        let r = match parse_finite_double(toks[2], line_no, "CIRCLE.radius") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        circle_opt = Some({ xc, yc, radius: r, })
        idx = idx + 1
      }
      "SURCHARGE" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before SURCHARGE"),
            )
        }
        let pipe_idx = find_char(rest, 124)
        if pipe_idx < 0 {
          return Err(
            ParseError(
              line_no, "SURCHARGE must use format: SURCHARGE <label> | <x_start> <x_end> <pressure>",
            ),
          )
        }
        let label = trim_ascii(slice_str(rest, 0, pipe_idx))
        let vals = split_ws(
          trim_ascii(slice_str(rest, pipe_idx + 1, rest.length())),
        )
        if label.length() == 0 || vals.length() != 3 {
          return Err(
            ParseError(
              line_no, "SURCHARGE requires non-empty label and 3 numbers: <x_start> <x_end> <pressure>",
            ),
          )
        }
        let (len_s, str_s, _) = unit_scales(u)
        let xs = match
          parse_finite_double(vals[0], line_no, "SURCHARGE.x_start") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        let xe = match
          parse_finite_double(vals[1], line_no, "SURCHARGE.x_end") {
          Ok(v) => v * len_s
          Err(e) => return Err(e)
        }
        let q = match
          parse_finite_double(vals[2], line_no, "SURCHARGE.pressure") {
          Ok(v) => v * str_s
          Err(e) => return Err(e)
        }
        surcharges.push({ label, x_start: xs, x_end: xe, pressure_kpa: q, })
        idx = idx + 1
      }
      "GROUND" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before GROUND"),
            )
        }
        if ground_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate GROUND section"))
        }
        if rest.length() > 0 {
          return Err(
            ParseError(line_no, "Unexpected trailing text on GROUND header"),
          )
        }
        let (len_s, _, _) = unit_scales(u)
        match parse_polyline_block(lines, idx + 1, len_s, "GROUND", false) {
          Ok((pts, next_idx)) => {
            ground_opt = Some(pts)
            idx = next_idx
          }
          Err(e) => return Err(e)
        }
      }
      "WATER_TABLE" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before WATER_TABLE"),
            )
        }
        if water_table_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate WATER_TABLE section"))
        }
        if rest.length() > 0 {
          return Err(
            ParseError(
              line_no, "Unexpected trailing text on WATER_TABLE header",
            ),
          )
        }
        let (len_s, _, _) = unit_scales(u)
        match
          parse_polyline_block(lines, idx + 1, len_s, "WATER_TABLE", false) {
          Ok((pts, next_idx)) => {
            water_table_opt = Some(pts)
            idx = next_idx
          }
          Err(e) => return Err(e)
        }
      }
      "SLIP_SURFACE" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before SLIP_SURFACE"),
            )
        }
        if slip_surface_opt is Some(_) {
          return Err(ParseError(line_no, "Duplicate SLIP_SURFACE section"))
        }
        if rest.length() > 0 {
          return Err(
            ParseError(
              line_no, "Unexpected trailing text on SLIP_SURFACE header",
            ),
          )
        }
        let (len_s, _, _) = unit_scales(u)
        match
          parse_polyline_block(lines, idx + 1, len_s, "SLIP_SURFACE", false) {
          Ok((pts, next_idx)) => {
            slip_surface_opt = Some(pts)
            idx = next_idx
          }
          Err(e) => return Err(e)
        }
      }
      "LAYER" => {
        let u = match units_opt {
          Some(v) => v
          None =>
            return Err(
              ParseError(line_no, "UNITS must be declared before LAYER"),
            )
        }
        let (len_s, str_s, gam_s) = unit_scales(u)
        let layer_idx = layers.length()
        let (lname, c, phi, gam, gamsat, ru, color) = match
          parse_layer_header(rest, line_no, layer_idx, str_s, gam_s) {
          Ok(tup) => tup
          Err(e) => return Err(e)
        }
        match
          parse_polyline_block(
            lines,
            idx + 1,
            len_s,
            "LAYER '" + lname + "'",
            layer_idx == 0,
          ) {
          Ok((pts, next_idx)) => {
            layers.push({
              name: lname,
              top_boundary: pts,
              cohesion_kpa: c,
              friction_deg: phi,
              unit_weight_kn_m3: gam,
              sat_unit_weight_kn_m3: gamsat,
              ru,
              color_hex: color,
            })
            idx = next_idx
          }
          Err(e) => return Err(e)
        }
      }
      other =>
        return Err(
          ParseError(
            line_no,
            "Unknown or unsupported directive '" + other + "'",
          ),
        )
    }
  }

  let units = match units_opt {
    Some(u) => u
    None =>
      return Err(
        ParseError(1, "Missing mandatory UNITS directive (SI or IMPERIAL)"),
      )
  }
  let ground = match ground_opt {
    Some(g) => g
    None => return Err(ParseError(1, "Missing mandatory GROUND section"))
  }
  let name = match name_opt {
    Some(n) => n
    None => return Err(ParseError(1, "Missing mandatory NAME directive"))
  }
  let profile : SlopeProfile = {
    name,
    source_units: units,
    ground,
    layers,
    water_table: match water_table_opt {
      Some(wt) => wt
      None => []
    },
    water_unit_weight_kn_m3: match water_gamma_opt {
      Some(wg) => wg
      None => DEFAULT_WATER_UNIT_WEIGHT_KN_M3
    },
    surcharges,
    tension_crack: crack_opt,
    seismic: match seismic_opt {
      Some(s) => s
      None => { kh: 0.0, kv: 0.0, }
    },
    default_circle: circle_opt,
    default_slip_surface: match slip_surface_opt {
      Some(ss) => ss
      None => []
    },
  }
  match validate_profile(profile) {
    Ok(_) => Ok(profile)
    Err(e) => Err(e)
  }
}

///|
fn json_number(j : Json, field : String) -> Result[Double, SlopeError] {
  match j {
    Number(v, ..) =>
      if is_finite(v) {
        Ok(v)
      } else {
        Err(ParseError(1, "Non-finite JSON number for '" + field + "'"))
      }
    _ => Err(ParseError(1, "Expected JSON number for '" + field + "'"))
  }
}

///|
fn json_string(j : Json, field : String) -> Result[String, SlopeError] {
  match j {
    String(s) => Ok(s)
    _ => Err(ParseError(1, "Expected JSON string for '" + field + "'"))
  }
}

///|
fn json_points(
  j : Json,
  field : String,
  len_scale : Double,
) -> Result[Array[Point2D], SlopeError] {
  let arr = match j {
    Array(items) => items
    _ => return Err(ParseError(1, "Expected JSON array for '" + field + "'"))
  }
  let pts : Array[Point2D] = []
  for i in 0..<arr.length() {
    match arr[i] {
      Array(pair) => {
        if pair.length() != 2 {
          return Err(
            ParseError(
              1,
              field + "[" + i.to_string() + "] must be [x, y] or {x, y}",
            ),
          )
        }
        let x = match json_number(pair[0], field + ".x") {
          Ok(v) => v * len_scale
          Err(e) => return Err(e)
        }
        let y = match json_number(pair[1], field + ".y") {
          Ok(v) => v * len_scale
          Err(e) => return Err(e)
        }
        pts.push({ x, y, })
      }
      Object(obj) => {
        for kv in obj {
          if kv.0 != "x" && kv.0 != "y" {
            return Err(
              ParseError(1, "Unknown key '" + kv.0 + "' in " + field + " point"),
            )
          }
        }
        let xj = match obj.get("x") {
          Some(v) => v
          None => return Err(ParseError(1, field + " point missing 'x'"))
        }
        let yj = match obj.get("y") {
          Some(v) => v
          None => return Err(ParseError(1, field + " point missing 'y'"))
        }
        let x = match json_number(xj, field + ".x") {
          Ok(v) => v * len_scale
          Err(e) => return Err(e)
        }
        let y = match json_number(yj, field + ".y") {
          Ok(v) => v * len_scale
          Err(e) => return Err(e)
        }
        pts.push({ x, y, })
      }
      _ =>
        return Err(
          ParseError(1, field + " point must be [x, y] array or {x, y} object"),
        )
    }
  }
  Ok(pts)
}

///|
fn parse_slope_json(raw : String) -> Result[SlopeProfile, SlopeError] {
  let clean = strip_bom(raw)
  let root = try @json.parse(clean[:]) catch {
    err => return Err(ParseError(1, "Invalid JSON syntax: " + err.to_string()))
  } noraise {
    j => j
  }
  let obj = match root {
    Object(m) => m
    _ =>
      return Err(ParseError(1, "JSON slope model must be a top-level object"))
  }
  // Fail-closed: reject unknown top-level keys
  for kv in obj {
    match kv.0 {
      "name"
      | "units"
      | "ground"
      | "layers"
      | "water_table"
      | "water_unit_weight"
      | "surcharges"
      | "tension_crack"
      | "seismic"
      | "default_circle"
      | "slip_surface" => ()
      other =>
        return Err(ParseError(1, "Unknown top-level JSON key '" + other + "'"))
    }
  }
  let name = match obj.get("name") {
    Some(v) =>
      match json_string(v, "name") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
    None =>
      return Err(ParseError(1, "JSON slope model missing required 'name'"))
  }
  let units = match obj.get("units") {
    Some(v) =>
      match json_string(v, "units") {
        Ok(s) =>
          match parse_unit_keyword(s, 1) {
            Ok(u) => u
            Err(e) => return Err(e)
          }
        Err(e) => return Err(e)
      }
    None =>
      return Err(
        ParseError(
          1, "JSON slope model missing required 'units' ('SI' or 'IMPERIAL')",
        ),
      )
  }
  let (len_s, str_s, gam_s) = unit_scales(units)
  let ground = match obj.get("ground") {
    Some(v) =>
      match json_points(v, "ground", len_s) {
        Ok(pts) => pts
        Err(e) => return Err(e)
      }
    None =>
      return Err(ParseError(1, "JSON slope model missing required 'ground'"))
  }
  let layers_json = match obj.get("layers") {
    Some(Array(arr)) => arr
    Some(_) => return Err(ParseError(1, "'layers' must be a JSON array"))
    None =>
      return Err(ParseError(1, "JSON slope model missing required 'layers'"))
  }
  let layers : Array[SoilLayer] = []
  for idx in 0..<layers_json.length() {
    let lobj = match layers_json[idx] {
      Object(m) => m
      _ =>
        return Err(
          ParseError(1, "layers[" + idx.to_string() + "] must be a JSON object"),
        )
    }
    for kv in lobj {
      match kv.0 {
        "name"
        | "top_boundary"
        | "cohesion"
        | "friction_deg"
        | "unit_weight"
        | "sat_unit_weight"
        | "ru"
        | "color_hex" => ()
        other =>
          return Err(
            ParseError(
              1,
              "Unknown key '" + other + "' in layers[" + idx.to_string() + "]",
            ),
          )
      }
    }
    let lname = match lobj.get("name") {
      Some(v) =>
        match json_string(v, "layer.name") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
      None => return Err(ParseError(1, "Layer missing required 'name'"))
    }
    let c = match lobj.get("cohesion") {
      Some(v) =>
        match json_number(v, "layer.cohesion") {
          Ok(x) => x * str_s
          Err(e) => return Err(e)
        }
      None => return Err(ParseError(1, "Layer missing required 'cohesion'"))
    }
    let phi = match lobj.get("friction_deg") {
      Some(v) =>
        match json_number(v, "layer.friction_deg") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
      None => return Err(ParseError(1, "Layer missing required 'friction_deg'"))
    }
    let gam = match lobj.get("unit_weight") {
      Some(v) =>
        match json_number(v, "layer.unit_weight") {
          Ok(x) => x * gam_s
          Err(e) => return Err(e)
        }
      None => return Err(ParseError(1, "Layer missing required 'unit_weight'"))
    }
    let gamsat = match lobj.get("sat_unit_weight") {
      Some(v) =>
        match json_number(v, "layer.sat_unit_weight") {
          Ok(x) => x * gam_s
          Err(e) => return Err(e)
        }
      None => gam
    }
    let ru = match lobj.get("ru") {
      Some(v) =>
        match json_number(v, "layer.ru") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
      None => 0.0
    }
    let color = match lobj.get("color_hex") {
      Some(v) =>
        match json_string(v, "layer.color_hex") {
          Ok(s) =>
            if is_valid_hex_color(s) {
              s
            } else {
              return Err(ParseError(1, "Invalid hex color '" + s + "'"))
            }
          Err(e) => return Err(e)
        }
      None => default_layer_color(idx)
    }
    let top_boundary = match lobj.get("top_boundary") {
      Some(v) =>
        match json_points(v, "layer.top_boundary", len_s) {
          Ok(pts) => pts
          Err(e) => return Err(e)
        }
      None => []
    }
    layers.push({
      name: lname,
      top_boundary,
      cohesion_kpa: c,
      friction_deg: phi,
      unit_weight_kn_m3: gam,
      sat_unit_weight_kn_m3: gamsat,
      ru,
      color_hex: color,
    })
  }
  let water_table = match obj.get("water_table") {
    Some(Null) | None => []
    Some(v) =>
      match json_points(v, "water_table", len_s) {
        Ok(pts) => pts
        Err(e) => return Err(e)
      }
  }
  let water_gamma = match obj.get("water_unit_weight") {
    Some(Null) | None => DEFAULT_WATER_UNIT_WEIGHT_KN_M3
    Some(v) =>
      match json_number(v, "water_unit_weight") {
        Ok(x) => x * gam_s
        Err(e) => return Err(e)
      }
  }
  let surcharges : Array[SurchargeLoad] = []
  match obj.get("surcharges") {
    Some(Null) | None => ()
    Some(Array(arr)) =>
      for item in arr {
        let sobj = match item {
          Object(m) => m
          _ => return Err(ParseError(1, "surcharges item must be JSON object"))
        }
        for kv in sobj {
          match kv.0 {
            "label" | "x_start" | "x_end" | "pressure" => ()
            other =>
              return Err(ParseError(1, "Unknown surcharge key '" + other + "'"))
          }
        }
        let lbl = match sobj.get("label") {
          Some(v) =>
            match json_string(v, "surcharge.label") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
          None => "Surcharge"
        }
        let xs = match sobj.get("x_start") {
          Some(v) =>
            match json_number(v, "surcharge.x_start") {
              Ok(x) => x * len_s
              Err(e) => return Err(e)
            }
          None => return Err(ParseError(1, "surcharge missing 'x_start'"))
        }
        let xe = match sobj.get("x_end") {
          Some(v) =>
            match json_number(v, "surcharge.x_end") {
              Ok(x) => x * len_s
              Err(e) => return Err(e)
            }
          None => return Err(ParseError(1, "surcharge missing 'x_end'"))
        }
        let q = match sobj.get("pressure") {
          Some(v) =>
            match json_number(v, "surcharge.pressure") {
              Ok(x) => x * str_s
              Err(e) => return Err(e)
            }
          None => return Err(ParseError(1, "surcharge missing 'pressure'"))
        }
        surcharges.push({ label: lbl, x_start: xs, x_end: xe, pressure_kpa: q, })
      }
    Some(_) => return Err(ParseError(1, "'surcharges' must be a JSON array"))
  }
  let tension_crack : TensionCrack? = match obj.get("tension_crack") {
    Some(Null) | None => None
    Some(Object(m)) => {
      for kv in m {
        if kv.0 != "depth" && kv.0 != "water_depth" {
          return Err(ParseError(1, "Unknown tension_crack key '" + kv.0 + "'"))
        }
      }
      let d = match m.get("depth") {
        Some(v) =>
          match json_number(v, "tension_crack.depth") {
            Ok(x) => x * len_s
            Err(e) => return Err(e)
          }
        None => return Err(ParseError(1, "tension_crack missing 'depth'"))
      }
      let wd = match m.get("water_depth") {
        Some(v) =>
          match json_number(v, "tension_crack.water_depth") {
            Ok(x) => x * len_s
            Err(e) => return Err(e)
          }
        None => 0.0
      }
      Some({ depth_m: d, water_depth_m: wd, })
    }
    Some(_) => return Err(ParseError(1, "'tension_crack' must be JSON object"))
  }
  let seismic : SeismicLoad = match obj.get("seismic") {
    Some(Null) | None => { kh: 0.0, kv: 0.0, }
    Some(Object(m)) => {
      for kv in m {
        if kv.0 != "kh" && kv.0 != "kv" {
          return Err(ParseError(1, "Unknown seismic key '" + kv.0 + "'"))
        }
      }
      let kh = match m.get("kh") {
        Some(v) =>
          match json_number(v, "seismic.kh") {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => 0.0
      }
      let kv = match m.get("kv") {
        Some(v) =>
          match json_number(v, "seismic.kv") {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => 0.0
      }
      { kh, kv, }
    }
    Some(_) => return Err(ParseError(1, "'seismic' must be JSON object"))
  }
  let default_circle : SlipCircle? = match obj.get("default_circle") {
    Some(Null) | None => None
    Some(Object(m)) => {
      for kv in m {
        if kv.0 != "xc" && kv.0 != "yc" && kv.0 != "radius" {
          return Err(ParseError(1, "Unknown default_circle key '" + kv.0 + "'"))
        }
      }
      let xc = match m.get("xc") {
        Some(v) =>
          match json_number(v, "default_circle.xc") {
            Ok(x) => x * len_s
            Err(e) => return Err(e)
          }
        None => return Err(ParseError(1, "default_circle missing 'xc'"))
      }
      let yc = match m.get("yc") {
        Some(v) =>
          match json_number(v, "default_circle.yc") {
            Ok(x) => x * len_s
            Err(e) => return Err(e)
          }
        None => return Err(ParseError(1, "default_circle missing 'yc'"))
      }
      let r = match m.get("radius") {
        Some(v) =>
          match json_number(v, "default_circle.radius") {
            Ok(x) => x * len_s
            Err(e) => return Err(e)
          }
        None => return Err(ParseError(1, "default_circle missing 'radius'"))
      }
      Some({ xc, yc, radius: r, })
    }
    Some(_) => return Err(ParseError(1, "'default_circle' must be JSON object"))
  }
  let default_slip_surface = match obj.get("slip_surface") {
    Some(Null) | None => []
    Some(v) =>
      match json_points(v, "slip_surface", len_s) {
        Ok(pts) => pts
        Err(e) => return Err(e)
      }
  }
  let profile : SlopeProfile = {
    name,
    source_units: units,
    ground,
    layers,
    water_table,
    water_unit_weight_kn_m3: water_gamma,
    surcharges,
    tension_crack,
    seismic,
    default_circle,
    default_slip_surface,
  }
  match validate_profile(profile) {
    Ok(_) => Ok(profile)
    Err(e) => Err(e)
  }
}

///|
/// Parse either the structured `.slope` text format or strict JSON slope format into a normalized SI `SlopeProfile`.
pub fn parse_slope(text : String) -> Result[SlopeProfile, SlopeError] {
  if text.length() > MAX_SLOPE_INPUT_BYTES {
    return Err(
      ParseError(
        1,
        "Slope input exceeds maximum allowed size (" +
        MAX_SLOPE_INPUT_BYTES.to_string() +
        " bytes)",
      ),
    )
  }
  let clean = trim_ascii(strip_bom(text))
  if clean.length() == 0 {
    return Err(ParseError(1, "Empty slope model input"))
  }
  if clean[0].to_int() == 123 {
    parse_slope_json(text)
  } else {
    parse_slope_text(text)
  }
}

///|
/// Strictly decode raw UTF-8 bytes (after optional UTF-8 BOM) into a MoonBit `String`, failing closed on malformed sequences.
fn decode_utf8_strict(
  data : Bytes,
  start : Int32,
) -> Result[String, SlopeError] {
  let n = data.length()
  let sb = StringBuilder(capacity=if n > start { n - start } else { 0 })
  let mut i = start
  while i < n {
    let b0 = data[i].to_int()
    if b0 == 0 {
      return Err(
        ParseError(
          1, "Null byte (U+0000) is not permitted in UTF-8 slope input",
        ),
      )
    } else if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xE0) == 0xC0 {
      if i + 1 >= n {
        return Err(
          ParseError(
            1,
            "Truncated 2-byte UTF-8 sequence at byte " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return Err(
          ParseError(
            1,
            "Invalid UTF-8 continuation byte at offset " + (i + 1).to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      if cp < 0x80 {
        return Err(
          ParseError(
            1,
            "Overlong 2-byte UTF-8 sequence at offset " + i.to_string(),
          ),
        )
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 2
    } else if (b0 & 0xF0) == 0xE0 {
      if i + 2 >= n {
        return Err(
          ParseError(
            1,
            "Truncated 3-byte UTF-8 sequence at byte " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(
          ParseError(
            1,
            "Invalid UTF-8 continuation byte in 3-byte sequence at offset " +
            i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      if cp < 0x800 {
        return Err(
          ParseError(
            1,
            "Overlong 3-byte UTF-8 sequence at offset " + i.to_string(),
          ),
        )
      }
      if cp >= 0xD800 && cp <= 0xDFFF {
        return Err(
          ParseError(
            1,
            "Invalid UTF-8 surrogate code point at offset " + i.to_string(),
          ),
        )
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 3
    } else if (b0 & 0xF8) == 0xF0 {
      if i + 3 >= n {
        return Err(
          ParseError(
            1,
            "Truncated 4-byte UTF-8 sequence at byte " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      let b3 = data[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(
          ParseError(
            1,
            "Invalid UTF-8 continuation byte in 4-byte sequence at offset " +
            i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return Err(
          ParseError(
            1,
            "Invalid or overlong 4-byte UTF-8 sequence at offset " +
            i.to_string(),
          ),
        )
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else {
      return Err(
        ParseError(
          1,
          "Invalid UTF-8 leading byte 0x" +
          b0.to_string() +
          " at offset " +
          i.to_string(),
        ),
      )
    }
  }
  Ok(sb.to_string())
}

///|
/// Strictly decode UTF-16 LE or UTF-16 BE bytes (after 2-byte BOM), rejecting odd length, lone surrogates, and NUL code units.
fn decode_utf16_strict(
  data : Bytes,
  little_endian : Bool,
) -> Result[String, SlopeError] {
  let n = data.length()
  if (n - 2) % 2 != 0 {
    return Err(
      ParseError(
        1,
        "Truncated UTF-16 input: odd byte count (" + n.to_string() + ")",
      ),
    )
  }
  let sb = StringBuilder(capacity=(n - 2) / 2)
  let mut i = 2
  while i < n {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let cu = if little_endian { b0 | (b1 << 8) } else { (b0 << 8) | b1 }
    if cu == 0 {
      return Err(
        ParseError(
          1, "Null code unit (U+0000) is not permitted in UTF-16 slope input",
        ),
      )
    } else if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 3 >= n {
        return Err(
          ParseError(
            1,
            "Truncated UTF-16 high surrogate at byte offset " + i.to_string(),
          ),
        )
      }
      let l0 = data[i + 2].to_int()
      let l1 = data[i + 3].to_int()
      let lo = if little_endian { l0 | (l1 << 8) } else { (l0 << 8) | l1 }
      if lo < 0xDC00 || lo > 0xDFFF {
        return Err(
          ParseError(
            1,
            "Unpaired UTF-16 high surrogate at byte offset " + i.to_string(),
          ),
        )
      }
      let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else if cu >= 0xDC00 && cu <= 0xDFFF {
      return Err(
        ParseError(
          1,
          "Unpaired UTF-16 low surrogate at byte offset " + i.to_string(),
        ),
      )
    } else {
      sb.write_char(cu.unsafe_to_char())
      i = i + 2
    }
  }
  Ok(sb.to_string())
}

///|
/// Parse raw file `Bytes` supporting UTF-8 (with or without BOM), UTF-16 LE BOM (`FF FE`), and UTF-16 BE BOM (`FE FF`),
/// failing closed on invalid UTF-8 sequences, truncated UTF-16, unpaired surrogates, or NUL code units.
pub fn parse_slope_bytes(data : Bytes) -> Result[SlopeProfile, SlopeError] {
  let n = data.length()
  if n == 0 {
    return Err(ParseError(1, "Empty byte buffer input"))
  }
  if n > MAX_SLOPE_INPUT_BYTES {
    return Err(
      ParseError(
        1,
        "Raw byte buffer exceeds maximum allowed size (" +
        MAX_SLOPE_INPUT_BYTES.to_string() +
        " bytes)",
      ),
    )
  }
  let decoded = if n >= 3 &&
    data[0].to_int() == 0xEF &&
    data[1].to_int() == 0xBB &&
    data[2].to_int() == 0xBF {
    decode_utf8_strict(data, 3)
  } else if n >= 2 && data[0].to_int() == 0xFF && data[1].to_int() == 0xFE {
    decode_utf16_strict(data, true)
  } else if n >= 2 && data[0].to_int() == 0xFE && data[1].to_int() == 0xFF {
    decode_utf16_strict(data, false)
  } else {
    decode_utf8_strict(data, 0)
  }
  match decoded {
    Ok(text) => parse_slope(text)
    Err(e) => Err(e)
  }
}

///|
/// Serialize a normalized SI `SlopeProfile` to canonical `.slope` text in either `SI` or `Imperial` units.
pub fn serialize_slope(
  profile : SlopeProfile,
  units~ : UnitSystem = SI,
) -> String {
  let (len_s, str_s, gam_s) = unit_scales(units)
  let inv_len = 1.0 / len_s
  let inv_str = 1.0 / str_s
  let inv_gam = 1.0 / gam_s

  let sb = StringBuilder(capacity=1024)
  sb.write_string("SLOPE_V1\n")
  sb.write_string("NAME ")
  sb.write_string(profile.name)
  sb.write_string("\n")
  sb.write_string("UNITS ")
  sb.write_string(units.keyword())
  sb.write_string("\n")
  if (profile.water_unit_weight_kn_m3 - DEFAULT_WATER_UNIT_WEIGHT_KN_M3).abs() >
    1.0e-12 {
    sb.write_string("WATER_GAMMA ")
    sb.write_string((profile.water_unit_weight_kn_m3 * inv_gam).to_string())
    sb.write_string("\n")
  }
  if profile.seismic.kh != 0.0 || profile.seismic.kv != 0.0 {
    sb.write_string("SEISMIC ")
    sb.write_string(profile.seismic.kh.to_string())
    sb.write_string(" ")
    sb.write_string(profile.seismic.kv.to_string())
    sb.write_string("\n")
  }
  match profile.tension_crack {
    None => ()
    Some(tc) => {
      sb.write_string("TENSION_CRACK ")
      sb.write_string((tc.depth_m * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((tc.water_depth_m * inv_len).to_string())
      sb.write_string("\n")
    }
  }
  match profile.default_circle {
    None => ()
    Some(c) => {
      sb.write_string("CIRCLE ")
      sb.write_string((c.xc * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((c.yc * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((c.radius * inv_len).to_string())
      sb.write_string("\n")
    }
  }
  for s in profile.surcharges {
    sb.write_string("SURCHARGE ")
    sb.write_string(s.label)
    sb.write_string(" | ")
    sb.write_string((s.x_start * inv_len).to_string())
    sb.write_string(" ")
    sb.write_string((s.x_end * inv_len).to_string())
    sb.write_string(" ")
    sb.write_string((s.pressure_kpa * inv_str).to_string())
    sb.write_string("\n")
  }
  sb.write_string("\nGROUND\n")
  for p in profile.ground {
    sb.write_string("  ")
    sb.write_string((p.x * inv_len).to_string())
    sb.write_string(" ")
    sb.write_string((p.y * inv_len).to_string())
    sb.write_string("\n")
  }
  sb.write_string("END\n")
  for layer in profile.layers {
    sb.write_string("\nLAYER ")
    sb.write_string(layer.name)
    sb.write_string(" | c=")
    sb.write_string((layer.cohesion_kpa * inv_str).to_string())
    sb.write_string(" phi=")
    sb.write_string(layer.friction_deg.to_string())
    sb.write_string(" gamma=")
    sb.write_string((layer.unit_weight_kn_m3 * inv_gam).to_string())
    sb.write_string(" gamma_sat=")
    sb.write_string((layer.sat_unit_weight_kn_m3 * inv_gam).to_string())
    sb.write_string(" ru=")
    sb.write_string(layer.ru.to_string())
    sb.write_string(" color=")
    sb.write_string(layer.color_hex)
    sb.write_string("\n")
    for p in layer.top_boundary {
      sb.write_string("  ")
      sb.write_string((p.x * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((p.y * inv_len).to_string())
      sb.write_string("\n")
    }
    sb.write_string("END\n")
  }
  if profile.water_table.length() >= 2 {
    sb.write_string("\nWATER_TABLE\n")
    for p in profile.water_table {
      sb.write_string("  ")
      sb.write_string((p.x * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((p.y * inv_len).to_string())
      sb.write_string("\n")
    }
    sb.write_string("END\n")
  }
  if profile.default_slip_surface.length() >= 2 {
    sb.write_string("\nSLIP_SURFACE\n")
    for p in profile.default_slip_surface {
      sb.write_string("  ")
      sb.write_string((p.x * inv_len).to_string())
      sb.write_string(" ")
      sb.write_string((p.y * inv_len).to_string())
      sb.write_string("\n")
    }
    sb.write_string("END\n")
  }
  sb.to_string()
}
