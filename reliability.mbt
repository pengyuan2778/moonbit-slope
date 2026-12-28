///|
/// High-precision complementary error function `erfc(x)` accurate to `< 1e-14` across all real `x`.
/// Uses cancellation-free series for `|x| <= 3.5` and continued fraction for `|x| > 3.5`.
fn erfc_exact(x : Double) -> Double {
  if x.is_nan() {
    return x
  }
  if x == 0.0 {
    return 1.0
  }
  let neg = x < 0.0
  let ax = if neg { -x } else { x }
  let inv_sqrt_pi = 0.56418958354775628694807945156077
  let res = if ax <= 3.5 {
    // erf(ax) = (2 / sqrt(pi)) * exp(-ax^2) * sum_{k=0..} (2^k * ax^(2k+1)) / (2k+1)!!
    let two_x2 = 2.0 * ax * ax
    let mut term = ax
    let mut sum = term
    for k in 1..<=80 {
      term = term * two_x2 / (2 * k + 1).to_double()
      sum = sum + term
      if term <= sum * 1.0e-16 {
        break
      }
    }
    let erf_val = 2.0 * inv_sqrt_pi * @math.exp(-ax * ax) * sum
    let c = 1.0 - erf_val
    if c < 0.0 {
      0.0
    } else {
      c
    }
  } else if ax > 27.0 {
    0.0
  } else {
    // Backward evaluation of Laplace continued fraction:
    // erfc(ax) = (exp(-ax^2) / sqrt(pi)) / (ax + (0.5 / (ax + (1.0 / (ax + ...)))))
    let mut cf = ax
    let mut k = 40
    while k >= 1 {
      cf = ax + 0.5 * k.to_double() / cf
      k = k - 1
    }
    inv_sqrt_pi * @math.exp(-ax * ax) / cf
  }
  if neg {
    2.0 - res
  } else {
    res
  }
}

///|
/// Standard normal cumulative distribution function `Phi(z) = P(Z <= z)` accurate to `< 1e-14`.
pub fn normal_cdf(z : Double) -> Double {
  let inv_sqrt2 = 0.70710678118654752440084436210485
  0.5 * erfc_exact(-z * inv_sqrt2)
}

///|
fn validate_uncertainties(
  profile : SlopeProfile,
  uncertainties : Array[LayerUncertainty],
) -> Result[Unit, SlopeError] {
  if uncertainties.length() == 0 {
    return Err(
      ValidationError(
        "Reliability analysis requires at least one LayerUncertainty entry",
      ),
    )
  }
  let m = profile.layers.length()
  for u in uncertainties {
    if u.layer_index < 0 || u.layer_index >= m {
      return Err(
        ValidationError(
          "LayerUncertainty layer_index out of range: " +
          u.layer_index.to_string(),
        ),
      )
    }
    if !is_finite(u.cov_cohesion) ||
      u.cov_cohesion < 0.0 ||
      u.cov_cohesion > 0.6 {
      return Err(ValidationError("cov_cohesion must be in [0, 0.6]"))
    }
    if !is_finite(u.cov_friction) ||
      u.cov_friction < 0.0 ||
      u.cov_friction > 0.4 {
      return Err(ValidationError("cov_friction must be in [0, 0.4]"))
    }
    if !is_finite(u.cov_unit_weight) ||
      u.cov_unit_weight < 0.0 ||
      u.cov_unit_weight > 0.25 {
      return Err(ValidationError("cov_unit_weight must be in [0, 0.25]"))
    }
    if !is_finite(u.cov_ru) || u.cov_ru < 0.0 || u.cov_ru > 0.5 {
      return Err(ValidationError("cov_ru must be in [0, 0.5]"))
    }
  }
  Ok(())
}

///|
fn solve_single_fs(
  profile : SlopeProfile,
  circle : SlipCircle,
  method_kind : MethodKind,
  num_slices : Int32,
) -> Result[Double, SlopeError] {
  let disc = match slice_circle(profile, circle, num_slices~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  match method_kind {
    Fellenius =>
      match solve_fellenius(disc) {
        Ok(r) => Ok(r.fs)
        Err(e) => Err(e)
      }
    BishopSimplified =>
      match solve_bishop(disc) {
        Ok(r) => Ok(r.fs)
        Err(e) => Err(e)
      }
    JanbuSimplified =>
      match solve_janbu(disc) {
        Ok(r) => Ok(r.corrected_fs)
        Err(e) => Err(e)
      }
    Spencer =>
      match solve_spencer(disc) {
        Ok(r) => Ok(r.fs)
        Err(e) => Err(e)
      }
  }
}

///|
fn replace_layer(
  layers : Array[SoilLayer],
  idx : Int32,
  updated : SoilLayer,
) -> Array[SoilLayer] {
  let out : Array[SoilLayer] = Array(capacity=layers.length())
  for i in 0..<layers.length() {
    if i == idx {
      out.push(updated)
    } else {
      out.push(layers[i])
    }
  }
  out
}

///|
/// First-Order Second-Moment (FOSM, Duncan 2000 Taylor-series `+-1 sigma` method) reliability analysis
/// computing normal & lognormal reliability indices (`beta`), failure probabilities (`P_f`), and variance shares.
pub fn analyze_reliability_fosm(
  profile : SlopeProfile,
  circle : SlipCircle,
  uncertainties : Array[LayerUncertainty],
  method_kind~ : MethodKind = BishopSimplified,
  num_slices~ : Int32 = 30,
) -> Result[FosmReliabilityResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_uncertainties(profile, uncertainties) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mean_fs = match
    solve_single_fs(profile, circle, method_kind, num_slices) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let raw_items : Array[
    (Int32, String, String, Double, Double, Double, Double, Double),
  ] = []
  let mut var_sum = 0.0

  for u in uncertainties {
    let idx = u.layer_index
    let base_l = profile.layers[idx]

    // 1. Cohesion c'
    if u.cov_cohesion > 0.0 && base_l.cohesion_kpa > 1.0e-9 {
      let sig = u.cov_cohesion * base_l.cohesion_kpa
      let c_plus = base_l.cohesion_kpa + sig
      let c_minus = if base_l.cohesion_kpa - sig > 0.0 {
        base_l.cohesion_kpa - sig
      } else {
        0.0
      }
      let p_plus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          cohesion_kpa: c_plus,
        }),
      }
      let p_minus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          cohesion_kpa: c_minus,
        }),
      }
      let fp = match solve_single_fs(p_plus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let fm = match solve_single_fs(p_minus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let half_df = 0.5 * (fp - fm)
      var_sum = var_sum + half_df * half_df
      raw_items.push(
        (
          idx,
          base_l.name,
          "cohesion_kpa",
          base_l.cohesion_kpa,
          sig,
          fp,
          fm,
          half_df,
        ),
      )
    }

    // 2. Friction angle phi'
    if u.cov_friction > 0.0 && base_l.friction_deg > 1.0e-9 {
      let sig = u.cov_friction * base_l.friction_deg
      let phi_plus = if base_l.friction_deg + sig < 80.0 {
        base_l.friction_deg + sig
      } else {
        80.0
      }
      let phi_minus = if base_l.friction_deg - sig > 0.0 {
        base_l.friction_deg - sig
      } else {
        0.0
      }
      let p_plus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          friction_deg: phi_plus,
        }),
      }
      let p_minus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          friction_deg: phi_minus,
        }),
      }
      let fp = match solve_single_fs(p_plus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let fm = match solve_single_fs(p_minus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let half_df = 0.5 * (fp - fm)
      var_sum = var_sum + half_df * half_df
      raw_items.push(
        (
          idx,
          base_l.name,
          "friction_deg",
          base_l.friction_deg,
          sig,
          fp,
          fm,
          half_df,
        ),
      )
    }

    // 3. Unit weight gamma (and coupled gamma_sat shifted proportionally)
    if u.cov_unit_weight > 0.0 && base_l.unit_weight_kn_m3 > 1.0e-9 {
      let sig = u.cov_unit_weight * base_l.unit_weight_kn_m3
      let sat_ratio = base_l.sat_unit_weight_kn_m3 / base_l.unit_weight_kn_m3
      let g_plus = base_l.unit_weight_kn_m3 + sig
      let g_minus = if base_l.unit_weight_kn_m3 - sig > 1.0 {
        base_l.unit_weight_kn_m3 - sig
      } else {
        1.0
      }
      let p_plus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          unit_weight_kn_m3: g_plus,
          sat_unit_weight_kn_m3: g_plus * sat_ratio,
        }),
      }
      let p_minus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, {
          ..base_l,
          unit_weight_kn_m3: g_minus,
          sat_unit_weight_kn_m3: g_minus * sat_ratio,
        }),
      }
      let fp = match solve_single_fs(p_plus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let fm = match solve_single_fs(p_minus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let half_df = 0.5 * (fp - fm)
      var_sum = var_sum + half_df * half_df
      raw_items.push(
        (
          idx,
          base_l.name,
          "unit_weight_kn_m3",
          base_l.unit_weight_kn_m3,
          sig,
          fp,
          fm,
          half_df,
        ),
      )
    }

    // 4. Pore pressure ratio r_u
    if u.cov_ru > 0.0 && base_l.ru > 1.0e-9 {
      let sig = u.cov_ru * base_l.ru
      let ru_plus = if base_l.ru + sig < 0.95 { base_l.ru + sig } else { 0.95 }
      let ru_minus = if base_l.ru - sig > 0.0 { base_l.ru - sig } else { 0.0 }
      let p_plus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, { ..base_l, ru: ru_plus, }),
      }
      let p_minus : SlopeProfile = {
        ..profile,
        layers: replace_layer(profile.layers, idx, { ..base_l, ru: ru_minus, }),
      }
      let fp = match solve_single_fs(p_plus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let fm = match solve_single_fs(p_minus, circle, method_kind, num_slices) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let half_df = 0.5 * (fp - fm)
      var_sum = var_sum + half_df * half_df
      raw_items.push((idx, base_l.name, "ru", base_l.ru, sig, fp, fm, half_df))
    }
  }

  if raw_items.length() == 0 || var_sum <= 1.0e-24 {
    return Err(
      ValidationError(
        "FOSM produced zero active uncertain parameters with non-zero variance",
      ),
    )
  }

  let std_fs = var_sum.sqrt()
  let cov_fs = std_fs / mean_fs
  let beta_normal = (mean_fs - 1.0) / std_fs
  let pf_normal = normal_cdf(-beta_normal)
  let ln_1_v2 = @math.ln(1.0 + cov_fs * cov_fs)
  let beta_lognormal = @math.ln(mean_fs / (1.0 + cov_fs * cov_fs).sqrt()) /
    ln_1_v2.sqrt()
  let pf_lognormal = normal_cdf(-beta_lognormal)

  let sensitivities : Array[FosmSensitivityItem] = Array(
    capacity=raw_items.length(),
  )
  for item in raw_items {
    let share = 100.0 * (item.7 * item.7) / var_sum
    sensitivities.push({
      layer_index: item.0,
      layer_name: item.1,
      parameter: item.2,
      mean_value: item.3,
      std_dev: item.4,
      fs_plus: item.5,
      fs_minus: item.6,
      delta_fs_half: item.7,
      variance_share_pct: share,
    })
  }

  Ok({
    profile_name: profile.name,
    method_kind,
    mean_fs,
    std_fs,
    cov_fs,
    beta_normal,
    pf_normal,
    beta_lognormal,
    pf_lognormal,
    sensitivities,
  })
}

///|
/// Deterministic SplitMix64 pseudorandom step (identical bit-for-bit across JS, Wasm-GC, and Native).
fn splitmix64_next(state : Ref[UInt64]) -> UInt64 {
  state.val = state.val + 0x9E3779B97F4A7C15UL
  let mut z = state.val
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Draw uniform double in `(0, 1)` from deterministic SplitMix64 state.
fn splitmix64_uniform01(state : Ref[UInt64]) -> Double {
  let u53 = splitmix64_next(state) >> 11
  let scale = 9007199254740992.0 // 2^53
  (u53.to_double() + 0.5) / scale
}

///|
/// Draw a standard normal variate `N(0, 1)` via Box-Muller transform.
fn splitmix64_normal(state : Ref[UInt64]) -> Double {
  let u1 = splitmix64_uniform01(state)
  let u2 = splitmix64_uniform01(state)
  (-2.0 * @math.ln(u1)).sqrt() * @math.cos(2.0 * PI * u2)
}

///|
/// Draw a strictly positive lognormal variate with exact mean `mu > 0` and coefficient of variation `cov > 0`.
fn sample_lognormal(state : Ref[UInt64], mu : Double, cov : Double) -> Double {
  if cov <= 0.0 || mu <= 0.0 {
    return mu
  }
  let s2 = @math.ln(1.0 + cov * cov)
  let s = s2.sqrt()
  let m_ln = @math.ln(mu) - 0.5 * s2
  @math.exp(m_ln + s * splitmix64_normal(state))
}

///|
/// Deterministic lognormal Monte Carlo probabilistic slope reliability simulation using SplitMix64 + Box-Muller.
/// Produces identical statistics across JS, Wasm-GC, and Native backends for any fixed `seed`.
pub fn analyze_reliability_mc(
  profile : SlopeProfile,
  circle : SlipCircle,
  uncertainties : Array[LayerUncertainty],
  method_kind~ : MethodKind = BishopSimplified,
  samples~ : Int32 = 200,
  seed~ : UInt64 = 20261228UL,
  num_slices~ : Int32 = 25,
) -> Result[MonteCarloReliabilityResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_uncertainties(profile, uncertainties) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if samples < 10 || samples > 5000 {
    return Err(ValidationError("Monte Carlo samples must be in [10, 5000]"))
  }
  let rng : Ref[UInt64] = Ref(seed)
  let fs_vals : Array[Double] = Array(capacity=samples)
  let mut failed_conv = 0

  for _ in 0..<samples {
    let cur_layers : Array[SoilLayer] = Array(capacity=profile.layers.length())
    for l in profile.layers {
      cur_layers.push(l)
    }
    for u in uncertainties {
      let idx = u.layer_index
      let b = cur_layers[idx]
      let c_s = if u.cov_cohesion > 0.0 && b.cohesion_kpa > 1.0e-9 {
        sample_lognormal(rng, b.cohesion_kpa, u.cov_cohesion)
      } else {
        b.cohesion_kpa
      }
      let phi_raw = if u.cov_friction > 0.0 && b.friction_deg > 1.0e-9 {
        sample_lognormal(rng, b.friction_deg, u.cov_friction)
      } else {
        b.friction_deg
      }
      let phi_s = if phi_raw > 79.0 { 79.0 } else { phi_raw }
      let gam_s = if u.cov_unit_weight > 0.0 && b.unit_weight_kn_m3 > 1.0e-9 {
        sample_lognormal(rng, b.unit_weight_kn_m3, u.cov_unit_weight)
      } else {
        b.unit_weight_kn_m3
      }
      let sat_ratio = b.sat_unit_weight_kn_m3 / b.unit_weight_kn_m3
      let ru_raw = if u.cov_ru > 0.0 && b.ru > 1.0e-9 {
        sample_lognormal(rng, b.ru, u.cov_ru)
      } else {
        b.ru
      }
      let ru_s = if ru_raw > 0.94 { 0.94 } else { ru_raw }
      cur_layers[idx] = {
        ..b,
        cohesion_kpa: c_s,
        friction_deg: phi_s,
        unit_weight_kn_m3: gam_s,
        sat_unit_weight_kn_m3: gam_s * sat_ratio,
        ru: ru_s,
      }
    }
    let trial : SlopeProfile = { ..profile, layers: cur_layers, }
    match solve_single_fs(trial, circle, method_kind, num_slices) {
      Ok(fs) =>
        if is_finite(fs) && fs > 0.0 {
          fs_vals.push(fs)
        } else {
          failed_conv = failed_conv + 1
        }
      Err(_) => failed_conv = failed_conv + 1
    }
  }

  let valid = fs_vals.length()
  if valid < 5 {
    return Err(
      ConvergenceError(
        "Monte Carlo reliability produced fewer than 5 converged realizations",
      ),
    )
  }
  sort_doubles(fs_vals)
  let mut sum = 0.0
  let mut fail_cnt = 0
  for v in fs_vals {
    sum = sum + v
    if v < 1.0 {
      fail_cnt = fail_cnt + 1
    }
  }
  let mean = sum / valid.to_double()
  let mut var_acc = 0.0
  for v in fs_vals {
    let d = v - mean
    var_acc = var_acc + d * d
  }
  let std = if valid > 1 {
    (var_acc / (valid - 1).to_double()).sqrt()
  } else {
    0.0
  }
  let quantile = fn(p : Double) -> Double {
    let pos = p * (valid - 1).to_double()
    let lo = pos.floor().to_int()
    let hi = if lo + 1 < valid { lo + 1 } else { valid - 1 }
    let frac = pos - lo.to_double()
    fs_vals[lo] + frac * (fs_vals[hi] - fs_vals[lo])
  }
  let pf = fail_cnt.to_double() / valid.to_double()
  let beta_emp = if std > 1.0e-12 { (mean - 1.0) / std } else { 0.0 }

  Ok({
    profile_name: profile.name,
    method_kind,
    seed,
    requested_samples: samples,
    valid_samples: valid,
    failed_convergence_samples: failed_conv,
    mean_fs: mean,
    std_fs: std,
    min_fs: fs_vals[0],
    p05_fs: quantile(0.05),
    p50_fs: quantile(0.50),
    p95_fs: quantile(0.95),
    max_fs: fs_vals[valid - 1],
    failure_count: fail_cnt,
    failure_probability: pf,
    beta_empirical: beta_emp,
  })
}
