///|
/// Safeguarded Brent-Dekker root finder for a continuous scalar function on bracket `[a, b]` with `f(a) * f(b) <= 0`.
pub fn brent_root(
  f : (Double) -> Double,
  a0 : Double,
  b0 : Double,
  tol : Double,
  max_iter : Int32,
) -> Result[(Double, Int32), SlopeError] {
  let mut a = a0
  let mut b = b0
  let mut fa = f(a)
  let mut fb = f(b)
  if !is_finite(fa) || !is_finite(fb) {
    return Err(ConvergenceError("Non-finite residual at root bracket endpoint"))
  }
  if fa.abs() <= tol {
    return Ok((a, 1))
  }
  if fb.abs() <= tol {
    return Ok((b, 1))
  }
  if (fa > 0.0 && fb > 0.0) || (fa < 0.0 && fb < 0.0) {
    return Err(
      ConvergenceError("Root bracket endpoints do not have opposite signs"),
    )
  }
  let mut c = a
  let mut fc = fa
  let mut d = b - a
  let mut e = d
  let eps_mach = 2.220446049250313e-16

  for iter in 1..<=max_iter {
    if (fb > 0.0 && fc > 0.0) || (fb < 0.0 && fc < 0.0) {
      c = a
      fc = fa
      d = b - a
      e = d
    }
    if fc.abs() < fb.abs() {
      a = b
      b = c
      c = a
      fa = fb
      fb = fc
      fc = fa
    }
    let tol1 = 2.0 * eps_mach * b.abs() + 0.5 * tol
    let xm = 0.5 * (c - b)
    if xm.abs() <= tol1 || fb.abs() <= tol {
      return Ok((b, iter))
    }
    if e.abs() >= tol1 && fa.abs() > fb.abs() {
      let s = fb / fa
      let (p, q) = if (a - c).abs() <= eps_mach {
        let p_val = 2.0 * xm * s
        let q_val = 1.0 - s
        (p_val, q_val)
      } else {
        let q1 = fa / fc
        let r1 = fb / fc
        let p_val = s * (2.0 * xm * q1 * (q1 - r1) - (b - a) * (r1 - 1.0))
        let q_val = (q1 - 1.0) * (r1 - 1.0) * (s - 1.0)
        (p_val, q_val)
      }
      let (p_adj, q_adj) = if p > 0.0 { (p, -q) } else { (-p, q) }
      let min1 = 3.0 * xm * q_adj - (tol1 * q_adj).abs()
      let min2 = (e * q_adj).abs()
      let bound = if min1 < min2 { min1 } else { min2 }
      if 2.0 * p_adj < bound {
        e = d
        d = p_adj / q_adj
      } else {
        d = xm
        e = d
      }
    } else {
      d = xm
      e = d
    }
    a = b
    fa = fb
    if d.abs() > tol1 {
      b = b + d
    } else {
      b = b + (if xm >= 0.0 { tol1 } else { -tol1 })
    }
    fb = f(b)
    if !is_finite(fb) {
      return Err(ConvergenceError("Non-finite residual during Brent iteration"))
    }
  }
  Ok((b, max_iter))
}

///|
/// Return the upslope boundary slice index receiving the vertical tension crack water thrust `P_c`.
fn upslope_slice_index(disc : SliceDiscretization) -> Int32 {
  match disc.direction {
    LeftToRight => 0
    RightToLeft => disc.slices.length() - 1
  }
}

///|
/// Compute the total driving moment about the slip circle center `(xc, yc)` in SI `kN*m`.
fn total_driving_moment(disc : SliceDiscretization) -> Double {
  let r = disc.circle.radius
  let yc = disc.circle.yc
  let mut m_drv = disc.crack_water_force_kn * disc.crack_moment_arm_m
  for s in disc.slices {
    let sin_a = @math.sin(s.alpha_rad)
    m_drv = m_drv + s.effective_vertical_kn * r * sin_a
    m_drv = m_drv + s.seismic_horiz_kn * (yc - s.y_cg)
  }
  m_drv
}

///|
/// Solve slope stability using the Ordinary Method of Slices (Fellenius / Swedish Circle, 1927).
pub fn solve_fellenius(
  disc : SliceDiscretization,
) -> Result[MethodResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(GeometryError("Discretization contains zero slices"))
  }
  let r = disc.circle.radius
  let m_drv = total_driving_moment(disc)
  if !is_finite(m_drv) || m_drv <= 1.0e-9 {
    return Err(
      ConvergenceError(
        "Non-positive driving moment in Fellenius method (M_drv <= 0)",
      ),
    )
  }
  let normals : Array[Double] = Array(capacity=n)
  let shears_avail : Array[Double] = Array(capacity=n)
  let mut m_res = 0.0
  let mut min_neff = 1.0e30
  for s in disc.slices {
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let n_eff = s.effective_vertical_kn * cos_a -
      s.seismic_horiz_kn * sin_a -
      s.pore_force_kn
    if n_eff < min_neff {
      min_neff = n_eff
    }
    let avail = s.cohesion_kpa * s.base_length + n_eff * tan_phi
    m_res = m_res + r * avail
    normals.push(n_eff)
    shears_avail.push(avail)
  }
  if !is_finite(m_res) || m_res <= 0.0 {
    return Err(
      ConvergenceError(
        "Non-positive resisting moment in Fellenius method (M_res <= 0)",
      ),
    )
  }
  let fs = m_res / m_drv
  let shears_mob : Array[Double] = Array(capacity=n)
  for av in shears_avail {
    shears_mob.push(av / fs)
  }
  let mom_res_rel = (m_res / fs - m_drv).abs() / m_drv.abs()
  Ok({
    method_kind: Fellenius,
    fs,
    iterations: 1,
    min_m_alpha: 1.0,
    min_effective_normal_kn: min_neff,
    resisting_moment_knm: m_res,
    driving_moment_knm: m_drv,
    moment_residual_rel: mom_res_rel,
    force_residual_rel: 0.0,
    normal_forces_eff_kn: normals,
    shear_forces_mob_kn: shears_mob,
  })
}

///|
/// Compute the minimum safe positive `F` keeping Bishop/Janbu `m_alpha(F) >= floor` across all slices.
fn min_safe_fs_theta0(disc : SliceDiscretization, m_floor : Double) -> Double {
  let mut f_min = 0.05
  for s in disc.slices {
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let prod = sin_a * tan_phi
    if prod < 0.0 {
      let denom = cos_a - m_floor
      if denom > 1.0e-6 {
        let pole = -prod / denom
        if pole > f_min {
          f_min = pole
        }
      } else {
        let pole = -prod / 1.0e-6
        if pole > f_min {
          f_min = pole
        }
      }
    }
  }
  f_min * 1.0001
}

///|
/// Evaluate Bishop's Simplified RHS `Phi_Bishop(F)` and minimum `m_alpha(F)`.
fn bishop_eval(disc : SliceDiscretization, f : Double) -> (Double, Double) {
  let r = disc.circle.radius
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
    let term = (
        s.cohesion_kpa * s.width +
        (s.effective_vertical_kn - s.pore_pressure_kpa * s.width) * tan_phi
      ) /
      ma
    num = num + r * term
  }
  (num, min_ma)
}

///|
/// Solve slope stability using Bishop's Simplified Method (1955) via safeguarded Brent root-finding.
pub fn solve_bishop(
  disc : SliceDiscretization,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[MethodResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(GeometryError("Discretization contains zero slices"))
  }
  let m_drv = total_driving_moment(disc)
  if !is_finite(m_drv) || m_drv <= 1.0e-9 {
    return Err(
      ConvergenceError(
        "Non-positive driving moment in Bishop's Simplified method",
      ),
    )
  }
  let f_lo_init = min_safe_fs_theta0(disc, 0.05)
  let residual = fn(f : Double) -> Double {
    let (m_res, _) = bishop_eval(disc, f)
    f * m_drv - m_res
  }
  let mut f_lo = f_lo_init
  let mut g_lo = residual(f_lo)
  // If residual at f_lo is already positive, lower f_lo gently toward true pole
  if g_lo > 0.0 {
    let f_tight = min_safe_fs_theta0(disc, 0.005)
    f_lo = f_tight
    g_lo = residual(f_lo)
    if g_lo > 0.0 {
      return Err(
        ConvergenceError(
          "Bishop's Simplified method has no positive solution above m_alpha singularity",
        ),
      )
    }
  }
  let mut f_hi = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut g_hi = residual(f_hi)
  let mut expand = 0
  while g_hi < 0.0 && expand < 20 {
    f_hi = f_hi * 2.0
    g_hi = residual(f_hi)
    expand = expand + 1
  }
  if g_hi < 0.0 {
    return Err(
      ConvergenceError(
        "Bishop's Simplified method failed to bracket upper root",
      ),
    )
  }
  let (fs, iters) = match brent_root(residual, f_lo, f_hi, tol, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let (m_res, min_ma) = bishop_eval(disc, fs)
  if !is_finite(fs) || fs <= 0.0 || min_ma <= 0.0 {
    return Err(
      ConvergenceError(
        "Bishop's Simplified solution violated positive m_alpha guard",
      ),
    )
  }
  let normals : Array[Double] = Array(capacity=n)
  let shears_mob : Array[Double] = Array(capacity=n)
  let mut min_neff = 1.0e30
  let mut max_vert_err = 0.0
  let mut total_w = 0.0
  for s in disc.slices {
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let ma = cos_a + sin_a * tan_phi / fs
    let n_eff = (
        s.effective_vertical_kn -
        s.pore_pressure_kpa * s.width -
        s.cohesion_kpa * s.base_length * sin_a / fs
      ) /
      ma
    let s_mob = (s.cohesion_kpa * s.base_length + n_eff * tan_phi) / fs
    if n_eff < min_neff {
      min_neff = n_eff
    }
    let n_tot = n_eff + s.pore_force_kn
    let vert_res = (n_tot * cos_a + s_mob * sin_a - s.effective_vertical_kn).abs()
    if vert_res > max_vert_err {
      max_vert_err = vert_res
    }
    total_w = total_w + s.effective_vertical_kn.abs()
    normals.push(n_eff)
    shears_mob.push(s_mob)
  }
  let mom_res_rel = (m_res / fs - m_drv).abs() / m_drv.abs()
  let force_res_rel = if total_w > 0.0 { max_vert_err / total_w } else { 0.0 }
  Ok({
    method_kind: BishopSimplified,
    fs,
    iterations: iters,
    min_m_alpha: min_ma,
    min_effective_normal_kn: min_neff,
    resisting_moment_knm: m_res,
    driving_moment_knm: m_drv,
    moment_residual_rel: mom_res_rel,
    force_residual_rel: force_res_rel,
    normal_forces_eff_kn: normals,
    shear_forces_mob_kn: shears_mob,
  })
}

///|
/// Compute the official Janbu (1956) empirical correction factor `f_0(d/L, c', phi')`.
fn janbu_correction_f0(disc : SliceDiscretization) -> (Double, Double) {
  let mut has_c = false
  let mut has_phi = false
  for s in disc.slices {
    if s.cohesion_kpa > 1.0e-9 {
      has_c = true
    }
    if s.friction_deg > 1.0e-9 {
      has_phi = true
    }
  }
  let b1 = if has_c && !has_phi {
    0.69
  } else if !has_c && has_phi {
    0.31
  } else {
    0.5
  }
  let raw_dl = disc.d_over_l
  let dl = if raw_dl < 0.0 {
    0.0
  } else if raw_dl > 0.35 {
    0.35
  } else {
    raw_dl
  }
  let f0 = 1.0 + b1 * (dl - 1.4 * dl * dl)
  (f0, b1)
}

///|
/// Solve slope stability using Janbu's Simplified Method (`F_0`) plus official correction factor `f_0`.
pub fn solve_janbu(
  disc : SliceDiscretization,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[JanbuResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(GeometryError("Discretization contains zero slices"))
  }
  let mut h_drv = disc.crack_water_force_kn
  for s in disc.slices {
    let tan_a = @math.tan(s.alpha_rad)
    h_drv = h_drv + s.effective_vertical_kn * tan_a + s.seismic_horiz_kn
  }
  if !is_finite(h_drv) || h_drv <= 1.0e-9 {
    return Err(
      ConvergenceError(
        "Non-positive horizontal driving force in Janbu's Simplified method",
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
  let mut f_lo = min_safe_fs_theta0(disc, 0.05)
  if residual(f_lo) > 0.0 {
    f_lo = min_safe_fs_theta0(disc, 0.005)
    if residual(f_lo) > 0.0 {
      return Err(
        ConvergenceError(
          "Janbu's Simplified method has no positive solution above n_alpha singularity",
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
      ConvergenceError("Janbu's Simplified method failed to bracket upper root"),
    )
  }
  let (f0_fs, iters) = match brent_root(residual, f_lo, f_hi, tol, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let (num_at_f0, min_ma) = eval_num(f0_fs)
  if !is_finite(f0_fs) || f0_fs <= 0.0 || min_ma <= 0.0 {
    return Err(
      ConvergenceError("Janbu's Simplified solution violated positive m_alpha"),
    )
  }
  let mut min_neff = 1.0e30
  for s in disc.slices {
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
  let (corr_f0, b1) = janbu_correction_f0(disc)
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
/// Compute the minimum safe positive `F` for Spencer denominator `D_i(F, theta) >= d_floor` across all slices.
/// Returns `None` when `cos(alpha_i - theta)` is too small to guarantee positive denominator.
fn spencer_min_safe_f(
  disc : SliceDiscretization,
  theta_rad : Double,
  d_floor : Double,
) -> Double? {
  let mut f_min = 0.05
  for s in disc.slices {
    let diff = s.alpha_rad - theta_rad
    let cos_d = @math.cos(diff)
    let sin_d = @math.sin(diff)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let prod = sin_d * tan_phi
    if cos_d <= d_floor {
      if prod <= 0.0 {
        return None
      }
      // Need cos_d + prod / F >= d_floor => F <= prod / (d_floor - cos_d), unstable for large F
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
/// Evaluate Spencer's force equilibrium residual `Phi_f(F, theta)` and moment equilibrium residual `Phi_m(F, theta)`.
fn spencer_residuals(
  disc : SliceDiscretization,
  f : Double,
  theta_rad : Double,
) -> (Double, Double, Double) {
  let r = disc.circle.radius
  let yc = disc.circle.yc
  let top_idx = upslope_slice_index(disc)
  let mut sum_q = 0.0
  let mut sum_q_cos = 0.0
  let mut extra_m = 0.0
  let mut min_denom = 1.0e30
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
    sum_q = sum_q + q_i
    sum_q_cos = sum_q_cos + q_i * cos_d
    extra_m = extra_m + s.seismic_horiz_kn * (yc - s.y_cg - r * cos_a)
    if i == top_idx && disc.crack_water_force_kn > 0.0 {
      extra_m = extra_m +
        disc.crack_water_force_kn * (disc.crack_moment_arm_m - r * cos_a)
    }
  }
  let phi_m = r * sum_q_cos + extra_m
  (sum_q, phi_m, min_denom)
}

///|
/// Solve Spencer's `F_f(theta)` (force equilibrium) and `F_m(theta)` (moment equilibrium) at fixed interslice angle `theta_rad`.
fn spencer_solve_at_theta(
  disc : SliceDiscretization,
  theta_rad : Double,
  tol : Double,
  max_iter : Int32,
) -> (Double, Double)? {
  let f_lo_opt = spencer_min_safe_f(disc, theta_rad, 0.05)
  let f_lo = match f_lo_opt {
    Some(v) => v
    None => return None
  }
  let f_force_fn = fn(f : Double) -> Double {
    let (pf, _, _) = spencer_residuals(disc, f, theta_rad)
    pf
  }
  let f_moment_fn = fn(f : Double) -> Double {
    let (_, pm, _) = spencer_residuals(disc, f, theta_rad)
    pm
  }
  // Bracket force equilibrium root
  if f_force_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_f = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_f = 0
  while f_force_fn(hi_f) < 0.0 && exp_f < 18 {
    hi_f = hi_f * 2.0
    exp_f = exp_f + 1
  }
  if f_force_fn(hi_f) < 0.0 {
    return None
  }
  let ff = match brent_root(f_force_fn, f_lo, hi_f, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  // Bracket moment equilibrium root
  if f_moment_fn(f_lo) > 0.0 {
    return None
  }
  let mut hi_m = if f_lo > 1.0 { f_lo * 2.0 } else { 2.0 }
  let mut exp_m = 0
  while f_moment_fn(hi_m) < 0.0 && exp_m < 18 {
    hi_m = hi_m * 2.0
    exp_m = exp_m + 1
  }
  if f_moment_fn(hi_m) < 0.0 {
    return None
  }
  let fm = match brent_root(f_moment_fn, f_lo, hi_m, tol, max_iter) {
    Ok((v, _)) => v
    Err(_) => return None
  }
  if !is_finite(ff) || !is_finite(fm) || ff <= 0.0 || fm <= 0.0 {
    return None
  }
  Some((ff, fm))
}

///|
/// Solve rigorous Spencer's Method (1967) satisfying simultaneous force and moment equilibrium `(F_s, theta*)`.
pub fn solve_spencer(
  disc : SliceDiscretization,
  tol~ : Double = 1.0e-12,
  max_iter~ : Int32 = 100,
) -> Result[SpencerResult, SlopeError] {
  let n = disc.slices.length()
  if n == 0 {
    return Err(GeometryError("Discretization contains zero slices"))
  }
  let inner_tol = if tol * 0.01 < 1.0e-14 { 1.0e-14 } else { tol * 0.01 }
  // Sweep theta from -30 deg to +54 deg in 2 deg increments to collect curve & find best root bracket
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
    match spencer_solve_at_theta(disc, theta, inner_tol, max_iter) {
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
        "Spencer's Method could not bracket an intersection between F_f(theta) and F_m(theta)",
      ),
    )
  }

  let gap_fn = fn(deg : Double) -> Double {
    match spencer_solve_at_theta(disc, deg * DEG_TO_RAD, inner_tol, max_iter) {
      Some((ff, fm)) => ff - fm
      None => 1.0e9
    }
  }
  let (theta_star_deg, outer_iters) = match
    brent_root(gap_fn, br_a_deg, br_b_deg, tol, max_iter) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let theta_star = theta_star_deg * DEG_TO_RAD
  let (ff_star, fm_star) = match
    spencer_solve_at_theta(disc, theta_star, inner_tol, max_iter) {
    Some(pair) => pair
    None =>
      return Err(
        ConvergenceError("Spencer final evaluation failed at converged theta*"),
      )
  }
  let fs = 0.5 * (ff_star + fm_star)
  let closure_gap = (ff_star - fm_star).abs()
  let (_, _, min_denom) = spencer_residuals(disc, fs, theta_star)

  // Reconstruct slice normal forces, mobilized shears, interslice forces (E, X), and direct Cartesian global equilibrium residuals
  let r = disc.circle.radius
  let yc = disc.circle.yc
  let top_idx = upslope_slice_index(disc)
  let cos_t = @math.cos(theta_star)
  let sin_t = @math.sin(theta_star)
  let inter_e : Array[Double] = Array::make(n + 1, 0.0)
  let inter_x : Array[Double] = Array::make(n + 1, 0.0)
  let mut min_neff = 1.0e30
  let mut sum_fx = disc.crack_water_force_kn
  let mut sum_fy = 0.0
  let mut sum_m_res = 0.0
  let mut sum_m_drv = disc.crack_water_force_kn * disc.crack_moment_arm_m
  let mut total_w = 0.0
  let q_vals : Array[Double] = Array::make(n, 0.0)

  for i in 0..<n {
    let s = disc.slices[i]
    let sin_a = @math.sin(s.alpha_rad)
    let cos_a = @math.cos(s.alpha_rad)
    let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
    let diff = s.alpha_rad - theta_star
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
    // Effective normal force N'_i and mobilized shear force S_i
    let n_eff = s.effective_vertical_kn * cos_a -
      h_ext * sin_a -
      s.pore_force_kn +
      q_i * sin_d
    let n_tot = n_eff + s.pore_force_kn
    let s_mob = (s.cohesion_kpa * s.base_length + n_eff * tan_phi) / fs
    if n_eff < min_neff {
      min_neff = n_eff
    }
    // Global Cartesian force sums (u = sliding direction, v = upward)
    sum_fx = sum_fx + n_tot * sin_a - s_mob * cos_a + s.seismic_horiz_kn
    sum_fy = sum_fy + n_tot * cos_a + s_mob * sin_a - s.effective_vertical_kn
    sum_m_res = sum_m_res + r * s_mob
    sum_m_drv = sum_m_drv +
      s.effective_vertical_kn * r * sin_a +
      s.seismic_horiz_kn * (yc - s.y_cg)
    total_w = total_w + s.effective_vertical_kn.abs()
  }

  // Integrate interslice forces along sliding order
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

  let scale_w = if total_w > 1.0e-9 { total_w } else { 1.0 }
  let scale_m = if sum_m_drv.abs() > 1.0e-9 { sum_m_drv.abs() } else { 1.0 }
  let fx_rel = sum_fx.abs() / scale_w
  let fy_rel = sum_fy.abs() / scale_w
  let mom_rel = (sum_m_res - sum_m_drv).abs() / scale_m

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
/// Execute all 4 classical Limit Equilibrium methods (Fellenius, Bishop, Janbu + f0, Spencer) on a slip circle.
pub fn analyze_circle(
  profile : SlopeProfile,
  circle : SlipCircle,
  num_slices~ : Int32 = 30,
) -> Result[StabilityAnalysis, SlopeError] {
  let disc = match slice_circle(profile, circle, num_slices~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let fell = match solve_fellenius(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let bish = match solve_bishop(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let janbu = match solve_janbu(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let spencer = match solve_spencer(disc) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok({
    profile_name: profile.name,
    discretization: disc,
    fellenius: fell,
    bishop: bish,
    janbu,
    spencer,
  })
}
