///|
/// Independently verify slice mass integration, physical normal-force positivity, Bishop `m_alpha`,
/// exact moment equilibrium, Spencer force-vs-moment closure & Cartesian vector balance, and cross-method sanity.
pub fn audit_analysis(
  profile : SlopeProfile,
  analysis : StabilityAnalysis,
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
    findings.push("Discretization contains zero slices")
  }

  // 1. Independent high-order (8-panel) slice weight re-integration check
  let mut indep_w = 0.0
  let mut slice_sum_w = 0.0
  for s in disc.slices {
    let (w8, _) = integrate_slice_weight(
      profile,
      disc.circle,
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
      "Slice weight integration drift vs 8-panel quadrature exceeds 0.1%: " +
      weight_rel_err.to_string(),
    )
  }
  if disc_sum_err > 1.0e-12 {
    findings.push(
      "Slice total_weight_kn disagrees with sum of slice weights: " +
      disc_sum_err.to_string(),
    )
  }

  // 2. Independent re-computation of Bishop moment equilibrium residual from slice forces
  let r = disc.circle.radius
  let yc = disc.circle.yc
  let mut indep_m_drv = disc.crack_water_force_kn * disc.crack_moment_arm_m
  let mut indep_bishop_m_res = 0.0
  let mut indep_bishop_min_ma = 1.0e30
  let mut indep_bishop_min_neff = 1.0e30
  let mut indep_bishop_sum_neff = 0.0
  let mut indep_bishop_neg_neff = 0.0
  let mut indep_bishop_noncohesive_tension = false
  let fb = analysis.bishop.fs
  if !is_finite(fb) || fb <= 0.0 {
    findings.push("Bishop F_s is non-finite or <= 0")
  } else {
    for s in disc.slices {
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      indep_m_drv = indep_m_drv +
        s.effective_vertical_kn * r * sin_a +
        s.seismic_horiz_kn * (yc - s.y_cg)
      let ma = cos_a + sin_a * tan_phi / fb
      if ma < indep_bishop_min_ma {
        indep_bishop_min_ma = ma
      }
      let n_eff = (
          s.effective_vertical_kn -
          s.pore_pressure_kpa * s.width -
          s.cohesion_kpa * s.base_length * sin_a / fb
        ) /
        ma
      if n_eff < indep_bishop_min_neff {
        indep_bishop_min_neff = n_eff
      }
      indep_bishop_sum_neff = indep_bishop_sum_neff + n_eff
      if n_eff < 0.0 {
        indep_bishop_neg_neff = indep_bishop_neg_neff + -n_eff
        if s.cohesion_kpa <= 1.0e-9 || sin_a <= 0.0 {
          indep_bishop_noncohesive_tension = true
        }
      }
      let s_avail = s.cohesion_kpa * s.base_length + n_eff * tan_phi
      indep_bishop_m_res = indep_bishop_m_res + r * s_avail
    }
  }
  let bishop_mom_res_rel = if indep_m_drv.abs() > 1.0e-9 &&
    is_finite(fb) &&
    fb > 0.0 {
    (indep_bishop_m_res / fb - indep_m_drv).abs() / indep_m_drv.abs()
  } else {
    1.0
  }
  if !is_finite(indep_m_drv) || indep_m_drv <= 1.0e-9 {
    findings.push("Independent driving moment M_drv is non-positive")
  }
  if !is_finite(indep_bishop_min_ma) || indep_bishop_min_ma < cfg.min_m_alpha {
    findings.push(
      "Bishop min m_alpha (" +
      indep_bishop_min_ma.to_string() +
      ") violates physical guard >= " +
      cfg.min_m_alpha.to_string(),
    )
  }
  if cfg.require_positive_net_normal {
    if !is_finite(indep_bishop_sum_neff) || indep_bishop_sum_neff <= 0.0 {
      findings.push("Bishop net effective normal force sum(N') <= 0")
    } else if indep_bishop_noncohesive_tension {
      findings.push(
        "Bishop effective normal force N' < 0 on a cohesionless or toe-zone slice",
      )
    } else if !is_finite(indep_bishop_neg_neff) ||
      indep_bishop_neg_neff / indep_bishop_sum_neff >
      cfg.max_cohesive_tension_ratio {
      findings.push(
        "Bishop cohesive crest tension exceeds allowed ratio (" +
        (indep_bishop_neg_neff / indep_bishop_sum_neff).to_string() +
        ")",
      )
    }
  }
  if cfg.require_all_slices_positive_normal &&
    (!is_finite(indep_bishop_min_neff) || indep_bishop_min_neff <= 0.0) {
    findings.push(
      "Bishop minimum effective normal force N' <= 0 (" +
      indep_bishop_min_neff.to_string() +
      " kN/m)",
    )
  }
  if !is_finite(bishop_mom_res_rel) ||
    bishop_mom_res_rel > cfg.max_moment_residual_rel {
    findings.push(
      "Bishop moment equilibrium residual (" +
      bishop_mom_res_rel.to_string() +
      ") exceeds tolerance " +
      cfg.max_moment_residual_rel.to_string(),
    )
  }

  // 2b. Independent re-verification of Janbu Simplified horizontal force balance and m_alpha guard
  let fj0 = analysis.janbu.uncorrected_fs
  if !is_finite(fj0) ||
    fj0 <= 0.0 ||
    !is_finite(analysis.janbu.corrected_fs) ||
    analysis.janbu.corrected_fs <= 0.0 {
    findings.push("Janbu F_0 or corrected F_s is non-finite or <= 0")
  } else {
    let mut j_hdrv = disc.crack_water_force_kn
    let mut j_num = 0.0
    let mut j_min_ma = 1.0e30
    for s in disc.slices {
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_a = @math.tan(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      j_hdrv = j_hdrv + s.effective_vertical_kn * tan_a + s.seismic_horiz_kn
      let ma = cos_a + sin_a * tan_phi / fj0
      if ma < j_min_ma {
        j_min_ma = ma
      }
      j_num = j_num +
        (
          s.cohesion_kpa * s.width +
          (s.effective_vertical_kn - s.pore_pressure_kpa * s.width) * tan_phi
        ) /
        (cos_a * ma)
    }
    let j_res_rel = if is_finite(j_hdrv) && j_hdrv.abs() > 1.0e-9 {
      (j_num / fj0 - j_hdrv).abs() / j_hdrv.abs()
    } else {
      1.0
    }
    if !is_finite(j_min_ma) || j_min_ma < cfg.min_m_alpha {
      findings.push(
        "Janbu min m_alpha (" +
        j_min_ma.to_string() +
        ") violates physical guard >= " +
        cfg.min_m_alpha.to_string(),
      )
    }
    if !is_finite(j_res_rel) || j_res_rel > cfg.max_force_residual_rel {
      findings.push(
        "Janbu horizontal force equilibrium residual (" +
        j_res_rel.to_string() +
        ") exceeds tolerance " +
        cfg.max_force_residual_rel.to_string(),
      )
    }
  }

  // 3. Independent re-verification of Spencer simultaneous force & moment equilibrium
  let sp = analysis.spencer
  let fs_s = sp.fs
  let theta_rad = sp.theta_deg * DEG_TO_RAD
  let top_idx = upslope_slice_index(disc)
  let mut sp_fx = disc.crack_water_force_kn
  let mut sp_fy = 0.0
  let mut sp_m_res = 0.0
  let mut sp_min_denom = 1.0e30
  let mut sp_min_neff = 1.0e30
  let mut sp_sum_neff = 0.0
  let mut sp_neg_neff = 0.0
  let mut sp_tension_slices = 0
  let mut sp_noncohesive_tension = false
  let mut sp_total_w = 0.0
  let sp_valid_inputs = is_finite(fs_s) && fs_s > 0.0 && is_finite(sp.theta_deg)
  if !sp_valid_inputs {
    findings.push("Spencer (F_s, theta) is non-finite or <= 0")
  } else {
    for i in 0..<n {
      let s = disc.slices[i]
      let sin_a = @math.sin(s.alpha_rad)
      let cos_a = @math.cos(s.alpha_rad)
      let tan_phi = @math.tan(s.friction_deg * DEG_TO_RAD)
      let diff = s.alpha_rad - theta_rad
      let cos_d = @math.cos(diff)
      let sin_d = @math.sin(diff)
      let denom = cos_d + sin_d * tan_phi / fs_s
      if denom < sp_min_denom {
        sp_min_denom = denom
      }
      let h_ext = s.seismic_horiz_kn +
        (if i == top_idx { disc.crack_water_force_kn } else { 0.0 })
      let drv_t = s.effective_vertical_kn * sin_a + h_ext * cos_a
      let res_avail = s.cohesion_kpa * s.base_length +
        (s.effective_vertical_kn * cos_a - h_ext * sin_a - s.pore_force_kn) *
        tan_phi
      let q_i = (drv_t - res_avail / fs_s) / denom
      let n_eff = s.effective_vertical_kn * cos_a -
        h_ext * sin_a -
        s.pore_force_kn +
        q_i * sin_d
      let n_tot = n_eff + s.pore_force_kn
      let s_mob = (s.cohesion_kpa * s.base_length + n_eff * tan_phi) / fs_s
      if n_eff < sp_min_neff {
        sp_min_neff = n_eff
      }
      sp_sum_neff = sp_sum_neff + n_eff
      if n_eff < 0.0 {
        sp_tension_slices = sp_tension_slices + 1
        sp_neg_neff = sp_neg_neff + -n_eff
        if s.cohesion_kpa <= 1.0e-9 || sin_a <= 0.0 {
          sp_noncohesive_tension = true
        }
      }
      sp_fx = sp_fx + n_tot * sin_a - s_mob * cos_a + s.seismic_horiz_kn
      sp_fy = sp_fy + n_tot * cos_a + s_mob * sin_a - s.effective_vertical_kn
      sp_m_res = sp_m_res + r * s_mob
      sp_total_w = sp_total_w + s.effective_vertical_kn.abs()
    }
  }
  let sp_w_scale = if sp_total_w > 1.0e-9 { sp_total_w } else { 1.0 }
  let sp_fx_rel = if sp_valid_inputs { sp_fx.abs() / sp_w_scale } else { 1.0 }
  let sp_fy_rel = if sp_valid_inputs { sp_fy.abs() / sp_w_scale } else { 1.0 }
  let sp_mom_rel = if sp_valid_inputs && indep_m_drv.abs() > 1.0e-9 {
    (sp_m_res - indep_m_drv).abs() / indep_m_drv.abs()
  } else {
    1.0
  }
  if sp_valid_inputs &&
    (!is_finite(sp_min_denom) || sp_min_denom < cfg.min_m_alpha) {
    findings.push(
      "Spencer min denominator (" +
      sp_min_denom.to_string() +
      ") violates physical guard >= " +
      cfg.min_m_alpha.to_string(),
    )
  }
  if !is_finite(sp.closure_gap) || sp.closure_gap > cfg.max_spencer_closure_gap {
    findings.push(
      "Spencer |F_f - F_m| closure gap (" +
      sp.closure_gap.to_string() +
      ") exceeds tolerance " +
      cfg.max_spencer_closure_gap.to_string(),
    )
  }
  if !is_finite(sp_fx_rel) || sp_fx_rel > cfg.max_force_residual_rel {
    findings.push(
      "Spencer horizontal force residual (" +
      sp_fx_rel.to_string() +
      ") exceeds tolerance " +
      cfg.max_force_residual_rel.to_string(),
    )
  }
  if !is_finite(sp_fy_rel) || sp_fy_rel > cfg.max_force_residual_rel {
    findings.push(
      "Spencer vertical force residual (" +
      sp_fy_rel.to_string() +
      ") exceeds tolerance " +
      cfg.max_force_residual_rel.to_string(),
    )
  }
  if !is_finite(sp_mom_rel) || sp_mom_rel > cfg.max_moment_residual_rel {
    findings.push(
      "Spencer moment residual (" +
      sp_mom_rel.to_string() +
      ") exceeds tolerance " +
      cfg.max_moment_residual_rel.to_string(),
    )
  }
  if cfg.require_positive_net_normal {
    if !is_finite(sp_sum_neff) || sp_sum_neff <= 0.0 {
      findings.push("Spencer net effective normal force sum(N') <= 0")
    } else if sp_noncohesive_tension {
      findings.push(
        "Spencer effective normal force N' < 0 on a cohesionless or toe-zone slice",
      )
    } else if !is_finite(sp_neg_neff) ||
      sp_neg_neff / sp_sum_neff > cfg.max_cohesive_tension_ratio {
      findings.push(
        "Spencer cohesive crest tension exceeds allowed ratio (" +
        (sp_neg_neff / sp_sum_neff).to_string() +
        ")",
      )
    }
  }
  if cfg.require_all_slices_positive_normal &&
    (!is_finite(sp_min_neff) || sp_min_neff <= 0.0) {
    findings.push(
      "Spencer minimum effective normal force N' <= 0 (" +
      sp_min_neff.to_string() +
      " kN/m)",
    )
  }

  // 4. Cross-method ordering & minimum design F_s gate
  if !is_finite(analysis.fellenius.fs) || analysis.fellenius.fs <= 0.0 {
    findings.push("Fellenius F_s is non-finite or <= 0")
  }
  let fell_le_bish = is_finite(analysis.fellenius.fs) &&
    is_finite(analysis.bishop.fs) &&
    analysis.fellenius.fs <= analysis.bishop.fs + 1.0e-6
  if cfg.require_fellenius_le_bishop && !fell_le_bish {
    findings.push(
      "Cross-method sanity failed: Fellenius (" +
      analysis.fellenius.fs.to_string() +
      ") > Bishop (" +
      analysis.bishop.fs.to_string() +
      ")",
    )
  }
  if cfg.min_required_fs > 0.0 &&
    (!is_finite(sp.fs) || sp.fs < cfg.min_required_fs) {
    findings.push(
      "Spencer F_s (" +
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
    bishop_min_m_alpha: indep_bishop_min_ma,
    bishop_min_effective_normal_kn: indep_bishop_min_neff,
    bishop_moment_residual_rel: bishop_mom_res_rel,
    spencer_min_effective_normal_kn: sp_min_neff,
    spencer_net_effective_normal_kn: sp_sum_neff,
    spencer_tension_slice_count: sp_tension_slices,
    spencer_closure_gap: sp.closure_gap,
    spencer_force_x_residual_rel: sp_fx_rel,
    spencer_force_y_residual_rel: sp_fy_rel,
    spencer_moment_residual_rel: sp_mom_rel,
    spencer_theta_deg: sp.theta_deg,
    fellenius_le_bishop: fell_le_bish,
    bishop_fs: analysis.bishop.fs,
    spencer_fs: sp.fs,
    canonical_sha256_hex: sha,
    findings,
  }
}

///|
/// Compare a baseline slope stability analysis against a remediated or modified slope snapshot.
/// `max_fs_drop` specifies the largest allowable decrease in Spencer `F_s` (`delta_spencer >= -max_fs_drop`) for gate pass.
pub fn diff_analyses(
  baseline_profile : SlopeProfile,
  baseline : StabilityAnalysis,
  modified_profile : SlopeProfile,
  modified : StabilityAnalysis,
  max_fs_drop~ : Double = 0.02,
  min_delta_fs~ : Double = -1.0e9,
) -> SlopeDiffReport {
  let sha_a = sha256_string_hex(serialize_slope(baseline_profile, units=SI))
  let sha_b = sha256_string_hex(serialize_slope(modified_profile, units=SI))
  let d_fell = modified.fellenius.fs - baseline.fellenius.fs
  let d_bish = modified.bishop.fs - baseline.bishop.fs
  let d_janbu = modified.janbu.corrected_fs - baseline.janbu.corrected_fs
  let d_spen = modified.spencer.fs - baseline.spencer.fs
  let d_spen_pct = if baseline.spencer.fs > 1.0e-9 {
    100.0 * d_spen / baseline.spencer.fs
  } else {
    0.0
  }
  let d_theta = modified.spencer.theta_deg - baseline.spencer.theta_deg
  let d_pore = modified.discretization.total_pore_force_kn -
    baseline.discretization.total_pore_force_kn
  let within = d_spen >= -max_fs_drop && d_spen >= min_delta_fs
  let summary = if d_spen > 1.0e-6 {
    "Stability improved: Spencer F_s increased by +" +
    d_spen.to_string() +
    " (+" +
    d_spen_pct.to_string() +
    "%)"
  } else if d_spen < -1.0e-6 {
    "Stability decreased: Spencer F_s changed by " +
    d_spen.to_string() +
    " (" +
    d_spen_pct.to_string() +
    "%)"
  } else {
    "Stability unchanged within floating-point tolerance"
  }
  {
    baseline_name: baseline_profile.name,
    modified_name: modified_profile.name,
    baseline_sha256_hex: sha_a,
    modified_sha256_hex: sha_b,
    delta_fellenius: d_fell,
    delta_bishop: d_bish,
    delta_janbu: d_janbu,
    delta_spencer: d_spen,
    delta_spencer_pct: d_spen_pct,
    delta_theta_deg: d_theta,
    delta_pore_force_kn: d_pore,
    baseline_spencer_fs: baseline.spencer.fs,
    modified_spencer_fs: modified.spencer.fs,
    baseline_bishop_fs: baseline.bishop.fs,
    modified_bishop_fs: modified.bishop.fs,
    within_gate: within,
    summary,
  }
}
