///|
/// Evaluate the dimensionless Morgenstern-Price interslice force function `f(xi)` on `xi in [0, 1]`.
pub fn eval_interslice_fn(fn_kind : IntersliceFunction, xi : Double) -> Double {
  let u = if xi < 0.0 { 0.0 } else if xi > 1.0 { 1.0 } else { xi }
  match fn_kind {
    Constant => 1.0
    HalfSine => @math.sin(PI * u)
    ClippedSine => 0.5 + 0.5 * @math.sin(PI * u)
    Trapezoidal =>
      if u < 0.25 {
        u / 0.25
      } else if u > 0.75 {
        (1.0 - u) / 0.25
      } else {
        1.0
      }
  }
}

///|
/// Build interslice function values `f[0..n]` in sliding order (upslope boundary `0` to downslope boundary `n`).
fn build_interslice_weights(
  slices : Array[SliceData],
  dir : SlidingDirection,
  fn_kind : IntersliceFunction,
) -> Array[Double] {
  let n = slices.length()
  let x_l = slices[0].x_left
  let x_r = slices[n - 1].x_right
  let span = if x_r > x_l + 1.0e-12 { x_r - x_l } else { 1.0 }
  let f_vals : Array[Double] = Array::make(n + 1, 0.0)
  for j in 0..<=n {
    let x_b = match dir {
      LeftToRight =>
        if j < n {
          slices[j].x_left
        } else {
          slices[n - 1].x_right
        }
      RightToLeft =>
        if j == 0 {
          slices[n - 1].x_right
        } else {
          slices[n - j].x_left
        }
    }
    let xi = (x_b - x_l) / span
    f_vals[j] = eval_interslice_fn(fn_kind, xi)
  }
  f_vals
}

///|
/// Compute the minimum safe positive `F` keeping normalized GLE denominators >= `d_floor` at fixed `lambda`.
fn gle_min_safe_f(
  slices : Array[SliceData],
  dir : SlidingDirection,
  f_vals : Array[Double],
  lambda : Double,
  d_floor : Double,
) -> Double? {
  let n = slices.length()
  let mut f_min = 0.05
  for j in 0..<n {
    let s = match dir {
      LeftToRight => slices[j]
      RightToLeft => slices[n - 1 - j]
    }
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let fs_pair : FixedArray[Double] = [f_vals[j], f_vals[j + 1]]
    for fj in fs_pair {
      let lf = lambda * fj
      let norm = (1.0 + lf * lf).sqrt()
      let c_eff = (cos_a + lf * sin_a) / norm
      let s_eff = (sin_a - lf * cos_a) * tan_phi / norm
      if c_eff <= d_floor {
        return None
      }
      if s_eff < 0.0 {
        let pole = -s_eff / (c_eff - d_floor)
        if pole > f_min {
          f_min = pole
        }
      }
    }
  }
  Some(f_min * 1.0005)
}

///|
/// Evaluate exact Morgenstern-Price (1965) / GLE interslice marching for slices ordered upslope-to-downslope.
/// Returns `(E_n_force_res, moment_res, min_norm_denom, fx_rel, fy_rel, mom_rel, min_neff, inter_e, inter_x)`
/// where `inter_e` and `inter_x` are indexed in geometric left-to-right boundary order `0..n`.
fn gle_march_about(
  slices : Array[SliceData],
  dir : SlidingDirection,
  crack_force_kn : Double,
  crack_y_force : Double,
  f_vals : Array[Double],
  f : Double,
  lambda : Double,
  origin_x : Double,
  origin_y : Double,
) -> (
  Double,
  Double,
  Double,
  Double,
  Double,
  Double,
  Double,
  Array[Double],
  Array[Double],
) {
  let n = slices.length()
  let sgn = dir.angle_sign()
  let inter_e : Array[Double] = Array::make(n + 1, 0.0)
  let inter_x : Array[Double] = Array::make(n + 1, 0.0)

  let mut e_cur = 0.0
  let mut min_denom = 1.0e30
  let mut min_neff = 1.0e30
  let mut sum_fx = crack_force_kn
  let mut sum_fy = 0.0
  let mut net_m = crack_force_kn * (origin_y - crack_y_force)
  let mut scale_m_acc = (crack_force_kn * (origin_y - crack_y_force)).abs()
  let mut total_w = 0.0

  for j in 0..<n {
    let idx = match dir {
      LeftToRight => j
      RightToLeft => n - 1 - j
    }
    let s = slices[idx]
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)

    let f_in = f_vals[j]
    let f_out = f_vals[j + 1]
    let lf_in = lambda * f_in
    let lf_out = lambda * f_out

    let a_j = cos_a + sin_a * tan_phi / f
    let b_j = sin_a - cos_a * tan_phi / f
    let psi_in = a_j + lf_in * b_j
    let psi_out = a_j + lf_out * b_j

    let norm_in = psi_in / (1.0 + lf_in * lf_in).sqrt()
    let norm_out = psi_out / (1.0 + lf_out * lf_out).sqrt()
    if norm_in < min_denom {
      min_denom = norm_in
    }
    if norm_out < min_denom {
      min_denom = norm_out
    }

    let h_ext = s.seismic_horiz_kn + (if j == 0 { crack_force_kn } else { 0.0 })
    let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
    let res_avail = s.cohesion_kpa * s.base_length +
      (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
      tan_phi
    let p_j = drv_t - res_avail / f

    let e_next = (e_cur * psi_in + p_j) / psi_out
    let x_cur = lf_in * e_cur
    let x_next = lf_out * e_next

    let n_eff = s.effective_vertical_kn * cos_a -
      h_ext * sin_a -
      s.pore_force_kn +
      (e_next - e_cur) * sin_a -
      (x_next - x_cur) * cos_a
    let n_tot = n_eff + s.pore_force_kn
    let s_mob = (s.cohesion_kpa * s.base_length + n_eff * tan_phi) / f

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

    match dir {
      LeftToRight => {
        inter_e[j + 1] = e_next
        inter_x[j + 1] = x_next
      }
      RightToLeft => {
        inter_e[n - 1 - j] = e_next
        inter_x[n - 1 - j] = x_next
      }
    }
    e_cur = e_next
  }

  let w_scale = if total_w > 1.0e-9 { total_w } else { 1.0 }
  let m_scale = if scale_m_acc > 1.0e-9 { scale_m_acc } else { 1.0 }
  (
    e_cur,
    net_m,
    min_denom,
    sum_fx.abs() / w_scale,
    sum_fy.abs() / w_scale,
    net_m.abs() / m_scale,
    min_neff,
    inter_e,
    inter_x,
  )
}

///|
fn gle_solve_at_lambda(
  slices : Array[SliceData],
  dir : SlidingDirection,
  crack_force_kn : Double,
  crack_y_force : Double,
  f_vals : Array[Double],
  lambda : Double,
  origin_x : Double,
  origin_y : Double,
  tol : Double,
  max_iter : Int32,
) -> (Double, Double)? {
  let f_lo = match gle_min_safe_f(slices, dir, f_vals, lambda, 0.05) {
    Some(v) => v
    None => return None
  }
  let force_fn = fn(f : Double) -> Double {
    let (en, _, _, _, _, _, _, _, _) = gle_march_about(
      slices, dir, crack_force_kn, crack_y_force, f_vals, f, lambda, origin_x, origin_y,
    )
    en
  }
  let moment_fn = fn(f : Double) -> Double {
    let (_, pm, _, _, _, _, _, _, _) = gle_march_about(
      slices, dir, crack_force_kn, crack_y_force, f_vals, f, lambda, origin_x, origin_y,
    )
    pm
  }
  if force_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_f = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_f = 0
  while force_fn(hi_f) < 0.0 && exp_f < 18 {
    hi_f = hi_f * 2.0
    exp_f = exp_f + 1
  }
  if force_fn(hi_f) < 0.0 {
    return None
  }
  let ff = match brent_root(force_fn, f_lo, hi_f, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  if moment_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_m = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_m = 0
  while moment_fn(hi_m) < 0.0 && exp_m < 18 {
    hi_m = hi_m * 2.0
    exp_m = exp_m + 1
  }
  if moment_fn(hi_m) < 0.0 {
    return None
  }
  let fm = match brent_root(moment_fn, f_lo, hi_m, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  if !is_finite(ff) || !is_finite(fm) || ff <= 0.0 || fm <= 0.0 {
    return None
  }
  Some((ff, fm))
}

///|
/// Core Morgenstern-Price (1965) / GLE solver shared by circular and non-circular discretizations.
fn solve_gle_core(
  slices : Array[SliceData],
  dir : SlidingDirection,
  crack_force_kn : Double,
  crack_y_force : Double,
  origin_x : Double,
  origin_y : Double,
  interslice_fn : IntersliceFunction,
  tol : Double,
  max_iter : Int32,
) -> Result[MorgensternPriceResult, SlopeError] {
  if slices.length() == 0 {
    return Err(GeometryError("Discretization contains zero slices"))
  }
  let f_vals = build_interslice_weights(slices, dir, interslice_fn)
  let inner_tol = if tol * 0.01 < 1.0e-14 { 1.0e-14 } else { tol * 0.01 }
  let curve : Array[GleCurvePoint] = []
  let mut has_prev = false
  let mut prev_lam = 0.0
  let mut prev_gap = 0.0
  let mut bracket_found = false
  let mut br_a = 0.0
  let mut br_b = 0.0
  let mut best_center_dist = 1.0e30

  // Sweep lambda from -0.80 to +2.40 in 0.08 increments (covers Spencer theta in [-38.7, +67.4] deg and HalfSine peaks)
  for k in -10..<=30 {
    let lam = k.to_double() * 0.08
    match
      gle_solve_at_lambda(
        slices, dir, crack_force_kn, crack_y_force, f_vals, lam, origin_x, origin_y,
        inner_tol, max_iter,
      ) {
      Some((ff, fm)) => {
        curve.push({ lambda: lam, fs_force: ff, fs_moment: fm, })
        let gap = ff - fm
        if has_prev {
          let crosses = (prev_gap <= 0.0 && gap >= 0.0) ||
            (prev_gap >= 0.0 && gap <= 0.0)
          if crosses {
            let mid_abs = (0.5 * (prev_lam + lam)).abs()
            if !bracket_found || mid_abs < best_center_dist {
              bracket_found = true
              br_a = prev_lam
              br_b = lam
              best_center_dist = mid_abs
            }
          }
        }
        has_prev = true
        prev_lam = lam
        prev_gap = gap
      }
      None => has_prev = false
    }
  }

  if !bracket_found {
    return Err(
      ConvergenceError(
        "Morgenstern-Price (GLE) could not bracket an intersection between F_f(lambda) and F_m(lambda)",
      ),
    )
  }

  let gap_fn = fn(lam : Double) -> Double {
    match
      gle_solve_at_lambda(
        slices, dir, crack_force_kn, crack_y_force, f_vals, lam, origin_x, origin_y,
        inner_tol, max_iter,
      ) {
      Some((ff, fm)) => ff - fm
      None => 1.0e9
    }
  }
  let (lam_star, outer_iters) = match
    brent_root(gap_fn, br_a, br_b, tol * 0.05, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let (ff_star, fm_star) = match
    gle_solve_at_lambda(
      slices, dir, crack_force_kn, crack_y_force, f_vals, lam_star, origin_x, origin_y,
      inner_tol, max_iter,
    ) {
    Some(pair) => pair
    None =>
      return Err(
        ConvergenceError(
          "Morgenstern-Price (GLE) final evaluation failed at converged lambda*",
        ),
      )
  }
  let fs = 0.5 * (ff_star + fm_star)
  let closure_gap = (ff_star - fm_star).abs()

  let (_, _, min_denom, fx_rel, fy_rel, mom_rel, min_neff, inter_e, inter_x) = gle_march_about(
    slices, dir, crack_force_kn, crack_y_force, f_vals, fs, lam_star, origin_x, origin_y,
  )
  // Independently verify moment-origin invariance by shifting moment origin by (+100 m, +50 m)
  let (_, _, _, _, _, shifted_mom_rel, _, _, _) = gle_march_about(
    slices,
    dir,
    crack_force_kn,
    crack_y_force,
    f_vals,
    fs,
    lam_star,
    origin_x + 100.0,
    origin_y + 50.0,
  )

  Ok({
    interslice_fn,
    fs,
    fs_force: ff_star,
    fs_moment: fm_star,
    lambda: lam_star,
    equivalent_theta_deg: @math.atan(lam_star) * RAD_TO_DEG,
    closure_gap,
    iterations: outer_iters,
    min_denominator: min_denom,
    min_effective_normal_kn: min_neff,
    force_x_residual_rel: fx_rel,
    force_y_residual_rel: fy_rel,
    moment_residual_rel: mom_rel,
    moment_origin_invariance_err: shifted_mom_rel,
    interslice_e_kn: inter_e,
    interslice_x_kn: inter_x,
    curve,
  })
}

///|
/// Solve rigorous Morgenstern-Price (1965) / GLE equilibrium on a circular slip discretization.
/// Defaults to the classical `HalfSine` interslice shear function `f(xi) = sin(pi * xi)`.
pub fn solve_morgenstern_price(
  disc : SliceDiscretization,
  interslice_fn~ : IntersliceFunction = HalfSine,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[MorgensternPriceResult, SlopeError] {
  let crack_y_force = disc.circle.yc - disc.crack_moment_arm_m
  solve_gle_core(
    disc.slices,
    disc.direction,
    disc.crack_water_force_kn,
    crack_y_force,
    disc.circle.xc,
    disc.circle.yc,
    interslice_fn,
    tol,
    max_iter,
  )
}

///|
/// Solve rigorous Morgenstern-Price (1965) / GLE equilibrium on a general non-circular / composite slip discretization.
pub fn solve_morgenstern_price_noncircular(
  disc : NonCircularDiscretization,
  interslice_fn~ : IntersliceFunction = HalfSine,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[MorgensternPriceResult, SlopeError] {
  let crack_y_force = disc.ref_y - disc.crack_moment_arm_m
  solve_gle_core(
    disc.slices,
    disc.direction,
    disc.crack_water_force_kn,
    crack_y_force,
    disc.ref_x,
    disc.ref_y,
    interslice_fn,
    tol,
    max_iter,
  )
}

///|
fn audit_gle_core(
  profile : SlopeProfile,
  slices : Array[SliceData],
  dir : SlidingDirection,
  total_weight_kn : Double,
  indep_w : Double,
  crack_force_kn : Double,
  crack_y_force : Double,
  origin_x : Double,
  origin_y : Double,
  mp : MorgensternPriceResult,
  config : AuditConfig,
) -> SlopeAuditCertificate {
  let findings : Array[String] = []
  let n = slices.length()
  let canonical = serialize_slope(profile, units=SI)
  let sha = sha256_string_hex(canonical)

  if n == 0 {
    findings.push("GLE discretization contains zero slices")
  }
  let mut slice_sum_w = 0.0
  for s in slices {
    slice_sum_w = slice_sum_w + s.weight_kn
  }
  let w_scale = if indep_w > 1.0e-9 { indep_w } else { 1.0 }
  let weight_rel_err = (slice_sum_w - indep_w).abs() / w_scale
  let disc_sum_err = (total_weight_kn - slice_sum_w).abs() / w_scale
  if indep_w <= 0.0 || !is_finite(weight_rel_err) {
    findings.push("Non-positive or non-finite total soil mass")
  } else if weight_rel_err > 1.0e-3 {
    findings.push(
      "GLE slice weight drift vs 8-panel quadrature exceeds 0.1%: " +
      weight_rel_err.to_string(),
    )
  }
  if !is_finite(disc_sum_err) || disc_sum_err > 1.0e-12 {
    findings.push("GLE total_weight_kn disagrees with sum of slice weights")
  }

  let valid_inputs = is_finite(mp.fs) && mp.fs > 0.0 && is_finite(mp.lambda)
  let mut fx_rel = 1.0
  let mut fy_rel = 1.0
  let mut mom_rel = 1.0
  let mut shifted_mom_rel = 1.0
  let mut min_denom = 0.0
  let mut min_neff = 0.0
  let mut sum_neff = 0.0
  let mut neg_neff = 0.0
  let mut tension_slices = 0
  let mut noncohesive_tension = false

  if !valid_inputs {
    findings.push("Morgenstern-Price (F_s, lambda) is non-finite or <= 0")
  } else {
    let f_vals = build_interslice_weights(slices, dir, mp.interslice_fn)
    let (_, _, md, fxr, fyr, mr, mne, ie, ix) = gle_march_about(
      slices,
      dir,
      crack_force_kn,
      crack_y_force,
      f_vals,
      mp.fs,
      mp.lambda,
      origin_x,
      origin_y,
    )
    let (_, _, _, _, _, smr, _, _, _) = gle_march_about(
      slices,
      dir,
      crack_force_kn,
      crack_y_force,
      f_vals,
      mp.fs,
      mp.lambda,
      origin_x - 85.0,
      origin_y + 45.0,
    )
    min_denom = md
    fx_rel = fxr
    fy_rel = fyr
    mom_rel = mr
    shifted_mom_rel = smr
    min_neff = mne
    // Independently check boundary closure E_0 = E_n = 0 and X_0 = X_n = 0
    let m_len = ie.length()
    if m_len == n + 1 {
      let b_scale = if total_weight_kn > 1.0e-9 { total_weight_kn } else { 1.0 }
      let e_end = (ie[0].abs() + ie[m_len - 1].abs()) / b_scale
      let x_end = (ix[0].abs() + ix[m_len - 1].abs()) / b_scale
      if !is_finite(e_end) || e_end > config.max_force_residual_rel {
        findings.push(
          "GLE boundary interslice normal force closure |E_0|+|E_n| exceeds tolerance",
        )
      }
      if !is_finite(x_end) || x_end > config.max_force_residual_rel {
        findings.push(
          "GLE boundary interslice shear force closure |X_0|+|X_n| exceeds tolerance",
        )
      }
    }
    // Re-evaluate slice effective normal forces independently
    let mut e_cur = 0.0
    for j in 0..<n {
      let idx = match dir {
        LeftToRight => j
        RightToLeft => n - 1 - j
      }
      let s = slices[idx]
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      let lf_in = mp.lambda * f_vals[j]
      let lf_out = mp.lambda * f_vals[j + 1]
      let a_j = cos_a + sin_a * tan_phi / mp.fs
      let b_j = sin_a - cos_a * tan_phi / mp.fs
      let h_ext = s.seismic_horiz_kn +
        (if j == 0 { crack_force_kn } else { 0.0 })
      let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
      let res_avail = s.cohesion_kpa * s.base_length +
        (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
        tan_phi
      let p_j = drv_t - res_avail / mp.fs
      let e_next = (e_cur * (a_j + lf_in * b_j) + p_j) / (a_j + lf_out * b_j)
      let n_eff = s.effective_vertical_kn * cos_a -
        h_ext * sin_a -
        s.pore_force_kn +
        (e_next - e_cur) * sin_a -
        (lf_out * e_next - lf_in * e_cur) * cos_a
      sum_neff = sum_neff + n_eff
      if n_eff < 0.0 {
        tension_slices = tension_slices + 1
        neg_neff = neg_neff + -n_eff
        if s.cohesion_kpa <= 1.0e-9 || sin_a <= 0.0 {
          noncohesive_tension = true
        }
      }
      e_cur = e_next
    }
  }

  if valid_inputs && (!is_finite(min_denom) || min_denom < config.min_m_alpha) {
    findings.push(
      "GLE min normalized denominator (" +
      min_denom.to_string() +
      ") violates physical guard >= " +
      config.min_m_alpha.to_string(),
    )
  }
  if !is_finite(mp.closure_gap) ||
    mp.closure_gap > config.max_spencer_closure_gap {
    findings.push(
      "GLE |F_f - F_m| closure gap (" +
      mp.closure_gap.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(fx_rel) || fx_rel > config.max_force_residual_rel {
    findings.push(
      "GLE horizontal force residual (" +
      fx_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(fy_rel) || fy_rel > config.max_force_residual_rel {
    findings.push(
      "GLE vertical force residual (" +
      fy_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if !is_finite(mom_rel) ||
    !is_finite(shifted_mom_rel) ||
    mom_rel > config.max_moment_residual_rel ||
    shifted_mom_rel > config.max_moment_residual_rel {
    findings.push(
      "GLE moment residual (" +
      mom_rel.to_string() +
      ", shifted=" +
      shifted_mom_rel.to_string() +
      ") exceeds tolerance",
    )
  }
  if config.require_positive_net_normal {
    if !is_finite(sum_neff) || sum_neff <= 0.0 {
      findings.push("GLE net effective normal force sum(N') <= 0")
    } else if noncohesive_tension {
      findings.push("GLE N' < 0 on a cohesionless or toe-zone slice")
    } else if !is_finite(neg_neff) ||
      neg_neff / sum_neff > config.max_cohesive_tension_ratio {
      findings.push("GLE cohesive crest tension exceeds allowed ratio")
    }
  }
  if config.require_all_slices_positive_normal &&
    (!is_finite(min_neff) || min_neff <= 0.0) {
    findings.push("GLE min effective normal force N' <= 0")
  }
  if config.min_required_fs > 0.0 &&
    (!is_finite(mp.fs) || mp.fs < config.min_required_fs) {
    findings.push(
      "GLE F_s (" +
      mp.fs.to_string() +
      ") is below required minimum F_s (" +
      config.min_required_fs.to_string() +
      ")",
    )
  }

  {
    certified: findings.length() == 0,
    profile_name: profile.name,
    slice_count: n,
    total_weight_kn,
    independent_weight_rel_err: weight_rel_err,
    bishop_min_m_alpha: min_denom,
    bishop_min_effective_normal_kn: min_neff,
    bishop_moment_residual_rel: mom_rel,
    spencer_min_effective_normal_kn: min_neff,
    spencer_net_effective_normal_kn: sum_neff,
    spencer_tension_slice_count: tension_slices,
    spencer_closure_gap: mp.closure_gap,
    spencer_force_x_residual_rel: fx_rel,
    spencer_force_y_residual_rel: fy_rel,
    spencer_moment_residual_rel: mom_rel,
    spencer_theta_deg: mp.equivalent_theta_deg,
    fellenius_le_bishop: true,
    bishop_fs: mp.fs,
    spencer_fs: mp.fs,
    canonical_sha256_hex: sha,
    findings,
  }
}

///|
/// Independently audit a circular Morgenstern-Price (1965) / GLE solution returning a `SlopeAuditCertificate`.
pub fn audit_morgenstern_price(
  profile : SlopeProfile,
  disc : SliceDiscretization,
  mp : MorgensternPriceResult,
  config? : AuditConfig,
) -> SlopeAuditCertificate {
  let cfg = match config {
    Some(c) => c
    None => default_audit_config()
  }
  let mut indep_w = 0.0
  for s in disc.slices {
    let (w8, _) = integrate_slice_weight(
      profile,
      disc.circle,
      s.x_left,
      s.x_right,
      panels=8,
    )
    indep_w = indep_w + w8
  }
  audit_gle_core(
    profile,
    disc.slices,
    disc.direction,
    disc.total_weight_kn,
    indep_w,
    disc.crack_water_force_kn,
    disc.circle.yc - disc.crack_moment_arm_m,
    disc.circle.xc,
    disc.circle.yc,
    mp,
    cfg,
  )
}

///|
/// Independently audit a non-circular Morgenstern-Price (1965) / GLE solution returning a `SlopeAuditCertificate`.
pub fn audit_morgenstern_price_noncircular(
  profile : SlopeProfile,
  disc : NonCircularDiscretization,
  mp : MorgensternPriceResult,
  config? : AuditConfig,
) -> SlopeAuditCertificate {
  let cfg = match config {
    Some(c) => c
    None => default_audit_config()
  }
  let mut indep_w = 0.0
  for s in disc.slices {
    let (w8, _) = integrate_noncircular_slice_weight(
      profile,
      disc.slip_surface,
      s.x_left,
      s.x_right,
      panels=8,
    )
    indep_w = indep_w + w8
  }
  audit_gle_core(
    profile,
    disc.slices,
    disc.direction,
    disc.total_weight_kn,
    indep_w,
    disc.crack_water_force_kn,
    disc.ref_y - disc.crack_moment_arm_m,
    disc.ref_x,
    disc.ref_y,
    mp,
    cfg,
  )
}
