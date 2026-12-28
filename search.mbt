///|
/// Infer a physically scaled critical slip-circle search grid from a slope's ground profile.
pub fn default_search_bounds(profile : SlopeProfile) -> SearchBounds {
  let g = profile.ground
  let n = g.length()
  let mut x_min = g[0].x
  let mut x_max = g[0].x
  let mut y_min = g[0].y
  let mut y_max = g[0].y
  for p in g {
    if p.x < x_min {
      x_min = p.x
    }
    if p.x > x_max {
      x_max = p.x
    }
    if p.y < y_min {
      y_min = p.y
    }
    if p.y > y_max {
      y_max = p.y
    }
  }
  // Locate the main sloped segment(s) with largest vertical drop
  let mut face_x0 = x_min
  let mut face_x1 = x_max
  let mut max_dy = -1.0
  for i in 0..<(n - 1) {
    let dy = (g[i + 1].y - g[i].y).abs()
    if dy > max_dy {
      max_dy = dy
      face_x0 = g[i].x
      face_x1 = g[i + 1].x
    }
  }
  let h = if y_max - y_min > 1.0 { y_max - y_min } else { 10.0 }
  let face_mid = 0.5 * (face_x0 + face_x1)
  let face_w = if (face_x1 - face_x0).abs() > 1.0 {
    (face_x1 - face_x0).abs()
  } else {
    h
  }
  let left_higher = eval_polyline(g, face_x0) > eval_polyline(g, face_x1)
  // Center typically sits over the lower half of the slope face and well above crest
  let xc_min = if left_higher {
    face_mid - 0.1 * face_w
  } else {
    face_x0 - 0.45 * face_w
  }
  let xc_max = if left_higher {
    face_x1 + 0.45 * face_w
  } else {
    face_mid + 0.1 * face_w
  }
  let yc_min = y_max + 0.35 * h
  let yc_max = y_max + 2.4 * h
  let r_min = 0.75 * h
  let r_max = 3.6 * h
  {
    xc_min,
    xc_max,
    yc_min,
    yc_max,
    radius_min: r_min,
    radius_max: r_max,
    nx: 9,
    ny: 9,
    nr: 14,
    x_entry_min: None,
    x_entry_max: None,
    x_exit_min: None,
    x_exit_max: None,
  }
}

///|
fn slope_height(profile : SlopeProfile) -> Double {
  let mut y_min = profile.ground[0].y
  let mut y_max = profile.ground[0].y
  for p in profile.ground {
    if p.y < y_min {
      y_min = p.y
    }
    if p.y > y_max {
      y_max = p.y
    }
  }
  let h = y_max - y_min
  if h > 0.5 {
    h
  } else {
    1.0
  }
}

///|
fn check_entry_exit_bounds(
  disc : SliceDiscretization,
  bounds : SearchBounds,
) -> Bool {
  match bounds.x_entry_min {
    Some(v) => if disc.x_entry < v { return false }
    None => ()
  }
  match bounds.x_entry_max {
    Some(v) => if disc.x_entry > v { return false }
    None => ()
  }
  match bounds.x_exit_min {
    Some(v) => if disc.x_exit < v { return false }
    None => ()
  }
  match bounds.x_exit_max {
    Some(v) => if disc.x_exit > v { return false }
    None => ()
  }
  true
}

///|
/// Evaluate objective Factor of Safety for a trial circle with strict physical admissibility guards.
fn eval_trial_circle(
  profile : SlopeProfile,
  circle : SlipCircle,
  method_kind : MethodKind,
  bounds : SearchBounds,
  min_span : Double,
  min_depth : Double,
  num_slices : Int32,
) -> Double? {
  if !is_finite(circle.xc) ||
    !is_finite(circle.yc) ||
    !is_finite(circle.radius) ||
    circle.radius <= 0.5 {
    return None
  }
  let disc = match slice_circle(profile, circle, num_slices~) {
    Ok(d) => d
    Err(_) => return None
  }
  if (disc.x_entry - disc.x_exit).abs() < min_span ||
    disc.max_depth_m < min_depth {
    return None
  }
  if !check_entry_exit_bounds(disc, bounds) {
    return None
  }
  match method_kind {
    Fellenius =>
      match solve_fellenius(disc) {
        Ok(r) =>
          if is_finite(r.fs) &&
            r.fs > 0.05 &&
            r.min_effective_normal_kn >= -1.0e-3 {
            Some(r.fs)
          } else {
            None
          }
        Err(_) => None
      }
    BishopSimplified =>
      match solve_bishop(disc, tol=1.0e-9, max_iter=60) {
        Ok(r) =>
          if is_finite(r.fs) &&
            r.fs > 0.05 &&
            r.min_m_alpha >= 0.2 &&
            r.min_effective_normal_kn >= -1.0e-3 {
            Some(r.fs)
          } else {
            None
          }
        Err(_) => None
      }
    JanbuSimplified =>
      match solve_janbu(disc, tol=1.0e-9, max_iter=60) {
        Ok(r) =>
          if is_finite(r.corrected_fs) &&
            r.corrected_fs > 0.05 &&
            r.min_m_alpha >= 0.2 &&
            r.min_effective_normal_kn >= -1.0e-3 {
            Some(r.corrected_fs)
          } else {
            None
          }
        Err(_) => None
      }
    Spencer =>
      match solve_spencer(disc, tol=1.0e-8, max_iter=60) {
        Ok(r) =>
          if is_finite(r.fs) &&
            r.fs > 0.05 &&
            r.min_denominator >= 0.2 &&
            r.min_effective_normal_kn >= -1.0e-3 {
            Some(r.fs)
          } else {
            None
          }
        Err(_) => None
      }
  }
}

///|
/// 3D Nelder-Mead simplex optimizer over `(xc, yc, radius)` with box barrier around `bounds`.
fn nelder_mead_refine(
  profile : SlopeProfile,
  start : SlipCircle,
  step_x : Double,
  step_y : Double,
  step_r : Double,
  method_kind : MethodKind,
  bounds : SearchBounds,
  min_span : Double,
  min_depth : Double,
  num_slices : Int32,
  max_iter : Int32,
) -> (SlipCircle, Double, Int32) {
  let pad_x = 0.35 * (bounds.xc_max - bounds.xc_min).abs() + 2.0
  let pad_y = 0.35 * (bounds.yc_max - bounds.yc_min).abs() + 2.0
  let pad_r = 0.35 * (bounds.radius_max - bounds.radius_min).abs() + 2.0
  let lo_x = bounds.xc_min - pad_x
  let hi_x = bounds.xc_max + pad_x
  let lo_y = bounds.yc_min - pad_y
  let hi_y = bounds.yc_max + pad_y
  let lo_r = if bounds.radius_min - pad_r > 1.0 {
    bounds.radius_min - pad_r
  } else {
    1.0
  }
  let hi_r = bounds.radius_max + pad_r

  let eval_count : Ref[Int32] = Ref(0)
  let eval_pt = fn(v : FixedArray[Double]) -> Double {
    eval_count.val = eval_count.val + 1
    if v[0] < lo_x ||
      v[0] > hi_x ||
      v[1] < lo_y ||
      v[1] > hi_y ||
      v[2] < lo_r ||
      v[2] > hi_r {
      return 1.0e30
    }
    let circ : SlipCircle = { xc: v[0], yc: v[1], radius: v[2], }
    match
      eval_trial_circle(
        profile, circ, method_kind, bounds, min_span, min_depth, num_slices,
      ) {
      Some(fs) => fs
      None => 1.0e30
    }
  }

  let sx = if step_x > 0.2 { step_x } else { 0.5 }
  let sy = if step_y > 0.2 { step_y } else { 0.5 }
  let sr = if step_r > 0.2 { step_r } else { 0.5 }

  let simplex : FixedArray[FixedArray[Double]] = [
    [start.xc, start.yc, start.radius],
    [start.xc + sx, start.yc, start.radius],
    [start.xc, start.yc + sy, start.radius],
    [start.xc, start.yc, start.radius + sr],
  ]
  let fvals : FixedArray[Double] = [
    eval_pt(simplex[0]),
    eval_pt(simplex[1]),
    eval_pt(simplex[2]),
    eval_pt(simplex[3]),
  ]

  let sort_simplex = fn() {
    for i in 1..<4 {
      let kv = simplex[i]
      let kf = fvals[i]
      let mut j = i - 1
      while j >= 0 && fvals[j] > kf {
        simplex[j + 1] = simplex[j]
        fvals[j + 1] = fvals[j]
        j = j - 1
      }
      simplex[j + 1] = kv
      fvals[j + 1] = kf
    }
  }

  for _ in 0..<max_iter {
    sort_simplex()
    let spread = (fvals[3] - fvals[0]).abs()
    let mut max_dist = 0.0
    for i in 1..<4 {
      let d0 = (simplex[i][0] - simplex[0][0]).abs()
      let d1 = (simplex[i][1] - simplex[0][1]).abs()
      let d2 = (simplex[i][2] - simplex[0][2]).abs()
      let d = d0 + d1 + d2
      if d > max_dist {
        max_dist = d
      }
    }
    if spread < 1.0e-7 && max_dist < 1.0e-3 {
      break
    }

    // Centroid of best 3 vertices
    let cen : FixedArray[Double] = [
      (simplex[0][0] + simplex[1][0] + simplex[2][0]) / 3.0,
      (simplex[0][1] + simplex[1][1] + simplex[2][1]) / 3.0,
      (simplex[0][2] + simplex[1][2] + simplex[2][2]) / 3.0,
    ]
    // Reflection
    let xr : FixedArray[Double] = [
      cen[0] + (cen[0] - simplex[3][0]),
      cen[1] + (cen[1] - simplex[3][1]),
      cen[2] + (cen[2] - simplex[3][2]),
    ]
    let fr = eval_pt(xr)

    if fr < fvals[0] {
      // Expansion
      let xe : FixedArray[Double] = [
        cen[0] + 2.0 * (xr[0] - cen[0]),
        cen[1] + 2.0 * (xr[1] - cen[1]),
        cen[2] + 2.0 * (xr[2] - cen[2]),
      ]
      let fe = eval_pt(xe)
      if fe < fr {
        simplex[3] = xe
        fvals[3] = fe
      } else {
        simplex[3] = xr
        fvals[3] = fr
      }
    } else if fr < fvals[2] {
      simplex[3] = xr
      fvals[3] = fr
    } else {
      // Contraction
      let xc_pt : FixedArray[Double] = if fr < fvals[3] {
        [
          cen[0] + 0.5 * (xr[0] - cen[0]),
          cen[1] + 0.5 * (xr[1] - cen[1]),
          cen[2] + 0.5 * (xr[2] - cen[2]),
        ]
      } else {
        [
          cen[0] + 0.5 * (simplex[3][0] - cen[0]),
          cen[1] + 0.5 * (simplex[3][1] - cen[1]),
          cen[2] + 0.5 * (simplex[3][2] - cen[2]),
        ]
      }
      let fc = eval_pt(xc_pt)
      let target = if fr < fvals[3] { fr } else { fvals[3] }
      if fc < target {
        simplex[3] = xc_pt
        fvals[3] = fc
      } else {
        // Shrink toward best vertex
        for i in 1..<4 {
          let shrunk : FixedArray[Double] = [
            simplex[0][0] + 0.5 * (simplex[i][0] - simplex[0][0]),
            simplex[0][1] + 0.5 * (simplex[i][1] - simplex[0][1]),
            simplex[0][2] + 0.5 * (simplex[i][2] - simplex[0][2]),
          ]
          simplex[i] = shrunk
          fvals[i] = eval_pt(shrunk)
        }
      }
    }
  }
  sort_simplex()
  (
    { xc: simplex[0][0], yc: simplex[0][1], radius: simplex[0][2], },
    fvals[0],
    eval_count.val,
  )
}

///|
/// Search for the global critical slip circle using a 3D `(xc, yc, R)` grid sweep followed by Nelder-Mead simplex refinement.
pub fn search_critical_circle(
  profile : SlopeProfile,
  method_kind~ : MethodKind = BishopSimplified,
  bounds? : SearchBounds,
  num_slices~ : Int32 = 25,
  refine_nelder_mead~ : Bool = true,
) -> Result[CriticalSearchResult, SlopeError] {
  match validate_profile(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let b = match bounds {
    Some(custom) => custom
    None => default_search_bounds(profile)
  }
  if b.nx < 2 || b.ny < 2 || b.nr < 2 {
    return Err(
      ValidationError("SearchBounds requires nx >= 2, ny >= 2, nr >= 2"),
    )
  }
  if b.xc_max <= b.xc_min ||
    b.yc_max <= b.yc_min ||
    b.radius_max <= b.radius_min {
    return Err(
      ValidationError("SearchBounds max values must strictly exceed min values"),
    )
  }
  let h = slope_height(profile)
  let min_span = 0.25 * h
  let min_depth = 0.06 * h
  let dx = (b.xc_max - b.xc_min) / (b.nx - 1).to_double()
  let dy = (b.yc_max - b.yc_min) / (b.ny - 1).to_double()
  let dr = (b.radius_max - b.radius_min) / (b.nr - 1).to_double()

  let grid_points : Array[SearchGridPoint] = []
  let mut evaluated = 0
  let mut valid = 0
  let mut best_found = false
  let mut best_grid_fs = 1.0e30
  let mut best_grid_circle : SlipCircle = {
    xc: b.xc_min,
    yc: b.yc_min,
    radius: b.radius_min,
  }

  for ix in 0..<b.nx {
    let xc = b.xc_min + dx * ix.to_double()
    for iy in 0..<b.ny {
      let yc = b.yc_min + dy * iy.to_double()
      let mut pt_found = false
      let mut pt_best_fs = 1.0e30
      let mut pt_best_r = b.radius_min
      for ir in 0..<b.nr {
        let r = b.radius_min + dr * ir.to_double()
        evaluated = evaluated + 1
        let circ : SlipCircle = { xc, yc, radius: r, }
        match
          eval_trial_circle(
            profile, circ, method_kind, b, min_span, min_depth, num_slices,
          ) {
          Some(fs) => {
            valid = valid + 1
            if !pt_found || fs < pt_best_fs {
              pt_found = true
              pt_best_fs = fs
              pt_best_r = r
            }
            if !best_found || fs < best_grid_fs {
              best_found = true
              best_grid_fs = fs
              best_grid_circle = circ
            }
          }
          None => ()
        }
      }
      if pt_found {
        grid_points.push({
          xc,
          yc,
          best_radius: pt_best_r,
          best_fs: pt_best_fs,
        })
      }
    }
  }

  if !best_found {
    return Err(
      GeometryError(
        "Critical circle search found zero physically valid slip circles in search bounds",
      ),
    )
  }

  let mut crit_circle = best_grid_circle
  let mut crit_fs = best_grid_fs
  let mut refined_used = false
  let mut simplex_evals = 0

  if refine_nelder_mead {
    let (ref_circ, ref_fs, evals) = nelder_mead_refine(
      profile,
      best_grid_circle,
      0.65 * dx,
      0.65 * dy,
      0.65 * dr,
      method_kind,
      b,
      min_span,
      min_depth,
      num_slices,
      100,
    )
    simplex_evals = evals
    if ref_fs < best_grid_fs {
      // Confirm full 4-method analysis succeeds cleanly on refined circle
      match analyze_circle(profile, ref_circ, num_slices~) {
        Ok(an) =>
          if an.bishop.min_m_alpha >= 0.2 &&
            an.spencer.closure_gap < 1.0e-8 &&
            an.bishop.min_effective_normal_kn >= -1.0e-3 {
            crit_circle = ref_circ
            crit_fs = ref_fs
            refined_used = true
          }
        Err(_) => ()
      }
    }
  }

  let final_analysis = match analyze_circle(profile, crit_circle, num_slices~) {
    Ok(an) => an
    Err(_) =>
      match analyze_circle(profile, best_grid_circle, num_slices~) {
        Ok(an_g) => {
          crit_circle = best_grid_circle
          crit_fs = best_grid_fs
          refined_used = false
          an_g
        }
        Err(e) => return Err(e)
      }
  }
  let final_fs = match method_kind {
    Fellenius => final_analysis.fellenius.fs
    BishopSimplified => final_analysis.bishop.fs
    JanbuSimplified => final_analysis.janbu.corrected_fs
    Spencer => final_analysis.spencer.fs
  }
  let _ = crit_fs
  Ok({
    objective_method: method_kind,
    bounds: b,
    evaluated_circles: evaluated,
    valid_circles: valid,
    grid_best_circle: best_grid_circle,
    grid_best_fs: best_grid_fs,
    refined_used,
    simplex_evaluations: simplex_evals,
    critical_circle: crit_circle,
    critical_fs: final_fs,
    grid_points,
    analysis: final_analysis,
  })
}
