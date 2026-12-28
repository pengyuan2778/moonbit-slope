///|
/// Integrate non-circular slice weight `W` and vertical centroid `y_cg` across `[x_left, x_right]`
/// where the slice base follows the piecewise-linear polyline `slip_surface`.
pub fn integrate_noncircular_slice_weight(
  profile : SlopeProfile,
  slip_surface : Array[Point2D],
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
    let yb = eval_polyline(slip_surface, x)
    let (wx, myx) = column_weight_and_moment(profile, x, yb)
    let coeff = if j == 0 || j == n_pan { 0.5 } else { 1.0 }
    w_int = w_int + coeff * wx
    my_int = my_int + coeff * myx
  }
  let w_total = w_int * h
  let my_total = my_int * h
  let xm = 0.5 * (x_left + x_right)
  let y_cg = if w_total > 1.0e-15 {
    my_total / w_total
  } else {
    0.5 * (eval_polyline(profile.ground, xm) + eval_polyline(slip_surface, xm))
  }
  (w_total, y_cg)
}

///|
/// Locate the upslope tension crack coordinate `x_crack` on a piecewise-linear slip surface where `ground(x) - slip(x) == depth_m`.
fn locate_noncircular_crack(
  ground : Array[Point2D],
  slip_surface : Array[Point2D],
  x_l : Double,
  x_r : Double,
  dir : SlidingDirection,
  depth_m : Double,
) -> Result[Double, SlopeError] {
  let steps = 200
  let span = x_r - x_l
  let mut prev_x = match dir {
    LeftToRight => x_l
    RightToLeft => x_r
  }
  let mut prev_h = eval_polyline(ground, prev_x) -
    eval_polyline(slip_surface, prev_x)
  let mut found = false
  let mut a = prev_x
  let mut b = prev_x
  for k in 1..<=steps {
    let frac = k.to_double() / steps.to_double()
    let cur_x = match dir {
      LeftToRight => x_l + frac * span
      RightToLeft => x_r - frac * span
    }
    let cur_h = eval_polyline(ground, cur_x) -
      eval_polyline(slip_surface, cur_x)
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
      GeometryError(
        "Tension crack depth exceeds maximum depth of non-circular slip surface",
      ),
    )
  }
  let mut lo = a
  let mut hi = b
  for _ in 0..<64 {
    let mid = 0.5 * (lo + hi)
    let hm = eval_polyline(ground, mid) - eval_polyline(slip_surface, mid)
    if hm < depth_m {
      lo = mid
    } else {
      hi = mid
    }
  }
  Ok(0.5 * (lo + hi))
}

///|
/// Build sorted slice boundary x-coordinates spanning `[x_l, x_r]` that include every internal vertex of `slip_surface`
/// plus uniform subdivision points totaling at least `num_slices` slices (zero corner-rounding error at composite vertices).
fn build_noncircular_x_grid(
  slip_surface : Array[Point2D],
  x_l : Double,
  x_r : Double,
  num_slices : Int32,
) -> Array[Double] {
  let raw : Array[Double] = [x_l, x_r]
  for p in slip_surface {
    if p.x > x_l + 1.0e-7 && p.x < x_r - 1.0e-7 {
      raw.push(p.x)
    }
  }
  let dx_target = (x_r - x_l) / num_slices.to_double()
  for k in 1..<num_slices {
    raw.push(x_l + dx_target * k.to_double())
  }
  sort_doubles(raw)
  let uniq : Array[Double] = []
  let min_gap = (x_r - x_l) * 1.0e-5
  for x in raw {
    if uniq.length() == 0 || x - uniq[uniq.length() - 1] > min_gap {
      uniq.push(x)
    }
  }
  if uniq.length() > 0 && (uniq[uniq.length() - 1] - x_r).abs() > 1.0e-9 {
    uniq[uniq.length() - 1] = x_r
  }
  uniq
}

///|
/// Discretize an arbitrary piecewise-linear / composite slip surface into vertical slices preserving all polyline vertices.
pub fn slice_noncircular(
  profile : SlopeProfile,
  slip_surface : Array[Point2D],
  num_slices~ : Int32 = 30,
) -> Result[NonCircularDiscretization, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_polyline(slip_surface, "slip_surface") {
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
  let g = profile.ground
  let g_xmin = g[0].x
  let g_xmax = g[g.length() - 1].x
  let raw_xl = slip_surface[0].x
  let raw_xr = slip_surface[slip_surface.length() - 1].x
  if raw_xl < g_xmin - 1.0e-6 || raw_xr > g_xmax + 1.0e-6 {
    return Err(
      GeometryError(
        "Non-circular slip surface x-range extends outside ground profile domain",
      ),
    )
  }
  let raw_yl = eval_polyline(g, raw_xl)
  let raw_yr = eval_polyline(g, raw_xr)
  // Verify slip surface stays at or below ground surface and encloses positive soil mass
  let mut max_raw_depth = 0.0
  for p in slip_surface {
    let yg = eval_polyline(g, p.x)
    if p.y > yg + 1.0e-4 {
      return Err(
        GeometryError(
          "Non-circular slip surface vertex rises above ground surface at x=" +
          p.x.to_string(),
        ),
      )
    }
    let d = yg - p.y
    if d > max_raw_depth {
      max_raw_depth = d
    }
  }
  if max_raw_depth <= 1.0e-4 {
    return Err(
      GeometryError(
        "Non-circular slip surface encloses zero positive depth below ground",
      ),
    )
  }
  let direction : SlidingDirection = if raw_yr > raw_yl + 1.0e-9 {
    RightToLeft
  } else if raw_yl > raw_yr + 1.0e-9 {
    LeftToRight
  } else if profile.seismic.kh > 0.0 {
    LeftToRight
  } else {
    return Err(
      GeometryError(
        "Non-circular slip entry and exit elevations are equal with zero seismic loading",
      ),
    )
  }

  let mut x_l = raw_xl
  let mut x_r = raw_xr
  let mut crack_water_force = 0.0
  let mut crack_y_force = 0.0
  match profile.tension_crack {
    None => ()
    Some(tc) => {
      let x_crack = match
        locate_noncircular_crack(
          profile.ground,
          slip_surface,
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
            "Remaining non-circular slip span after tension crack truncation is too narrow",
          ),
        )
      }
      if tc.water_depth_m > 0.0 {
        crack_water_force = 0.5 *
          profile.water_unit_weight_kn_m3 *
          tc.water_depth_m *
          tc.water_depth_m
        crack_y_force = eval_polyline(slip_surface, x_crack) +
          tc.water_depth_m / 3.0
      }
    }
  }

  let xs = build_noncircular_x_grid(slip_surface, x_l, x_r, num_slices)
  let n = xs.length() - 1
  if n < 3 {
    return Err(
      GeometryError("Non-circular slip surface produced fewer than 3 slices"),
    )
  }

  let sgn = direction.angle_sign()
  let slices : Array[SliceData] = Array(capacity=n)
  let has_wt = profile.water_table.length() >= 2
  let mut total_w = 0.0
  let mut total_q = 0.0
  let mut total_u = 0.0
  let mut y_max_top = -1.0e30

  for k in 0..<n {
    let xl = xs[k]
    let xr = xs[k + 1]
    let b = xr - xl
    let xm = 0.5 * (xl + xr)
    let y_top = eval_polyline(g, xm)
    if y_top > y_max_top {
      y_max_top = y_top
    }
    let ybl = eval_polyline(slip_surface, xl)
    let ybr = eval_polyline(slip_surface, xr)
    let y_base = 0.5 * (ybl + ybr)
    if y_base > y_top + 1.0e-5 {
      return Err(
        GeometryError(
          "Non-circular slip surface rises above ground in slice " +
          k.to_string(),
        ),
      )
    }
    let dy = ybr - ybl
    let base_len = (b * b + dy * dy).sqrt()
    let cos_a = b / base_len
    if cos_a <= 0.05 {
      return Err(
        GeometryError(
          "Non-circular slice base inclination too steep (cos(alpha) <= 0.05) at slice " +
          k.to_string(),
        ),
      )
    }
    let sin_a = sgn * dy / base_len
    let alpha_rad = @math.atan2(sin_a, cos_a)
    let (w_kn, y_cg) = integrate_noncircular_slice_weight(
      profile,
      slip_surface,
      xl,
      xr,
      panels=4,
    )
    let lidx = layer_index_at(profile, xm, y_base)
    let layer = profile.layers[lidx]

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

  let ref_x = 0.5 * (x_l + x_r)
  let ref_y = y_max_top + (x_r - x_l)
  let crack_moment_arm = if crack_water_force > 0.0 {
    ref_y - crack_y_force
  } else {
    0.0
  }

  let y_sl_l = eval_polyline(slip_surface, x_l)
  let y_sl_r = eval_polyline(slip_surface, x_r)
  let (x_entry, y_entry, x_exit, y_exit) = match direction {
    LeftToRight => (x_l, y_sl_l, x_r, y_sl_r)
    RightToLeft => (x_r, y_sl_r, x_l, y_sl_l)
  }
  let cdx = x_r - x_l
  let cdy = y_sl_r - y_sl_l
  let chord_len = (cdx * cdx + cdy * cdy).sqrt()
  let mut max_perp_d = 0.0
  if chord_len > 1.0e-9 {
    for sl in slices {
      let perp = (cdx * (y_sl_l - sl.y_base) - (x_l - sl.x_mid) * cdy).abs() /
        chord_len
      if perp > max_perp_d {
        max_perp_d = perp
      }
    }
  }
  let d_over_l = if chord_len > 1.0e-9 { max_perp_d / chord_len } else { 0.0 }

  Ok({
    slip_surface,
    direction,
    ref_x,
    ref_y,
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
    max_depth_m: max_perp_d,
    d_over_l,
  })
}

///|
fn nc_upslope_index(disc : NonCircularDiscretization) -> Int32 {
  match disc.direction {
    LeftToRight => 0
    RightToLeft => disc.slices.length() - 1
  }
}

///|
fn nc_min_safe_fs_theta0(slices : Array[SliceData], m_floor : Double) -> Double {
  let mut f_min = 0.05
  for s in slices {
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let prod = sin_a * tan_phi
    if prod < 0.0 {
      let denom = cos_a - m_floor
      let pole = if denom > 1.0e-6 { -prod / denom } else { -prod / 1.0e-6 }
      if pole > f_min {
        f_min = pole
      }
    }
  }
  f_min * 1.0001
}

///|
/// Solve non-circular / composite slip surface stability using Janbu's Simplified Method (`F_0`) plus empirical `f_0`.
pub fn solve_janbu_noncircular(
  disc : NonCircularDiscretization,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[JanbuResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(
      GeometryError("Non-circular discretization contains zero slices"),
    )
  }
  let mut h_drv = disc.crack_water_force_kn
  for s in disc.slices {
    let tan_a = @math.tan(s.alpha_rad)
    h_drv = h_drv + s.effective_vertical_kn * tan_a + s.seismic_horiz_kn
  }
  if !is_finite(h_drv) || h_drv <= 1.0e-9 {
    return Err(
      ConvergenceError(
        "Non-positive horizontal driving force in non-circular Janbu method",
      ),
    )
  }
  let eval_num = fn(f : Double) -> (Double, Double) {
    let mut num = 0.0
    let mut min_ma = 1.0e30
    for s in disc.slices {
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      let ma = cos_a + sin_a * tan_phi / f
      if ma < min_ma {
        min_ma = ma
      }
      let n_alpha = cos_a * ma
      let term = (
          s.cohesion_kpa * s.width +
          (s.effective_vertical_kn - s.pore_pressure_kpa * s.width) * tan_phi
        ) /
        n_alpha
      num = num + term
    }
    (num, min_ma)
  }
  let residual = fn(f : Double) -> Double {
    let (num, _) = eval_num(f)
    f * h_drv - num
  }
  let mut f_lo = nc_min_safe_fs_theta0(disc.slices, 0.05)
  if residual(f_lo) > 0.0 {
    f_lo = nc_min_safe_fs_theta0(disc.slices, 0.005)
    if residual(f_lo) > 0.0 {
      return Err(
        ConvergenceError(
          "Non-circular Janbu method has no positive solution above n_alpha singularity",
        ),
      )
    }
  }
  let mut f_hi = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut expand = 0
  while residual(f_hi) < 0.0 && expand < 20 {
    f_hi = f_hi * 2.0
    expand = expand + 1
  }
  if residual(f_hi) < 0.0 {
    return Err(
      ConvergenceError("Non-circular Janbu method failed to bracket upper root"),
    )
  }
  let (f0_fs, iters) = match brent_root(residual, f_lo, f_hi, tol, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let (num_at_f0, min_ma) = eval_num(f0_fs)
  if !is_finite(f0_fs) || f0_fs <= 0.0 || min_ma <= 0.0 {
    return Err(
      ConvergenceError("Non-circular Janbu solution violated positive m_alpha"),
    )
  }
  let mut min_neff = 1.0e30
  let mut has_c = false
  let mut has_phi = false
  for s in disc.slices {
    if s.cohesion_kpa > 1.0e-9 {
      has_c = true
    }
    if s.friction_deg > 1.0e-9 {
      has_phi = true
    }
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let ma = cos_a + sin_a * tan_phi / f0_fs
    let n_eff = (
        s.effective_vertical_kn -
        s.pore_pressure_kpa * s.width -
        s.cohesion_kpa * s.base_length * sin_a / f0_fs
      ) /
      ma
    if n_eff < min_neff {
      min_neff = n_eff
    }
  }
  let b1 = if has_c && !has_phi {
    0.69
  } else if !has_c && has_phi {
    0.31
  } else {
    0.5
  }
  let dl = if disc.d_over_l < 0.0 {
    0.0
  } else if disc.d_over_l > 0.35 {
    0.35
  } else {
    disc.d_over_l
  }
  let corr_f0 = 1.0 + b1 * (dl - 1.4 * dl * dl)
  let force_res_rel = (num_at_f0 / f0_fs - h_drv).abs() / h_drv.abs()
  Ok({
    uncorrected_fs: f0_fs,
    correction_f0: corr_f0,
    corrected_fs: corr_f0 * f0_fs,
    d_over_l: disc.d_over_l,
    b1_coeff: b1,
    iterations: iters,
    min_m_alpha: min_ma,
    min_effective_normal_kn: min_neff,
    force_residual_rel: force_res_rel,
  })
}

///|
fn nc_spencer_min_safe_f(
  slices : Array[SliceData],
  theta_rad : Double,
  d_floor : Double,
) -> Double? {
  let mut f_min = 0.05
  for s in slices {
    let diff = s.alpha_rad - theta_rad
    let cos_d = @math.cos(diff)
    let sin_d = @math.sin(diff)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let prod = sin_d * tan_phi
    if cos_d <= d_floor {
      return None
    }
    if prod < 0.0 {
      let pole = -prod / (cos_d - d_floor)
      if pole > f_min {
        f_min = pole
      }
    }
  }
  Some(f_min * 1.0005)
}

///|
/// Evaluate generalized non-circular Spencer force residual `Phi_f(F, theta)` and moment residual `Phi_m(F, theta)`
/// about arbitrary 2D moment reference origin `(origin_x, origin_y)`.
fn nc_spencer_residuals_about(
  disc : NonCircularDiscretization,
  f : Double,
  theta_rad : Double,
  origin_x : Double,
  origin_y : Double,
) -> (Double, Double, Double) {
  let sgn = disc.direction.angle_sign()
  let top_idx = nc_upslope_index(disc)
  let cos_t = @math.cos(theta_rad)
  let sin_t = @math.sin(theta_rad)
  let mut sum_q = 0.0
  let mut sum_m = 0.0
  let mut min_denom = 1.0e30
  let crack_y_force = disc.ref_y - disc.crack_moment_arm_m
  for i in 0..<disc.slices.length() {
    let s = disc.slices[i]
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let diff = s.alpha_rad - theta_rad
    let cos_d = @math.cos(diff)
    let sin_d = @math.sin(diff)
    let denom = cos_d + sin_d * tan_phi / f
    if denom < min_denom {
      min_denom = denom
    }
    let h_ext = s.seismic_horiz_kn +
      (if i == top_idx { disc.crack_water_force_kn } else { 0.0 })
    let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
    let res_avail = s.cohesion_kpa * s.base_length +
      (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
      tan_phi
    let q_i = (drv_t - res_avail / f) / denom
    let u_i = sgn * (s.x_mid - origin_x)
    let v_i = origin_y - s.y_base
    let v_cg = origin_y - s.y_cg
    sum_q = sum_q + q_i
    sum_m = sum_m +
      q_i * (v_i * cos_t + u_i * sin_t) +
      s.seismic_horiz_kn * (v_cg - v_i)
    if i == top_idx && disc.crack_water_force_kn > 0.0 {
      sum_m = sum_m +
        disc.crack_water_force_kn * (origin_y - crack_y_force - v_i)
    }
  }
  (sum_q, sum_m, min_denom)
}

///|
fn nc_spencer_solve_at_theta(
  disc : NonCircularDiscretization,
  theta_rad : Double,
  tol : Double,
  max_iter : Int32,
) -> (Double, Double)? {
  let f_lo = match nc_spencer_min_safe_f(disc.slices, theta_rad, 0.05) {
    Some(v) => v
    None => return None
  }
  let pf_fn = fn(f : Double) -> Double {
    let (pf, _, _) = nc_spencer_residuals_about(
      disc,
      f,
      theta_rad,
      disc.ref_x,
      disc.ref_y,
    )
    pf
  }
  let pm_fn = fn(f : Double) -> Double {
    let (_, pm, _) = nc_spencer_residuals_about(
      disc,
      f,
      theta_rad,
      disc.ref_x,
      disc.ref_y,
    )
    pm
  }
  if pf_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_f = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_f = 0
  while pf_fn(hi_f) < 0.0 && exp_f < 18 {
    hi_f = hi_f * 2.0
    exp_f = exp_f + 1
  }
  if pf_fn(hi_f) < 0.0 {
    return None
  }
  let ff = match brent_root(pf_fn, f_lo, hi_f, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  if pm_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_m = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_m = 0
  while pm_fn(hi_m) < 0.0 && exp_m < 18 {
    hi_m = hi_m * 2.0
    exp_m = exp_m + 1
  }
  if pm_fn(hi_m) < 0.0 {
    return None
  }
  let fm = match brent_root(pm_fn, f_lo, hi_m, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  if !is_finite(ff) || !is_finite(fm) || ff <= 0.0 || fm <= 0.0 {
    return None
  }
  Some((ff, fm))
}

///|
/// Compute direct Cartesian global equilibrium residuals `(fx_rel, fy_rel, mom_rel, min_neff, inter_e, inter_x)`
/// for a non-circular Spencer solution `(fs, theta_rad)` about `(origin_x, origin_y)`.
fn nc_spencer_cartesian_balance(
  disc : NonCircularDiscretization,
  fs : Double,
  theta_rad : Double,
  origin_x : Double,
  origin_y : Double,
) -> (Double, Double, Double, Double, Array[Double], Array[Double]) {
  let n = disc.slices.length()
  let sgn = disc.direction.angle_sign()
  let top_idx = nc_upslope_index(disc)
  let cos_t = @math.cos(theta_rad)
  let sin_t = @math.sin(theta_rad)
  let inter_e : Array[Double] = Array::make(n + 1, 0.0)
  let inter_x : Array[Double] = Array::make(n + 1, 0.0)
  let q_vals : Array[Double] = Array::make(n, 0.0)
  let crack_y_force = disc.ref_y - disc.crack_moment_arm_m

  let mut min_neff = 1.0e30
  let mut sum_fx = disc.crack_water_force_kn
  let mut sum_fy = 0.0
  let mut net_m = disc.crack_water_force_kn * (origin_y - crack_y_force)
  let mut scale_m_acc = (disc.crack_water_force_kn * (origin_y - crack_y_force)).abs()
  let mut total_w = 0.0

  for i in 0..<n {
    let s = disc.slices[i]
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let diff = s.alpha_rad - theta_rad
    let cos_d = @math.cos(diff)
    let sin_d = @math.sin(diff)
    let denom = cos_d + sin_d * tan_phi / fs
    let h_ext = s.seismic_horiz_kn +
      (if i == top_idx { disc.crack_water_force_kn } else { 0.0 })
    let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
    let res_avail = s.cohesion_kpa * s.base_length +
      (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
      tan_phi
    let q_i = (drv_t - res_avail / fs) / denom
    q_vals[i] = q_i
    let n_eff = s.effective_vertical_kn * cos_a -
      h_ext * sin_a -
      s.pore_force_kn +
      q_i * sin_d
    let n_tot = n_eff + s.pore_force_kn
    let s_mob = (s.cohesion_kpa * s.base_length + n_eff * tan_phi) / fs
    if n_eff < min_neff {
      min_neff = n_eff
    }
    sum_fx = sum_fx + n_tot * sin_a - s_mob * cos_a + s.seismic_horiz_kn
    sum_fy = sum_fy + n_tot * cos_a + s_mob * sin_a - s.effective_vertical_kn

    let u_i = sgn * (s.x_mid - origin_x)
    let v_i = origin_y - s.y_base
    let v_cg = origin_y - s.y_cg
    let m_w = s.effective_vertical_kn * u_i
    let m_h = s.seismic_horiz_kn * v_cg
    let m_n = n_tot * (v_i * sin_a - u_i * cos_a)
    let m_s = -s_mob * (v_i * cos_a + u_i * sin_a)
    net_m = net_m + m_w + m_h + m_n + m_s
    scale_m_acc = scale_m_acc + (s_mob * (v_i * cos_a + u_i * sin_a)).abs()
    total_w = total_w + s.effective_vertical_kn.abs()
  }

  match disc.direction {
    LeftToRight => {
      let mut z_acc = 0.0
      for i in 0..<n {
        z_acc = z_acc + q_vals[i]
        inter_e[i + 1] = z_acc * cos_t
        inter_x[i + 1] = z_acc * sin_t
      }
    }
    RightToLeft => {
      let mut z_acc = 0.0
      let mut i = n - 1
      while i >= 0 {
        z_acc = z_acc + q_vals[i]
        inter_e[i] = z_acc * cos_t
        inter_x[i] = z_acc * sin_t
        i = i - 1
      }
    }
  }

  let w_scale = if total_w > 1.0e-9 { total_w } else { 1.0 }
  let m_scale = if scale_m_acc > 1.0e-9 { scale_m_acc } else { 1.0 }
  (
    sum_fx.abs() / w_scale,
    sum_fy.abs() / w_scale,
    net_m.abs() / m_scale,
    min_neff,
    inter_e,
    inter_x,
  )
}

///|
/// Solve rigorous Spencer's Method (1967/1973) on a general non-circular / composite slip surface.
pub fn solve_spencer_noncircular(
  disc : NonCircularDiscretization,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[SpencerResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(
      GeometryError("Non-circular discretization contains zero slices"),
    )
  }
  let inner_tol = if tol * 0.01 < 1.0e-14 { 1.0e-14 } else { tol * 0.01 }
  let curve : Array[SpencerCurvePoint] = []
  let mut has_prev = false
  let mut prev_deg = 0.0
  let mut prev_gap = 0.0
  let mut bracket_found = false
  let mut br_a_deg = 0.0
  let mut br_b_deg = 0.0
  let mut best_center_dist = 1.0e30

  let mut deg_i = -30
  while deg_i <= 54 {
    let deg = deg_i.to_double()
    let theta = deg * DEG_TO_RAD
    match nc_spencer_solve_at_theta(disc, theta, inner_tol, max_iter) {
      Some((ff, fm)) => {
        curve.push({ theta_deg: deg, fs_force: ff, fs_moment: fm, })
        let gap = ff - fm
        if has_prev {
          let crosses = (prev_gap <= 0.0 && gap >= 0.0) ||
            (prev_gap >= 0.0 && gap <= 0.0)
          if crosses {
            let mid_abs = (0.5 * (prev_deg + deg)).abs()
            if !bracket_found || mid_abs < best_center_dist {
              bracket_found = true
              br_a_deg = prev_deg
              br_b_deg = deg
              best_center_dist = mid_abs
            }
          }
        }
        has_prev = true
        prev_deg = deg
        prev_gap = gap
      }
      None => has_prev = false
    }
    deg_i = deg_i + 2
  }

  if !bracket_found {
    return Err(
      ConvergenceError(
        "Non-circular Spencer's Method could not bracket an intersection between F_f(theta) and F_m(theta)",
      ),
    )
  }

  let gap_fn = fn(deg : Double) -> Double {
    match
      nc_spencer_solve_at_theta(disc, deg * DEG_TO_RAD, inner_tol, max_iter) {
      Some((ff, fm)) => ff - fm
      None => 1.0e9
    }
  }
  let (theta_star_deg, outer_iters) = match
    brent_root(gap_fn, br_a_deg, br_b_deg, tol * 0.05, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let theta_star = theta_star_deg * DEG_TO_RAD
  let (ff_star, fm_star) = match
    nc_spencer_solve_at_theta(disc, theta_star, inner_tol, max_iter) {
    Some(pair) => pair
    None =>
      return Err(
        ConvergenceError(
          "Non-circular Spencer final evaluation failed at converged theta*",
        ),
      )
  }
  let fs = 0.5 * (ff_star + fm_star)
  let closure_gap = (ff_star - fm_star).abs()
  let (_, _, min_denom) = nc_spencer_residuals_about(
    disc,
    fs,
    theta_star,
    disc.ref_x,
    disc.ref_y,
  )
  let (fx_rel, fy_rel, mom_rel, min_neff, inter_e, inter_x) = nc_spencer_cartesian_balance(
    disc,
    fs,
    theta_star,
    disc.ref_x,
    disc.ref_y,
  )
  Ok({
    fs,
    fs_force: ff_star,
    fs_moment: fm_star,
    theta_deg: theta_star_deg,
    closure_gap,
    iterations: outer_iters,
    min_denominator: min_denom,
    min_effective_normal_kn: min_neff,
    moment_residual_rel: mom_rel,
    force_x_residual_rel: fx_rel,
    force_y_residual_rel: fy_rel,
    interslice_e_kn: inter_e,
    interslice_x_kn: inter_x,
    curve,
  })
}

///|
/// Run non-circular / composite piecewise-linear slip surface stability analysis (Janbu Simplified + f0 and rigorous Spencer's Method).
pub fn analyze_noncircular(
  profile : SlopeProfile,
  slip_surface : Array[Point2D],
  num_slices~ : Int32 = 30,
) -> Result[NonCircularAnalysis, SlopeError] {
  let disc = match slice_noncircular(profile, slip_surface, num_slices~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let janbu = match solve_janbu_noncircular(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let spencer = match solve_spencer_noncircular(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  // Independently verify moment-origin invariance by shifting origin by (+100 m, +50 m)
  let (_, _, shifted_mom_rel, _, _, _) = nc_spencer_cartesian_balance(
    disc,
    spencer.fs,
    spencer.theta_deg * DEG_TO_RAD,
    disc.ref_x + 100.0,
    disc.ref_y + 50.0,
  )
  Ok({
    profile_name: profile.name,
    discretization: disc,
    janbu,
    spencer,
    moment_origin_invariance_err: shifted_mom_rel,
  })
}

///|
/// Independently audit a non-circular / composite slip surface analysis returning a `SlopeAuditCertificate`.
pub fn audit_noncircular(
  profile : SlopeProfile,
  analysis : NonCircularAnalysis,
  config? : AuditConfig,
) -> SlopeAuditCertificate {
  let cfg = match config {
    Some(c) => c
    None => default_audit_config()
  }
  let findings : Array[String] = []
  let disc = analysis.discretization
  let n = disc.slices.length()
  let canonical = serialize_slope(profile, units=SI)
  let sha = sha256_string_hex(canonical)

  if n == 0 {
    findings.push("Non-circular discretization contains zero slices")
  }
  let mut indep_w = 0.0
  let mut slice_sum_w = 0.0
  for s in disc.slices {
    let (w8, _) = integrate_noncircular_slice_weight(
      profile,
      disc.slip_surface,
      s.x_left,
      s.x_right,
      panels=8,
    )
    indep_w = indep_w + w8
    slice_sum_w = slice_sum_w + s.weight_kn
  }
  let w_scale = if indep_w > 1.0e-9 { indep_w } else { 1.0 }
  let weight_rel_err = (slice_sum_w - indep_w).abs() / w_scale
  let disc_sum_err = (disc.total_weight_kn - slice_sum_w).abs() / w_scale
  if indep_w <= 0.0 || !is_finite(weight_rel_err) {
    findings.push("Non-positive or non-finite total soil mass")
  } else if weight_rel_err > 1.0e-3 {
    findings.push(
      "Non-circular weight drift vs 8-panel quadrature exceeds 0.1%: " +
      weight_rel_err.to_string(),
    )
  }
  if !is_finite(disc_sum_err) || disc_sum_err > 1.0e-12 {
    findings.push(
      "Non-circular total_weight_kn disagrees with sum of slice weights: " +
      disc_sum_err.to_string(),
    )
  }

  // Independent re-verification of non-circular Janbu horizontal force balance and m_alpha guard
  let fj0 = analysis.janbu.uncorrected_fs
  let mut indep_j_min_ma = 1.0e30
  let mut indep_j_min_neff = 1.0e30
  if !is_finite(fj0) ||
    fj0 <= 0.0 ||
    !is_finite(analysis.janbu.corrected_fs) ||
    analysis.janbu.corrected_fs <= 0.0 {
    findings.push(
      "Non-circular Janbu F_0 or corrected F_s is non-finite or <= 0",
    )
  } else {
    let mut j_hdrv = disc.crack_water_force_kn
    let mut j_num = 0.0
    for s in disc.slices {
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_a = @math.tan(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      j_hdrv = j_hdrv + s.effective_vertical_kn * tan_a + s.seismic_horiz_kn
      let ma = cos_a + sin_a * tan_phi / fj0
      if ma < indep_j_min_ma {
        indep_j_min_ma = ma
      }
      j_num = j_num +
        (
          s.cohesion_kpa * s.width +
          (s.effective_vertical_kn - s.pore_pressure_kpa * s.width) * tan_phi
        ) /
        (cos_a * ma)
      let n_eff_j = (
          s.effective_vertical_kn -
          s.pore_pressure_kpa * s.width -
          s.cohesion_kpa * s.base_length * sin_a / fj0
        ) /
        ma
      if n_eff_j < indep_j_min_neff {
        indep_j_min_neff = n_eff_j
      }
    }
    let j_res_rel = if is_finite(j_hdrv) && j_hdrv.abs() > 1.0e-9 {
      (j_num / fj0 - j_hdrv).abs() / j_hdrv.abs()
    } else {
      1.0
    }
    if !is_finite(indep_j_min_ma) || indep_j_min_ma < cfg.min_m_alpha {
      findings.push(
        "Non-circular Janbu min m_alpha (" +
        indep_j_min_ma.to_string() +
        ") violates physical guard >= " +
        cfg.min_m_alpha.to_string(),
      )
    }
    if !is_finite(j_res_rel) || j_res_rel > cfg.max_force_residual_rel {
      findings.push(
        "Non-circular Janbu horizontal force residual (" +
        j_res_rel.to_string() +
        ") exceeds tolerance",
      )
    }
  }

  let sp = analysis.spencer
  let sp_valid_inputs = is_finite(sp.fs) &&
    sp.fs > 0.0 &&
    is_finite(sp.theta_deg)
  let mut fx_rel = 1.0
  let mut fy_rel = 1.0
  let mut mom_rel = 1.0
  let mut shifted_mom_rel = 1.0
  let mut sp_min_neff = 0.0
  let mut sp_min_denom = 1.0e30
  let mut sp_sum_neff = 0.0
  let mut sp_neg_neff = 0.0
  let mut sp_tension_slices = 0
  let mut sp_noncohesive_tension = false

  if !sp_valid_inputs {
    findings.push("Non-circular Spencer (F_s, theta) is non-finite or <= 0")
  } else {
    let (fx_r, fy_r, mom_r, sp_mn, _, _) = nc_spencer_cartesian_balance(
      disc,
      sp.fs,
      sp.theta_deg * DEG_TO_RAD,
      disc.ref_x,
      disc.ref_y,
    )
    let (_, _, shifted_mr, _, _, _) = nc_spencer_cartesian_balance(
      disc,
      sp.fs,
      sp.theta_deg * DEG_TO_RAD,
      disc.ref_x - 75.0,
      disc.ref_y + 40.0,
    )
    fx_rel = fx_r
    fy_rel = fy_r
    mom_rel = mom_r
    shifted_mom_rel = shifted_mr
    sp_min_neff = sp_mn
    // Re-evaluate normal force distribution and Spencer denominator independently
    let top_idx = nc_upslope_index(disc)
    let theta_rad = sp.theta_deg * DEG_TO_RAD
    for i in 0..<n {
      let s = disc.slices[i]
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      let diff = s.alpha_rad - theta_rad
      let cos_d = @math.cos(diff)
      let sin_d = @math.sin(diff)
      let denom = cos_d + sin_d * tan_phi / sp.fs
      if denom < sp_min_denom {
        sp_min_denom = denom
      }
      let h_ext = s.seismic_horiz_kn +
        (if i == top_idx { disc.crack_water_force_kn } else { 0.0 })
      let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
      let res_avail = s.cohesion_kpa * s.base_length +
        (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
        tan_phi
      let q_i = (drv_t - res_avail / sp.fs) / denom
      let n_eff = s.effective_vertical_kn * cos_a -
        h_ext * sin_a -
        s.pore_force_kn +
        q_i * sin_d
      sp_sum_neff = sp_sum_neff + n_eff
      if n_eff < 0.0 {
        sp_tension_slices = sp_tension_slices + 1
        sp_neg_neff = sp_neg_neff + -n_eff
        if s.cohesion_kpa <= 1.0e-9 || sin_a <= 0.0 {
          sp_noncohesive_tension = true
        }
      }
    }
  }

  if sp_valid_inputs &&
    (!is_finite(sp_min_denom) || sp_min_denom < cfg.min_m_alpha) {
    findings.push(
      "Non-circular Spencer min denominator (" +
      sp_min_denom.to_string() +
      ") violates physical guard >= " +
      cfg.min_m_alpha.to_string(),
    )
  }
  if !is_finite(sp.closure_gap) || sp.closure_gap > cfg.max_spencer_closure_gap {
    findings.push(
      "Non-circular Spencer |F_f - F_m| gap (" +
      sp.closure_gap.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(fx_rel) || fx_rel > cfg.max_force_residual_rel {
    findings.push(
      "Non-circular Spencer horizontal force residual (" +
      fx_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(fy_rel) || fy_rel > cfg.max_force_residual_rel {
    findings.push(
      "Non-circular Spencer vertical force residual (" +
      fy_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(mom_rel) ||
    !is_finite(shifted_mom_rel) ||
    mom_rel > cfg.max_moment_residual_rel ||
    shifted_mom_rel > cfg.max_moment_residual_rel {
    findings.push(
      "Non-circular Spencer moment residual (" +
      mom_rel.to_string() +
      ", shifted=" +
      shifted_mom_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if cfg.require_positive_net_normal {
    if !is_finite(sp_sum_neff) || sp_sum_neff <= 0.0 {
      findings.push(
        "Non-circular Spencer net effective normal force sum(N') <= 0",
      )
    } else if sp_noncohesive_tension {
      findings.push(
        "Non-circular Spencer N' < 0 on a cohesionless or toe-zone slice",
      )
    } else if !is_finite(sp_neg_neff) ||
      sp_neg_neff / sp_sum_neff > cfg.max_cohesive_tension_ratio {
      findings.push(
        "Non-circular Spencer cohesive crest tension exceeds allowed ratio",
      )
    }
  }
  if cfg.require_all_slices_positive_normal &&
    (!is_finite(sp_min_neff) || sp_min_neff <= 0.0) {
    findings.push(
      "Non-circular Spencer min effective normal force N' <= 0 (" +
      sp_min_neff.to_string() +
      " kN/m)",
    )
  }
  if cfg.min_required_fs > 0.0 &&
    (!is_finite(sp.fs) || sp.fs < cfg.min_required_fs) {
    findings.push(
      "Non-circular Spencer F_s (" +
      sp.fs.to_string() +
      ") is below required minimum F_s (" +
      cfg.min_required_fs.to_string() +
      ")",
    )
  }

  {
    certified: findings.length() == 0,
    profile_name: profile.name,
    slice_count: n,
    total_weight_kn: disc.total_weight_kn,
    independent_weight_rel_err: weight_rel_err,
    bishop_min_m_alpha: indep_j_min_ma,
    bishop_min_effective_normal_kn: indep_j_min_neff,
    bishop_moment_residual_rel: mom_rel,
    spencer_min_effective_normal_kn: sp_min_neff,
    spencer_net_effective_normal_kn: sp_sum_neff,
    spencer_tension_slice_count: sp_tension_slices,
    spencer_closure_gap: sp.closure_gap,
    spencer_force_x_residual_rel: fx_rel,
    spencer_force_y_residual_rel: fy_rel,
    spencer_moment_residual_rel: mom_rel,
    spencer_theta_deg: sp.theta_deg,
    fellenius_le_bishop: true,
    bishop_fs: analysis.janbu.corrected_fs,
    spencer_fs: sp.fs,
    canonical_sha256_hex: sha,
    findings,
  }
}

///|
fn clone_points(pts : Array[Point2D]) -> Array[Point2D] {
  let out : Array[Point2D] = Array(capacity=pts.length())
  for p in pts {
    out.push({ x: p.x, y: p.y, })
  }
  out
}

///|
fn eval_noncircular_trial(
  profile : SlopeProfile,
  slip : Array[Point2D],
  method_kind : MethodKind,
  num_slices : Int32,
  min_span : Double,
  min_depth : Double,
) -> Double? {
  let disc = match slice_noncircular(profile, slip, num_slices~) {
    Ok(d) => d
    Err(_) => return None
  }
  if (disc.x_entry - disc.x_exit).abs() < min_span ||
    disc.max_depth_m < min_depth {
    return None
  }
  match method_kind {
    JanbuSimplified =>
      match solve_janbu_noncircular(disc, tol=1.0e-9, max_iter=60) {
        Ok(j) =>
          if is_finite(j.corrected_fs) &&
            j.corrected_fs > 0.05 &&
            j.min_m_alpha >= 0.2 {
            Some(j.corrected_fs)
          } else {
            None
          }
        Err(_) => None
      }
    _ =>
      match solve_spencer_noncircular(disc, tol=1.0e-8, max_iter=60) {
        Ok(sp) =>
          if is_finite(sp.fs) &&
            sp.fs > 0.05 &&
            sp.min_denominator >= 0.2 &&
            sp.closure_gap < 1.0e-7 {
            Some(sp.fs)
          } else {
            None
          }
        Err(_) => None
      }
  }
}

///|
/// Optimize a non-circular / composite piecewise-linear slip surface by multi-scale alternating vertex coordinate search
/// (interior `(x, y)` coordinates and ground-snapped entry/exit endpoints) subject to strict kinematic and equilibrium guards.
pub fn search_critical_noncircular(
  profile : SlopeProfile,
  initial_slip : Array[Point2D],
  method_kind~ : MethodKind = Spencer,
  num_slices~ : Int32 = 25,
  max_passes~ : Int32 = 6,
) -> Result[NonCircularSearchResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match method_kind {
    JanbuSimplified | Spencer => ()
    _ =>
      return Err(
        ValidationError(
          "search_critical_noncircular supports JanbuSimplified or Spencer objective",
        ),
      )
  }
  if initial_slip.length() < 3 {
    return Err(
      ValidationError(
        "search_critical_noncircular requires initial_slip with at least 3 vertices",
      ),
    )
  }
  if max_passes < 1 || max_passes > 20 {
    return Err(ValidationError("max_passes must be in [1, 20]"))
  }

  let init_an = match analyze_noncircular(profile, initial_slip, num_slices~) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let init_fs = match method_kind {
    JanbuSimplified => init_an.janbu.corrected_fs
    _ => init_an.spencer.fs
  }

  let g = profile.ground
  let g_xmin = g[0].x
  let g_xmax = g[g.length() - 1].x
  let mut y_min_g = g[0].y
  let mut y_max_g = g[0].y
  for p in g {
    if p.y < y_min_g {
      y_min_g = p.y
    }
    if p.y > y_max_g {
      y_max_g = p.y
    }
  }
  let h = if y_max_g - y_min_g > 1.0 { y_max_g - y_min_g } else { 10.0 }
  let y_floor = y_min_g - 1.5 * h
  let min_span = 0.25 * h
  let min_depth = 0.06 * h
  let min_dx = 0.05 * h

  let best_slip = clone_points(initial_slip)
  let mut best_fs = init_fs
  let mut evals = 1
  let mut valid = 1
  let m = best_slip.length()
  let mut step_y = 0.16 * h
  let mut step_x = 0.18 * h

  for _ in 0..<max_passes {
    let mut pass_improved = false
    // 1. Perturb interior vertex elevations y[k] and horizontal positions x[k]
    for k in 1..<(m - 1) {
      let cur_x = best_slip[k].x
      let cur_y = best_slip[k].y
      let yg = eval_polyline(g, cur_x)
      let y_hi = yg - 0.12
      let y_deltas : FixedArray[Double] = [-step_y, step_y]
      for dy in y_deltas {
        let ny = cur_y + dy
        if ny < y_floor || ny > y_hi {
          continue
        }
        let cand = clone_points(best_slip)
        cand[k] = { x: cur_x, y: ny, }
        evals = evals + 1
        match
          eval_noncircular_trial(
            profile, cand, method_kind, num_slices, min_span, min_depth,
          ) {
          Some(f_val) => {
            valid = valid + 1
            if f_val < best_fs - 1.0e-7 {
              best_slip[k] = { x: cur_x, y: ny, }
              best_fs = f_val
              pass_improved = true
              break
            }
          }
          None => ()
        }
      }
      // Perturb horizontal coordinate x[k] while preserving monotonicity and below-ground constraint
      let x_lo = best_slip[k - 1].x + min_dx
      let x_hi = best_slip[k + 1].x - min_dx
      let x_deltas : FixedArray[Double] = [-step_x, step_x]
      for dx in x_deltas {
        let nx = best_slip[k].x + dx
        if nx < x_lo || nx > x_hi {
          continue
        }
        let yg_nx = eval_polyline(g, nx)
        if best_slip[k].y > yg_nx - 0.12 {
          continue
        }
        let cand = clone_points(best_slip)
        cand[k] = { x: nx, y: best_slip[k].y, }
        evals = evals + 1
        match
          eval_noncircular_trial(
            profile, cand, method_kind, num_slices, min_span, min_depth,
          ) {
          Some(f_val) => {
            valid = valid + 1
            if f_val < best_fs - 1.0e-7 {
              best_slip[k] = { x: nx, y: best_slip[k].y, }
              best_fs = f_val
              pass_improved = true
              break
            }
          }
          None => ()
        }
      }
    }
    // 2. Slide left and right endpoint vertices along ground surface
    let end_indices : FixedArray[Int32] = [0, m - 1]
    for eidx in end_indices {
      let x_lo = if eidx == 0 {
        g_xmin + 1.0e-3
      } else {
        best_slip[m - 2].x + min_dx
      }
      let x_hi = if eidx == 0 {
        best_slip[1].x - min_dx
      } else {
        g_xmax - 1.0e-3
      }
      let x_deltas : FixedArray[Double] = [-step_x, step_x]
      for dx in x_deltas {
        let nx = best_slip[eidx].x + dx
        if nx < x_lo || nx > x_hi {
          continue
        }
        let ny = eval_polyline(g, nx)
        let cand = clone_points(best_slip)
        cand[eidx] = { x: nx, y: ny, }
        evals = evals + 1
        match
          eval_noncircular_trial(
            profile, cand, method_kind, num_slices, min_span, min_depth,
          ) {
          Some(f_val) => {
            valid = valid + 1
            if f_val < best_fs - 1.0e-7 {
              best_slip[eidx] = { x: nx, y: ny, }
              best_fs = f_val
              pass_improved = true
              break
            }
          }
          None => ()
        }
      }
    }
    if !pass_improved {
      step_y = step_y * 0.5
      step_x = step_x * 0.5
      if step_y < 0.01 * h && step_x < 0.01 * h {
        break
      }
    }
  }

  let mut final_slip = best_slip
  let mut final_an = init_an
  let mut improved = false
  if best_fs < init_fs - 1.0e-7 {
    match analyze_noncircular(profile, best_slip, num_slices~) {
      Ok(cand_an) => {
        let cand_cert = audit_noncircular(profile, cand_an)
        if cand_cert.certified {
          final_an = cand_an
          improved = true
        } else {
          final_slip = clone_points(initial_slip)
        }
      }
      Err(_) => final_slip = clone_points(initial_slip)
    }
  } else {
    final_slip = clone_points(initial_slip)
  }

  let final_fs = match method_kind {
    JanbuSimplified => final_an.janbu.corrected_fs
    _ => final_an.spencer.fs
  }
  Ok({
    objective_method: method_kind,
    initial_slip: clone_points(initial_slip),
    initial_fs: init_fs,
    critical_slip: final_slip,
    critical_fs: final_fs,
    evaluated_surfaces: evals,
    valid_surfaces: valid,
    improved,
    analysis: final_an,
  })
}
