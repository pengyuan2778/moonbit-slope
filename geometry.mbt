///|
/// Evaluate a piecewise-linear polyline `pts` at horizontal coordinate `x` (clamped flat outside endpoints).
pub fn eval_polyline(pts : Array[Point2D], x : Double) -> Double {
  let n = pts.length()
  if n == 0 {
    return 0.0
  }
  if n == 1 || x <= pts[0].x {
    return pts[0].y
  }
  if x >= pts[n - 1].x {
    return pts[n - 1].y
  }
  let mut lo = 0
  let mut hi = n - 1
  while hi - lo > 1 {
    let mid = (lo + hi) / 2
    if pts[mid].x <= x {
      lo = mid
    } else {
      hi = mid
    }
  }
  let p0 = pts[lo]
  let p1 = pts[hi]
  let dx = p1.x - p0.x
  if dx <= 0.0 {
    p0.y
  } else {
    p0.y + (p1.y - p0.y) * ((x - p0.x) / dx)
  }
}

///|
/// Compute the ordered effective top-interface elevations `z[0..m]` of all soil layers at horizontal coordinate `x`.
/// `z[0] = ground(x)`, `z[k] = min(z[k-1], top_boundary_k(x))`, ensuring clean pinch-outs without negative thickness.
fn layer_interface_elevations(
  profile : SlopeProfile,
  x : Double,
) -> Array[Double] {
  let m = profile.layers.length()
  let z : Array[Double] = Array::make(m, 0.0)
  let yg = eval_polyline(profile.ground, x)
  z[0] = yg
  for k in 1..<m {
    let raw_top = eval_polyline(profile.layers[k].top_boundary, x)
    z[k] = if raw_top < z[k - 1] { raw_top } else { z[k - 1] }
  }
  z
}

///|
/// Return the index of the soil layer at point `(x, y)` below the ground surface.
pub fn layer_index_at(profile : SlopeProfile, x : Double, y : Double) -> Int32 {
  let m = profile.layers.length()
  if m <= 1 {
    return 0
  }
  let z = layer_interface_elevations(profile, x)
  // Pick deepest layer whose top interface is >= y (handles exact interfaces & pinch-outs deterministically)
  let mut chosen = 0
  for k in 0..<m {
    let top_k = z[k]
    let bot_k = if k + 1 < m { z[k + 1] } else { -1.0e30 }
    if top_k > bot_k + 1.0e-12 && y <= top_k + 1.0e-12 && y >= bot_k - 1.0e-12 {
      chosen = k
      if y > bot_k + 1.0e-12 {
        return k
      }
    }
  }
  chosen
}

///|
/// Evaluate vertical column weight density `w(x)` (kN/m^2) and vertical weight-elevation moment `m_y(x)` (kN/m)
/// between base elevation `y_base` and ground elevation at coordinate `x`.
fn column_weight_and_moment(
  profile : SlopeProfile,
  x : Double,
  y_base : Double,
) -> (Double, Double) {
  let yg = eval_polyline(profile.ground, x)
  if yg <= y_base {
    return (0.0, 0.0)
  }
  let m = profile.layers.length()
  let z = layer_interface_elevations(profile, x)
  let has_wt = profile.water_table.length() >= 2
  let yw = if has_wt { eval_polyline(profile.water_table, x) } else { -1.0e30 }

  let mut w_sum = 0.0
  let mut my_sum = 0.0
  for k in 0..<m {
    let y_hi = z[k]
    let layer_bot = if k + 1 < m { z[k + 1] } else { y_base }
    let y_lo = if layer_bot > y_base { layer_bot } else { y_base }
    if y_hi <= y_lo {
      continue
    }
    let layer = profile.layers[k]
    if !has_wt || yw <= y_lo {
      // Entire segment unsaturated
      let h = y_hi - y_lo
      let w_seg = layer.unit_weight_kn_m3 * h
      w_sum = w_sum + w_seg
      my_sum = my_sum + w_seg * (0.5 * (y_hi + y_lo))
    } else if yw >= y_hi {
      // Entire segment saturated
      let h = y_hi - y_lo
      let w_seg = layer.sat_unit_weight_kn_m3 * h
      w_sum = w_sum + w_seg
      my_sum = my_sum + w_seg * (0.5 * (y_hi + y_lo))
    } else {
      // Split at water table yw
      let h_sat = yw - y_lo
      let w_sat = layer.sat_unit_weight_kn_m3 * h_sat
      let h_unsat = y_hi - yw
      let w_unsat = layer.unit_weight_kn_m3 * h_unsat
      w_sum = w_sum + w_sat + w_unsat
      my_sum = my_sum +
        w_sat * (0.5 * (yw + y_lo)) +
        w_unsat * (0.5 * (y_hi + yw))
    }
  }
  (w_sum, my_sum)
}

///|
/// Evaluate lower circular arc elevation `y_c - sqrt(R^2 - (x - x_c)^2)`.
fn circle_lower_y(circle : SlipCircle, x : Double) -> Double {
  let dx = x - circle.xc
  let rem = circle.radius * circle.radius - dx * dx
  if rem <= 0.0 {
    circle.yc
  } else {
    circle.yc - rem.sqrt()
  }
}

///|
/// Integrate slice weight `W` and vertical centroid `y_cg` across `[x_left, x_right]` using composite `panels`-panel trapezoidal rule.
pub fn integrate_slice_weight(
  profile : SlopeProfile,
  circle : SlipCircle,
  x_left : Double,
  x_right : Double,
  panels~ : Int32 = 4,
) -> (Double, Double) {
  let n_pan = if panels < 1 { 1 } else { panels }
  let h = (x_right - x_left) / n_pan.to_double()
  let mut w_int = 0.0
  let mut my_int = 0.0
  for j in 0..<=n_pan {
    let x = x_left + h * j.to_double()
    let yb = circle_lower_y(circle, x)
    let (wx, myx) = column_weight_and_moment(profile, x, yb)
    let coeff = if j == 0 || j == n_pan { 0.5 } else { 1.0 }
    w_int = w_int + coeff * wx
    my_int = my_int + coeff * myx
  }
  let w_total = w_int * h
  let my_total = my_int * h
  let y_cg = if w_total > 1.0e-15 {
    my_total / w_total
  } else {
    0.5 *
    (
      eval_polyline(profile.ground, 0.5 * (x_left + x_right)) +
      circle_lower_y(circle, 0.5 * (x_left + x_right))
    )
  }
  (w_total, y_cg)
}

///|
fn sort_doubles(arr : Array[Double]) -> Unit {
  // Simple insertion sort (ground intersection list has <= ~10 roots)
  let n = arr.length()
  for i in 1..<n {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > key {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
  }
}

///|
/// Find the primary contiguous `[x_left, x_right]` ground-surface intersection span of a lower slip circle.
fn intersect_circle_ground(
  ground : Array[Point2D],
  circle : SlipCircle,
) -> Result[(Double, Double), SlopeError] {
  if !is_finite(circle.xc) ||
    !is_finite(circle.yc) ||
    !is_finite(circle.radius) ||
    circle.radius <= 0.0 {
    return Err(
      GeometryError("Slip circle must have finite center and positive radius"),
    )
  }
  let roots : Array[Double] = []
  let r2 = circle.radius * circle.radius
  let eps = 1.0e-9
  for i in 0..<(ground.length() - 1) {
    let p0 = ground[i]
    let p1 = ground[i + 1]
    let dx = p1.x - p0.x
    if dx <= 0.0 {
      continue
    }
    let m = (p1.y - p0.y) / dx
    let q = p0.y - m * p0.x
    let a = 1.0 + m * m
    let b = 2.0 * (m * (q - circle.yc) - circle.xc)
    let c = circle.xc * circle.xc + (q - circle.yc) * (q - circle.yc) - r2
    let disc = b * b - 4.0 * a * c
    if disc < -1.0e-9 {
      continue
    }
    let sqrt_d = if disc > 0.0 { disc.sqrt() } else { 0.0 }
    let r1 = (-b - sqrt_d) / (2.0 * a)
    let r2_root = (-b + sqrt_d) / (2.0 * a)
    let cand : FixedArray[Double] = [r1, r2_root]
    for raw_x in cand {
      if raw_x >= p0.x - eps && raw_x <= p1.x + eps {
        let clamped_x = if raw_x < p0.x {
          p0.x
        } else if raw_x > p1.x {
          p1.x
        } else {
          raw_x
        }
        let y_pt = p0.y + m * (clamped_x - p0.x)
        if y_pt <= circle.yc + 1.0e-6 {
          roots.push(clamped_x)
        }
      }
    }
  }
  if roots.length() < 2 {
    return Err(
      GeometryError(
        "Slip circle does not intersect ground surface at two points",
      ),
    )
  }
  sort_doubles(roots)
  // Deduplicate close roots
  let uniq : Array[Double] = []
  for r in roots {
    if uniq.length() == 0 || (r - uniq[uniq.length() - 1]).abs() > 1.0e-6 {
      uniq.push(r)
    }
  }
  if uniq.length() < 2 {
    return Err(
      GeometryError("Slip circle is only tangent to the ground surface"),
    )
  }
  // Pick the widest contiguous interval where the circle arc lies strictly beneath the ground
  let mut best_found = false
  let mut best_l = 0.0
  let mut best_r = 0.0
  let mut best_span = 0.0
  let mut seg_active = false
  let mut cur_l = 0.0
  for i in 0..<(uniq.length() - 1) {
    let xl = uniq[i]
    let xr = uniq[i + 1]
    let xm = 0.5 * (xl + xr)
    let below = circle_lower_y(circle, xm) < eval_polyline(ground, xm) - 1.0e-6
    if below {
      if !seg_active {
        cur_l = xl
        seg_active = true
      }
      let span = xr - cur_l
      if span > best_span {
        best_found = true
        best_l = cur_l
        best_r = xr
        best_span = span
      }
    } else {
      seg_active = false
    }
  }
  if !best_found || best_span <= 1.0e-5 {
    return Err(
      GeometryError(
        "Slip circle encloses no positive soil mass below ground surface",
      ),
    )
  }
  // Guard against circles whose center is not above the entire span
  if (best_l - circle.xc).abs() >= circle.radius * 0.9999 ||
    (best_r - circle.xc).abs() >= circle.radius * 0.9999 {
    return Err(
      GeometryError(
        "Slip circle intersects ground too close to vertical equator (|x - xc| >= 0.9999 R)",
      ),
    )
  }
  Ok((best_l, best_r))
}

///|
/// Find the upslope tension crack truncation coordinate `x_crack` where `ground(x) - circle_lower_y(x) = z_c`.
fn locate_tension_crack(
  ground : Array[Point2D],
  circle : SlipCircle,
  x_l : Double,
  x_r : Double,
  dir : SlidingDirection,
  depth_m : Double,
) -> Result[Double, SlopeError] {
  // Scan 200 intervals from upslope end inward to locate first crossing of depth(x) == depth_m
  let steps = 200
  let span = x_r - x_l
  let mut prev_x = match dir {
    LeftToRight => x_l
    RightToLeft => x_r
  }
  let mut prev_h = eval_polyline(ground, prev_x) -
    circle_lower_y(circle, prev_x)
  let mut found = false
  let mut a = prev_x
  let mut b = prev_x
  for k in 1..<=steps {
    let frac = k.to_double() / steps.to_double()
    let cur_x = match dir {
      LeftToRight => x_l + frac * span
      RightToLeft => x_r - frac * span
    }
    let cur_h = eval_polyline(ground, cur_x) - circle_lower_y(circle, cur_x)
    if cur_h >= depth_m && prev_h <= depth_m {
      a = prev_x
      b = cur_x
      found = true
      break
    }
    prev_x = cur_x
    prev_h = cur_h
  }
  if !found {
    return Err(
      GeometryError("Tension crack depth exceeds maximum depth of slip circle"),
    )
  }
  // Bisect to machine precision
  let mut lo = a
  let mut hi = b
  for _ in 0..<64 {
    let mid = 0.5 * (lo + hi)
    let hm = eval_polyline(ground, mid) - circle_lower_y(circle, mid)
    if hm < depth_m {
      lo = mid
    } else {
      hi = mid
    }
  }
  Ok(0.5 * (lo + hi))
}

///|
/// Discretize a slip circle intersecting a normalized SI `SlopeProfile` into `num_slices` vertical slices.
pub fn slice_circle(
  profile : SlopeProfile,
  circle : SlipCircle,
  num_slices~ : Int32 = 30,
) -> Result[SliceDiscretization, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if num_slices < 5 || num_slices > 500 {
    return Err(
      ValidationError(
        "num_slices must be in [5, 500], got " + num_slices.to_string(),
      ),
    )
  }
  let (raw_xl, raw_xr) = match intersect_circle_ground(profile.ground, circle) {
    Ok(span) => span
    Err(e) => return Err(e)
  }
  let raw_yl = eval_polyline(profile.ground, raw_xl)
  let raw_yr = eval_polyline(profile.ground, raw_xr)
  let direction : SlidingDirection = if raw_yr > raw_yl + 1.0e-9 {
    RightToLeft
  } else if raw_yl > raw_yr + 1.0e-9 {
    LeftToRight
  } else if profile.seismic.kh > 0.0 {
    LeftToRight
  } else {
    return Err(
      GeometryError(
        "Slip circle entry and exit ground elevations are equal with zero seismic loading",
      ),
    )
  }

  let mut x_l = raw_xl
  let mut x_r = raw_xr
  let mut crack_water_force = 0.0
  let mut crack_moment_arm = 0.0
  match profile.tension_crack {
    None => ()
    Some(tc) => {
      let x_crack = match
        locate_tension_crack(
          profile.ground,
          circle,
          raw_xl,
          raw_xr,
          direction,
          tc.depth_m,
        ) {
        Ok(xc_pt) => xc_pt
        Err(e) => return Err(e)
      }
      match direction {
        LeftToRight => x_l = x_crack
        RightToLeft => x_r = x_crack
      }
      if x_r - x_l <= 1.0e-4 {
        return Err(
          GeometryError(
            "Remaining slip surface span after tension crack truncation is too narrow",
          ),
        )
      }
      if tc.water_depth_m > 0.0 {
        crack_water_force = 0.5 *
          profile.water_unit_weight_kn_m3 *
          tc.water_depth_m *
          tc.water_depth_m
        let y_crack_bot = circle_lower_y(circle, x_crack)
        let y_force = y_crack_bot + tc.water_depth_m / 3.0
        crack_moment_arm = circle.yc - y_force
      }
    }
  }

  let sign = direction.angle_sign()
  let dx = (x_r - x_l) / num_slices.to_double()
  let slices : Array[SliceData] = Array(capacity=num_slices)
  let has_wt = profile.water_table.length() >= 2
  let mut total_w = 0.0
  let mut total_q = 0.0
  let mut total_u = 0.0

  for k in 0..<num_slices {
    let xl = x_l + dx * k.to_double()
    let xr = if k + 1 == num_slices { x_r } else { xl + dx }
    let b = xr - xl
    let xm = 0.5 * (xl + xr)
    let y_top = eval_polyline(profile.ground, xm)
    let y_base = circle_lower_y(circle, xm)
    if y_base > y_top + 1.0e-6 {
      return Err(
        GeometryError(
          "Slip arc rises above ground surface inside slice " + k.to_string(),
        ),
      )
    }
    let dy_c = circle.yc - y_base
    if dy_c <= 1.0e-6 {
      return Err(
        GeometryError(
          "Slip slice base reaches or exceeds circle center elevation",
        ),
      )
    }
    let sin_a = sign * (xm - circle.xc) / circle.radius
    let cos_a = dy_c / circle.radius
    if cos_a <= 0.05 {
      return Err(
        GeometryError(
          "Slice base inclination too steep (cos(alpha) <= 0.05) at slice " +
          k.to_string(),
        ),
      )
    }
    let alpha_rad = @math.atan2(sin_a, cos_a)
    let base_len = b / cos_a
    let (w_kn, y_cg) = integrate_slice_weight(profile, circle, xl, xr, panels=4)
    let lidx = layer_index_at(profile, xm, y_base)
    let layer = profile.layers[lidx]

    // Surface surcharge overlap on [xl, xr]
    let mut q_kn = 0.0
    for sc in profile.surcharges {
      let ov_l = if xl > sc.x_start { xl } else { sc.x_start }
      let ov_r = if xr < sc.x_end { xr } else { sc.x_end }
      if ov_r > ov_l {
        q_kn = q_kn + sc.pressure_kpa * (ov_r - ov_l)
      }
    }

    let eff_vert = (1.0 + profile.seismic.kv) * w_kn + q_kn
    let seis_h = profile.seismic.kh * w_kn

    // Pore pressure from phreatic table + optional r_u
    let mut u_kpa = 0.0
    if has_wt {
      let yw = eval_polyline(profile.water_table, xm)
      if yw > y_base {
        u_kpa = u_kpa + profile.water_unit_weight_kn_m3 * (yw - y_base)
      }
    }
    if layer.ru > 0.0 && b > 0.0 {
      u_kpa = u_kpa + layer.ru * (w_kn / b)
    }
    let u_force = u_kpa * base_len

    total_w = total_w + w_kn
    total_q = total_q + q_kn
    total_u = total_u + u_force

    slices.push({
      index: k,
      x_left: xl,
      x_mid: xm,
      x_right: xr,
      width: b,
      y_top,
      y_base,
      y_cg,
      base_length: base_len,
      alpha_rad,
      layer_index: lidx,
      cohesion_kpa: layer.cohesion_kpa,
      friction_deg: layer.friction_deg,
      weight_kn: w_kn,
      surcharge_kn: q_kn,
      effective_vertical_kn: eff_vert,
      seismic_horiz_kn: seis_h,
      pore_pressure_kpa: u_kpa,
      pore_force_kn: u_force,
    })
  }

  let (x_entry, y_entry, x_exit, y_exit) = match direction {
    LeftToRight =>
      (x_l, circle_lower_y(circle, x_l), x_r, circle_lower_y(circle, x_r))
    RightToLeft =>
      (x_r, circle_lower_y(circle, x_r), x_l, circle_lower_y(circle, x_l))
  }
  let chord_dx = x_r - x_l
  let chord_dy = circle_lower_y(circle, x_r) - circle_lower_y(circle, x_l)
  let chord_len = (chord_dx * chord_dx + chord_dy * chord_dy).sqrt()
  // Maximum perpendicular distance from slip arc to chord (exact circular sagitta)
  let half_chord = 0.5 * chord_len
  let sagitta_rem = circle.radius * circle.radius - half_chord * half_chord
  let max_depth = if sagitta_rem > 0.0 {
    circle.radius - sagitta_rem.sqrt()
  } else {
    circle.radius
  }
  let d_over_l = if chord_len > 1.0e-9 { max_depth / chord_len } else { 0.0 }

  Ok({
    circle,
    direction,
    x_entry,
    y_entry,
    x_exit,
    y_exit,
    slices,
    crack_water_force_kn: crack_water_force,
    crack_moment_arm_m: crack_moment_arm,
    total_weight_kn: total_w,
    total_surcharge_kn: total_q,
    total_pore_force_kn: total_u,
    chord_length_m: chord_len,
    max_depth_m: max_depth,
    d_over_l,
  })
}
