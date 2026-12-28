///|
fn extract_method_fs(
  an : StabilityAnalysis,
  method_kind : MethodKind,
) -> Double {
  match method_kind {
    Fellenius => an.fellenius.fs
    BishopSimplified => an.bishop.fs
    JanbuSimplified => an.janbu.corrected_fs
    Spencer => an.spencer.fs
  }
}

///|
/// Solve for the Newmark sliding-block seismic yield acceleration `k_y` where `F_s(k_h = k_y) = 1.0`
/// using bracketed Brent root-finding. Optionally couples vertical seismic acceleration via `kv = kv_ratio * kh`.
pub fn solve_yield_acceleration(
  profile : SlopeProfile,
  circle : SlipCircle,
  method_kind~ : MethodKind = Spencer,
  num_slices~ : Int32 = 30,
  kv_ratio~ : Double = 0.0,
  tol~ : Double = 1.0e-11,
) -> Result[YieldAccelerationResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !is_finite(kv_ratio) || kv_ratio.abs() > 0.45 {
    return Err(
      ValidationError("kv_ratio must be finite and within [-0.45, 0.45]"),
    )
  }
  let eval_at_kh = fn(kh : Double) -> Result[StabilityAnalysis, SlopeError] {
    let p_kh : SlopeProfile = {
      ..profile,
      seismic: { kh, kv: kv_ratio * kh, },
    }
    analyze_circle(p_kh, circle, num_slices~)
  }
  let static_an = match eval_at_kh(0.0) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let static_fs = extract_method_fs(static_an, method_kind)
  if static_fs <= 1.0 {
    return Ok({
      profile_name: profile.name,
      method_kind,
      static_fs,
      yield_kh: 0.0,
      kv_ratio,
      fs_at_yield: static_fs,
      already_unstable: true,
      iterations: 0,
      analysis_at_yield: static_an,
    })
  }
  // Scan monotonically across kh in (0, 0.95] to find tight opposite-sign bracket for Fs(kh) - 1.0 = 0
  let mut lo_kh = 0.0
  let mut hi_kh = 0.0
  let mut bracketed = false
  let step = 0.05
  let mut k_idx = 1
  while k_idx <= 19 {
    let cand = step * k_idx.to_double()
    match eval_at_kh(cand) {
      Ok(an) => {
        let fs_c = extract_method_fs(an, method_kind)
        if fs_c <= 1.0 {
          hi_kh = cand
          bracketed = true
          break
        }
        lo_kh = cand
      }
      Err(_) => {
        // Refine bracket between lo_kh and cand in smaller steps before giving up
        let mut sub_lo = lo_kh
        let mut sub_found = false
        for s_idx in 1..<=10 {
          let sub_cand = lo_kh + (cand - lo_kh) * (s_idx.to_double() / 10.0)
          match eval_at_kh(sub_cand) {
            Ok(an_s) => {
              let fs_s = extract_method_fs(an_s, method_kind)
              if fs_s <= 1.0 {
                lo_kh = sub_lo
                hi_kh = sub_cand
                bracketed = true
                sub_found = true
                break
              }
              sub_lo = sub_cand
            }
            Err(_) => break
          }
        }
        if sub_found {
          break
        }
        return Err(
          ConvergenceError(
            "Solver lost convergence before reaching Fs = 1.0 (last stable kh=" +
            lo_kh.to_string() +
            ")",
          ),
        )
      }
    }
    k_idx = k_idx + 1
  }
  if !bracketed {
    return Err(
      ConvergenceError(
        "Slope remains stable (Fs > 1.0) across the full pseudostatic range kh in [0, 0.95]",
      ),
    )
  }

  let residual = fn(kh : Double) -> Double {
    match eval_at_kh(kh) {
      Ok(an) => extract_method_fs(an, method_kind) - 1.0
      Err(_) => -1.0e6
    }
  }
  let (ky, iters) = match brent_root(residual, lo_kh, hi_kh, tol, 80) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let yield_an = match eval_at_kh(ky) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let fs_y = extract_method_fs(yield_an, method_kind)
  Ok({
    profile_name: profile.name,
    method_kind,
    static_fs,
    yield_kh: ky,
    kv_ratio,
    fs_at_yield: fs_y,
    already_unstable: false,
    iterations: iters,
    analysis_at_yield: yield_an,
  })
}

///|
/// Perform a water-table drawdown / phreatic-rise sensitivity sweep across elevation offsets `offsets_m` (meters).
/// Shifts each water-table vertex vertically by `offset_m` (clamped at ground elevation) and evaluates all 4 LEM methods + audit.
pub fn sweep_water_table(
  profile : SlopeProfile,
  circle : SlipCircle,
  offsets_m : Array[Double],
  num_slices~ : Int32 = 30,
) -> Result[DrawdownSweepResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if profile.water_table.length() < 2 {
    return Err(
      ValidationError(
        "sweep_water_table requires a profile with an active WATER_TABLE polyline",
      ),
    )
  }
  if offsets_m.length() == 0 {
    return Err(ValidationError("offsets_m must contain at least one offset"))
  }
  let sorted_offsets : Array[Double] = Array(capacity=offsets_m.length())
  for v in offsets_m {
    if !is_finite(v) {
      return Err(ValidationError("offsets_m contains non-finite value"))
    }
    sorted_offsets.push(v)
  }
  sort_doubles(sorted_offsets)

  let points : Array[DrawdownPoint] = Array(capacity=sorted_offsets.length())
  let mut monotone = true
  let mut has_prev = false
  let mut prev_spencer = 0.0

  for off in sorted_offsets {
    let shifted_wt : Array[Point2D] = Array(
      capacity=profile.water_table.length(),
    )
    for p in profile.water_table {
      let yg = eval_polyline(profile.ground, p.x)
      let y_new = p.y + off
      let y_clamped = if y_new > yg { yg } else { y_new }
      shifted_wt.push({ x: p.x, y: y_clamped, })
    }
    let shifted_prof : SlopeProfile = { ..profile, water_table: shifted_wt, }
    let an = match analyze_circle(shifted_prof, circle, num_slices~) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let cert = audit_analysis(shifted_prof, an)
    if has_prev && an.spencer.fs > prev_spencer + 1.0e-9 {
      monotone = false
    }
    has_prev = true
    prev_spencer = an.spencer.fs
    points.push({
      offset_m: off,
      total_pore_force_kn: an.discretization.total_pore_force_kn,
      fellenius_fs: an.fellenius.fs,
      bishop_fs: an.bishop.fs,
      janbu_fs: an.janbu.corrected_fs,
      spencer_fs: an.spencer.fs,
      spencer_theta_deg: an.spencer.theta_deg,
      certified: cert.certified,
    })
  }
  Ok({
    profile_name: profile.name,
    points,
    monotone_decreasing_with_rise: monotone,
  })
}

///|
fn extract_nc_method_fs(
  an : NonCircularAnalysis,
  method_kind : MethodKind,
) -> Double {
  match method_kind {
    JanbuSimplified => an.janbu.corrected_fs
    _ => an.spencer.fs
  }
}

///|
/// Solve for the Newmark sliding-block seismic yield acceleration `k_y` where `F_s(k_h = k_y) = 1.0`
/// along a general non-circular / composite piecewise-linear slip surface (`JanbuSimplified` or `Spencer`).
pub fn solve_yield_acceleration_noncircular(
  profile : SlopeProfile,
  slip_surface : Array[Point2D],
  method_kind~ : MethodKind = Spencer,
  num_slices~ : Int32 = 30,
  kv_ratio~ : Double = 0.0,
  tol~ : Double = 1.0e-11,
) -> Result[NonCircularYieldResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match method_kind {
    JanbuSimplified | Spencer => ()
    _ =>
      return Err(
        ValidationError(
          "solve_yield_acceleration_noncircular supports JanbuSimplified or Spencer",
        ),
      )
  }
  if !is_finite(kv_ratio) || kv_ratio.abs() > 0.45 {
    return Err(
      ValidationError("kv_ratio must be finite and within [-0.45, 0.45]"),
    )
  }
  let eval_at_kh = fn(kh : Double) -> Result[NonCircularAnalysis, SlopeError] {
    let p_kh : SlopeProfile = {
      ..profile,
      seismic: { kh, kv: kv_ratio * kh, },
    }
    analyze_noncircular(p_kh, slip_surface, num_slices~)
  }
  let static_an = match eval_at_kh(0.0) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let static_fs = extract_nc_method_fs(static_an, method_kind)
  if static_fs <= 1.0 {
    return Ok({
      profile_name: profile.name,
      method_kind,
      static_fs,
      yield_kh: 0.0,
      kv_ratio,
      fs_at_yield: static_fs,
      already_unstable: true,
      iterations: 0,
      analysis_at_yield: static_an,
    })
  }
  let mut lo_kh = 0.0
  let mut hi_kh = 0.0
  let mut bracketed = false
  let step = 0.05
  let mut k_idx = 1
  while k_idx <= 19 {
    let cand = step * k_idx.to_double()
    match eval_at_kh(cand) {
      Ok(an) => {
        let fs_c = extract_nc_method_fs(an, method_kind)
        if fs_c <= 1.0 {
          hi_kh = cand
          bracketed = true
          break
        }
        lo_kh = cand
      }
      Err(_) => {
        let mut sub_lo = lo_kh
        let mut sub_found = false
        for s_idx in 1..<=10 {
          let sub_cand = lo_kh + (cand - lo_kh) * (s_idx.to_double() / 10.0)
          match eval_at_kh(sub_cand) {
            Ok(an_s) => {
              let fs_s = extract_nc_method_fs(an_s, method_kind)
              if fs_s <= 1.0 {
                lo_kh = sub_lo
                hi_kh = sub_cand
                bracketed = true
                sub_found = true
                break
              }
              sub_lo = sub_cand
            }
            Err(_) => break
          }
        }
        if sub_found {
          break
        }
        return Err(
          ConvergenceError(
            "Non-circular solver lost convergence before reaching Fs = 1.0 (last stable kh=" +
            lo_kh.to_string() +
            ")",
          ),
        )
      }
    }
    k_idx = k_idx + 1
  }
  if !bracketed {
    return Err(
      ConvergenceError(
        "Non-circular slope remains stable (Fs > 1.0) across kh in [0, 0.95]",
      ),
    )
  }
  let residual = fn(kh : Double) -> Double {
    match eval_at_kh(kh) {
      Ok(an) => extract_nc_method_fs(an, method_kind) - 1.0
      Err(_) => -1.0e6
    }
  }
  let (ky, iters) = match brent_root(residual, lo_kh, hi_kh, tol, 80) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let yield_an = match eval_at_kh(ky) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let fs_y = extract_nc_method_fs(yield_an, method_kind)
  Ok({
    profile_name: profile.name,
    method_kind,
    static_fs,
    yield_kh: ky,
    kv_ratio,
    fs_at_yield: fs_y,
    already_unstable: false,
    iterations: iters,
    analysis_at_yield: yield_an,
  })
}

///|
/// Perform a water-table drawdown / phreatic-rise sensitivity sweep along a non-circular / composite slip surface.
pub fn sweep_water_table_noncircular(
  profile : SlopeProfile,
  slip_surface : Array[Point2D],
  offsets_m : Array[Double],
  num_slices~ : Int32 = 30,
) -> Result[NonCircularDrawdownSweepResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if profile.water_table.length() < 2 {
    return Err(
      ValidationError(
        "sweep_water_table_noncircular requires a profile with an active WATER_TABLE polyline",
      ),
    )
  }
  if offsets_m.length() == 0 {
    return Err(ValidationError("offsets_m must contain at least one offset"))
  }
  let sorted_offsets : Array[Double] = Array(capacity=offsets_m.length())
  for v in offsets_m {
    if !is_finite(v) {
      return Err(ValidationError("offsets_m contains non-finite value"))
    }
    sorted_offsets.push(v)
  }
  sort_doubles(sorted_offsets)

  let points : Array[NonCircularDrawdownPoint] = Array(
    capacity=sorted_offsets.length(),
  )
  let mut monotone = true
  let mut has_prev = false
  let mut prev_spencer = 0.0

  for off in sorted_offsets {
    let shifted_wt : Array[Point2D] = Array(
      capacity=profile.water_table.length(),
    )
    for p in profile.water_table {
      let yg = eval_polyline(profile.ground, p.x)
      let y_new = p.y + off
      let y_clamped = if y_new > yg { yg } else { y_new }
      shifted_wt.push({ x: p.x, y: y_clamped, })
    }
    let shifted_prof : SlopeProfile = { ..profile, water_table: shifted_wt, }
    let an = match
      analyze_noncircular(shifted_prof, slip_surface, num_slices~) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let cert = audit_noncircular(shifted_prof, an)
    if has_prev && an.spencer.fs > prev_spencer + 1.0e-9 {
      monotone = false
    }
    has_prev = true
    prev_spencer = an.spencer.fs
    points.push({
      offset_m: off,
      total_pore_force_kn: an.discretization.total_pore_force_kn,
      janbu_fs: an.janbu.corrected_fs,
      spencer_fs: an.spencer.fs,
      spencer_theta_deg: an.spencer.theta_deg,
      certified: cert.certified,
    })
  }
  Ok({
    profile_name: profile.name,
    points,
    monotone_decreasing_with_rise: monotone,
  })
}
