///|
fn escape_xml(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 16)
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 38 {
      sb.write_string("&amp;")
    } else if c == 60 {
      sb.write_string("&lt;")
    } else if c == 62 {
      sb.write_string("&gt;")
    } else if c == 34 {
      sb.write_string("&quot;")
    } else if c == 39 {
      sb.write_string("&#39;")
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn fmt_fixed(v : Double, decimals : Int32) -> String {
  if !is_finite(v) {
    return "NaN"
  }
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let mut scale = 1.0
  for _ in 0..<decimals {
    scale = scale * 10.0
  }
  let rounded = (abs_v * scale + 0.5).floor()
  let int_part = (rounded / scale).floor().to_int64()
  let frac_val = (rounded - int_part.to_double() * scale).floor().to_int64()
  let sb = StringBuilder(capacity=24)
  if neg && (int_part > 0L || frac_val > 0L) {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  if decimals > 0 {
    sb.write_char('.')
    let frac_str = frac_val.to_string()
    let pad = decimals - frac_str.length()
    for _ in 0..<pad {
      sb.write_char('0')
    }
    sb.write_string(frac_str)
  }
  sb.to_string()
}

///|
fn fmt_sci(v : Double) -> String {
  if !is_finite(v) {
    return "NaN"
  }
  if v == 0.0 {
    return "0.00e+0"
  }
  let neg = v < 0.0
  let mut a = if neg { -v } else { v }
  let mut exp = 0
  while a >= 10.0 && exp < 308 {
    a = a / 10.0
    exp = exp + 1
  }
  while a < 1.0 && exp > -308 {
    a = a * 10.0
    exp = exp - 1
  }
  let sb = StringBuilder(capacity=16)
  if neg {
    sb.write_char('-')
  }
  sb.write_string(fmt_fixed(a, 2))
  sb.write_char('e')
  if exp >= 0 {
    sb.write_char('+')
  }
  sb.write_string(exp.to_string())
  sb.to_string()
}

///|
fn fs_heat_color(fs : Double, fs_min : Double, fs_max : Double) -> String {
  let span = if fs_max > fs_min + 1.0e-6 { fs_max - fs_min } else { 1.0 }
  let t0 = (fs - fs_min) / span
  let t = if t0 < 0.0 { 0.0 } else if t0 > 1.0 { 1.0 } else { t0 }
  // Red (#d93829) -> Amber (#eab308) -> Emerald (#16a34a)
  let (r, g, b) = if t < 0.5 {
    let u = t * 2.0
    (
      (217.0 + (234.0 - 217.0) * u).to_int(),
      (56.0 + (179.0 - 56.0) * u).to_int(),
      (41.0 + (8.0 - 41.0) * u).to_int(),
    )
  } else {
    let u = (t - 0.5) * 2.0
    (
      (234.0 + (22.0 - 234.0) * u).to_int(),
      (179.0 + (163.0 - 179.0) * u).to_int(),
      (8.0 + (74.0 - 8.0) * u).to_int(),
    )
  }
  "rgb(" + r.to_string() + "," + g.to_string() + "," + b.to_string() + ")"
}

///|
/// Render a 2D geotechnical slope cross-section SVG including multi-layer soil hatching, phreatic water table,
/// critical slip circle + slice dividers, optional `F_s` circle-center contour grid, and 4-method comparison bar.
pub fn render_cross_section_svg(
  profile : SlopeProfile,
  analysis : StabilityAnalysis,
  cert : SlopeAuditCertificate,
  search? : CriticalSearchResult,
  title~ : String = "",
) -> String {
  let w = 980.0
  let h = 620.0
  let plot_x = 64.0
  let plot_y = 66.0
  let plot_w = 886.0
  let plot_h = 398.0

  // Determine world bounding box across ground, circle center, slip arc, and optional search grid
  let mut wx_min = profile.ground[0].x
  let mut wx_max = profile.ground[0].x
  let mut wy_min = profile.ground[0].y
  let mut wy_max = profile.ground[0].y
  for p in profile.ground {
    if p.x < wx_min {
      wx_min = p.x
    }
    if p.x > wx_max {
      wx_max = p.x
    }
    if p.y < wy_min {
      wy_min = p.y
    }
    if p.y > wy_max {
      wy_max = p.y
    }
  }
  let circ = analysis.discretization.circle
  let lowest_arc_y = circ.yc - circ.radius
  if lowest_arc_y < wy_min {
    wy_min = lowest_arc_y
  }
  if circ.yc > wy_max {
    wy_max = circ.yc
  }
  if circ.xc < wx_min {
    wx_min = circ.xc
  }
  if circ.xc > wx_max {
    wx_max = circ.xc
  }
  for layer in profile.layers {
    for p in layer.top_boundary {
      if p.y < wy_min {
        wy_min = p.y
      }
    }
  }
  match search {
    Some(sr) =>
      for gp in sr.grid_points {
        if gp.xc < wx_min {
          wx_min = gp.xc
        }
        if gp.xc > wx_max {
          wx_max = gp.xc
        }
        if gp.yc > wy_max {
          wy_max = gp.yc
        }
      }
    None => ()
  }
  let raw_dx = if wx_max > wx_min { wx_max - wx_min } else { 10.0 }
  let raw_dy = if wy_max > wy_min { wy_max - wy_min } else { 10.0 }
  let world_x0 = wx_min - 0.04 * raw_dx
  let world_x1 = wx_max + 0.04 * raw_dx
  let world_y0 = wy_min - 0.14 * raw_dy
  let world_y1 = wy_max + 0.08 * raw_dy
  let span_x = world_x1 - world_x0
  let span_y = world_y1 - world_y0
  // Equal isotropic scaling (1:1 aspect ratio for circular slip arcs!)
  let sx = plot_w / span_x
  let sy = plot_h / span_y
  let scale = if sx < sy { sx } else { sy }
  let used_w = span_x * scale
  let used_h = span_y * scale
  let off_x = plot_x + 0.5 * (plot_w - used_w)
  let off_y = plot_y + 0.5 * (plot_h - used_h)

  let to_px = fn(x : Double) -> Double { off_x + (x - world_x0) * scale }
  let to_py = fn(y : Double) -> Double { off_y + (world_y1 - y) * scale }

  let heading = if title.length() > 0 { title } else { profile.name }
  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 980 620\" width=\"980\" height=\"620\" font-family=\"ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif\">\n",
  )
  sb.write_string("<defs>\n")
  // Geological hatch patterns
  sb.write_string(
    "  <pattern id=\"hatch0\" width=\"10\" height=\"10\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\"><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"10\" stroke=\"#5c4028\" stroke-opacity=\"0.18\" stroke-width=\"1.2\"/></pattern>\n",
  )
  sb.write_string(
    "  <pattern id=\"hatch1\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\"><line x1=\"0\" y1=\"4\" x2=\"8\" y2=\"4\" stroke=\"#3b2a1a\" stroke-opacity=\"0.24\" stroke-width=\"1\"/></pattern>\n",
  )
  sb.write_string(
    "  <pattern id=\"hatch2\" width=\"10\" height=\"10\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(-45)\"><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"10\" stroke=\"#1f2937\" stroke-opacity=\"0.22\" stroke-width=\"1.3\"/><line x1=\"0\" y1=\"0\" x2=\"10\" y2=\"0\" stroke=\"#1f2937\" stroke-opacity=\"0.14\" stroke-width=\"1\"/></pattern>\n",
  )
  sb.write_string(
    "  <clipPath id=\"plotClip\"><rect x=\"" +
    fmt_fixed(plot_x, 1) +
    "\" y=\"" +
    fmt_fixed(plot_y, 1) +
    "\" width=\"" +
    fmt_fixed(plot_w, 1) +
    "\" height=\"" +
    fmt_fixed(plot_h, 1) +
    "\"/></clipPath>\n",
  )
  sb.write_string("</defs>\n")

  // Outer card background
  sb.write_string(
    "<rect width=\"" +
    fmt_fixed(w, 0) +
    "\" height=\"" +
    fmt_fixed(h, 0) +
    "\" fill=\"#f8fafc\"/>\n",
  )
  // Header banner
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"980\" height=\"52\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"20\" y=\"24\" fill=\"#f8fafc\" font-size=\"16\" font-weight=\"700\">" +
    escape_xml(heading) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"20\" y=\"42\" fill=\"#94a3b8\" font-size=\"11\">moonbit-slope Limit Equilibrium Cross-Section | Spencer Fs=" +
    fmt_fixed(analysis.spencer.fs, 4) +
    " (theta=" +
    fmt_fixed(analysis.spencer.theta_deg, 2) +
    " deg) | Bishop Fs=" +
    fmt_fixed(analysis.bishop.fs, 4) +
    " | Slices=" +
    analysis.discretization.slices.length().to_string() +
    "</text>\n",
  )
  let badge_fill = if cert.certified { "#16a34a" } else { "#dc2626" }
  let badge_text = if cert.certified {
    "AUDIT CERTIFIED"
  } else {
    "AUDIT FAILED"
  }
  sb.write_string(
    "<rect x=\"820\" y=\"13\" width=\"140\" height=\"26\" rx=\"4\" fill=\"" +
    badge_fill +
    "\"/>\n",
  )
  sb.write_string(
    "<text x=\"890\" y=\"30\" text-anchor=\"middle\" fill=\"#ffffff\" font-size=\"11.5\" font-weight=\"700\">" +
    badge_text +
    "</text>\n",
  )

  // Plot frame & subtle background grid
  sb.write_string(
    "<rect x=\"" +
    fmt_fixed(plot_x, 1) +
    "\" y=\"" +
    fmt_fixed(plot_y, 1) +
    "\" width=\"" +
    fmt_fixed(plot_w, 1) +
    "\" height=\"" +
    fmt_fixed(plot_h, 1) +
    "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1.2\"/>\n",
  )
  for k in 0..<=6 {
    let frac = k.to_double() / 6.0
    let wx = world_x0 + frac * span_x
    let px = to_px(wx)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(px, 1) +
      "\" y1=\"" +
      fmt_fixed(plot_y, 1) +
      "\" x2=\"" +
      fmt_fixed(px, 1) +
      "\" y2=\"" +
      fmt_fixed(plot_y + plot_h, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"0.8\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(px, 1) +
      "\" y=\"" +
      fmt_fixed(plot_y + plot_h + 15.0, 1) +
      "\" text-anchor=\"middle\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(wx, 1) +
      " m</text>\n",
    )
  }
  for k in 0..<=5 {
    let frac = k.to_double() / 5.0
    let wy = world_y0 + frac * span_y
    let py = to_py(wy)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(plot_x, 1) +
      "\" y1=\"" +
      fmt_fixed(py, 1) +
      "\" x2=\"" +
      fmt_fixed(plot_x + plot_w, 1) +
      "\" y2=\"" +
      fmt_fixed(py, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"0.8\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(plot_x - 6.0, 1) +
      "\" y=\"" +
      fmt_fixed(py + 3.5, 1) +
      "\" text-anchor=\"end\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(wy, 1) +
      "</text>\n",
    )
  }

  // Clipped geological & slip-circle geometry group
  sb.write_string("<g clip-path=\"url(#plotClip)\">\n")

  // Sample dense x-grid across ground domain to draw exact non-overlapping multi-layer polygons
  let g_x0 = profile.ground[0].x
  let g_x1 = profile.ground[profile.ground.length() - 1].x
  let samples = 64
  let m = profile.layers.length()
  for k in 0..<m {
    let layer = profile.layers[k]
    let poly = StringBuilder(capacity=512)
    // Top edge left-to-right
    for j in 0..<=samples {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let zs = layer_interface_elevations(profile, x)
      let y_top = zs[k]
      poly.write_string(
        fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(y_top), 1) + " ",
      )
    }
    // Bottom edge right-to-left
    let mut j = samples
    while j >= 0 {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let zs = layer_interface_elevations(profile, x)
      let y_bot = if k + 1 < m { zs[k + 1] } else { world_y0 }
      poly.write_string(
        fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(y_bot), 1) + " ",
      )
      j = j - 1
    }
    let pts_str = poly.to_string()
    let hatch_id = "hatch" + (k % 3).to_string()
    sb.write_string(
      "  <polygon points=\"" +
      pts_str +
      "\" fill=\"" +
      layer.color_hex +
      "\" fill-opacity=\"0.75\" stroke=\"#64748b\" stroke-width=\"0.7\"/>\n",
    )
    sb.write_string(
      "  <polygon points=\"" +
      pts_str +
      "\" fill=\"url(#" +
      hatch_id +
      ")\"/>\n",
    )
  }

  // Phreatic water table overlay
  if profile.water_table.length() >= 2 {
    let wt_poly = StringBuilder(capacity=256)
    let wt_line = StringBuilder(capacity=256)
    for j in 0..<=samples {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let yg = eval_polyline(profile.ground, x)
      let yw_raw = eval_polyline(profile.water_table, x)
      let yw = if yw_raw < yg { yw_raw } else { yg }
      let pt = fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(yw), 1) + " "
      wt_line.write_string(pt)
      wt_poly.write_string(pt)
    }
    wt_poly.write_string(
      fmt_fixed(to_px(g_x1), 1) + "," + fmt_fixed(to_py(world_y0), 1) + " ",
    )
    wt_poly.write_string(
      fmt_fixed(to_px(g_x0), 1) + "," + fmt_fixed(to_py(world_y0), 1),
    )
    sb.write_string(
      "  <polygon points=\"" +
      wt_poly.to_string() +
      "\" fill=\"#0284c7\" fill-opacity=\"0.14\"/>\n",
    )
    sb.write_string(
      "  <polyline points=\"" +
      wt_line.to_string() +
      "\" fill=\"none\" stroke=\"#0284c7\" stroke-width=\"2.2\" stroke-dasharray=\"7,4\"/>\n",
    )
    // Water-table triangle symbol at midpoint
    let xm_wt = 0.5 * (g_x0 + g_x1)
    let ym_wt = eval_polyline(profile.water_table, xm_wt)
    let px_wt = to_px(xm_wt)
    let py_wt = to_py(ym_wt)
    sb.write_string(
      "  <polygon points=\"" +
      fmt_fixed(px_wt - 6.0, 1) +
      "," +
      fmt_fixed(py_wt - 10.0, 1) +
      " " +
      fmt_fixed(px_wt + 6.0, 1) +
      "," +
      fmt_fixed(py_wt - 10.0, 1) +
      " " +
      fmt_fixed(px_wt, 1) +
      "," +
      fmt_fixed(py_wt, 1) +
      "\" fill=\"#0284c7\"/>\n",
    )
  }

  // Ground surface bold contour
  let g_line = StringBuilder(capacity=256)
  for p in profile.ground {
    g_line.write_string(
      fmt_fixed(to_px(p.x), 1) + "," + fmt_fixed(to_py(p.y), 1) + " ",
    )
  }
  sb.write_string(
    "  <polyline points=\"" +
    g_line.to_string() +
    "\" fill=\"none\" stroke=\"#1e293b\" stroke-width=\"2.6\"/>\n",
  )

  // Surface surcharges (distributed load arrows)
  for sc in profile.surcharges {
    let sx0 = to_px(sc.x_start)
    let sx1 = to_px(sc.x_end)
    let sy0 = to_py(eval_polyline(profile.ground, sc.x_start))
    let sy1 = to_py(eval_polyline(profile.ground, sc.x_end))
    let sy_top = (if sy0 < sy1 { sy0 } else { sy1 }) - 20.0
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(sx0, 1) +
      "\" y1=\"" +
      fmt_fixed(sy_top, 1) +
      "\" x2=\"" +
      fmt_fixed(sx1, 1) +
      "\" y2=\"" +
      fmt_fixed(sy_top, 1) +
      "\" stroke=\"#b91c1c\" stroke-width=\"2\"/>\n",
    )
    for k in 0..<=4 {
      let fx = sc.x_start + (sc.x_end - sc.x_start) * (k.to_double() / 4.0)
      let ax = to_px(fx)
      let ay = to_py(eval_polyline(profile.ground, fx))
      sb.write_string(
        "  <line x1=\"" +
        fmt_fixed(ax, 1) +
        "\" y1=\"" +
        fmt_fixed(sy_top, 1) +
        "\" x2=\"" +
        fmt_fixed(ax, 1) +
        "\" y2=\"" +
        fmt_fixed(ay - 2.0, 1) +
        "\" stroke=\"#b91c1c\" stroke-width=\"1.4\"/>\n",
      )
    }
    sb.write_string(
      "  <text x=\"" +
      fmt_fixed(0.5 * (sx0 + sx1), 1) +
      "\" y=\"" +
      fmt_fixed(sy_top - 4.0, 1) +
      "\" text-anchor=\"middle\" fill=\"#b91c1c\" font-size=\"10\" font-weight=\"600\">" +
      escape_xml(sc.label) +
      " (" +
      fmt_fixed(sc.pressure_kpa, 1) +
      " kPa)</text>\n",
    )
  }

  // Optional F_s contour grid of trial circle centers
  match search {
    Some(sr) =>
      if sr.grid_points.length() > 0 {
        let mut f_lo = sr.grid_points[0].best_fs
        let mut f_hi = sr.grid_points[0].best_fs
        for gp in sr.grid_points {
          if gp.best_fs < f_lo {
            f_lo = gp.best_fs
          }
          if gp.best_fs > f_hi {
            f_hi = gp.best_fs
          }
        }
        for gp in sr.grid_points {
          let col = fs_heat_color(gp.best_fs, f_lo, f_hi)
          sb.write_string(
            "  <circle cx=\"" +
            fmt_fixed(to_px(gp.xc), 1) +
            "\" cy=\"" +
            fmt_fixed(to_py(gp.yc), 1) +
            "\" r=\"4.2\" fill=\"" +
            col +
            "\" fill-opacity=\"0.82\" stroke=\"#ffffff\" stroke-width=\"0.8\"/>\n",
          )
        }
      }
    None => ()
  }

  // Slice dividers and critical slip circle arc
  let disc = analysis.discretization
  let arc_pts = StringBuilder(capacity=512)
  for s in disc.slices {
    let px_l = to_px(s.x_left)
    let py_top_l = to_py(eval_polyline(profile.ground, s.x_left))
    let py_bot_l = to_py(circle_lower_y(circ, s.x_left))
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(px_l, 1) +
      "\" y1=\"" +
      fmt_fixed(py_top_l, 1) +
      "\" x2=\"" +
      fmt_fixed(px_l, 1) +
      "\" y2=\"" +
      fmt_fixed(py_bot_l, 1) +
      "\" stroke=\"#dc2626\" stroke-opacity=\"0.42\" stroke-width=\"0.9\"/>\n",
    )
    arc_pts.write_string(
      fmt_fixed(px_l, 1) + "," + fmt_fixed(py_bot_l, 1) + " ",
    )
  }
  if disc.slices.length() > 0 {
    let last = disc.slices[disc.slices.length() - 1]
    let px_r = to_px(last.x_right)
    let py_top_r = to_py(eval_polyline(profile.ground, last.x_right))
    let py_bot_r = to_py(circle_lower_y(circ, last.x_right))
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(px_r, 1) +
      "\" y1=\"" +
      fmt_fixed(py_top_r, 1) +
      "\" x2=\"" +
      fmt_fixed(px_r, 1) +
      "\" y2=\"" +
      fmt_fixed(py_bot_r, 1) +
      "\" stroke=\"#dc2626\" stroke-opacity=\"0.42\" stroke-width=\"0.9\"/>\n",
    )
    arc_pts.write_string(fmt_fixed(px_r, 1) + "," + fmt_fixed(py_bot_r, 1))
  }
  sb.write_string(
    "  <polyline points=\"" +
    arc_pts.to_string() +
    "\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"3.0\"/>\n",
  )

  // Radial spokes and circle center crosshair
  let cx_p = to_px(circ.xc)
  let cy_p = to_py(circ.yc)
  sb.write_string(
    "  <line x1=\"" +
    fmt_fixed(cx_p, 1) +
    "\" y1=\"" +
    fmt_fixed(cy_p, 1) +
    "\" x2=\"" +
    fmt_fixed(to_px(disc.x_entry), 1) +
    "\" y2=\"" +
    fmt_fixed(to_py(disc.y_entry), 1) +
    "\" stroke=\"#991b1b\" stroke-width=\"1.0\" stroke-dasharray=\"4,4\"/>\n",
  )
  sb.write_string(
    "  <line x1=\"" +
    fmt_fixed(cx_p, 1) +
    "\" y1=\"" +
    fmt_fixed(cy_p, 1) +
    "\" x2=\"" +
    fmt_fixed(to_px(disc.x_exit), 1) +
    "\" y2=\"" +
    fmt_fixed(to_py(disc.y_exit), 1) +
    "\" stroke=\"#991b1b\" stroke-width=\"1.0\" stroke-dasharray=\"4,4\"/>\n",
  )
  sb.write_string(
    "  <circle cx=\"" +
    fmt_fixed(cx_p, 1) +
    "\" cy=\"" +
    fmt_fixed(cy_p, 1) +
    "\" r=\"5.5\" fill=\"#dc2626\" stroke=\"#ffffff\" stroke-width=\"1.6\"/>\n",
  )
  sb.write_string(
    "  <text x=\"" +
    fmt_fixed(cx_p + 9.0, 1) +
    "\" y=\"" +
    fmt_fixed(cy_p + 4.0, 1) +
    "\" fill=\"#991b1b\" font-size=\"10.5\" font-weight=\"700\">C(" +
    fmt_fixed(circ.xc, 2) +
    ", " +
    fmt_fixed(circ.yc, 2) +
    ") R=" +
    fmt_fixed(circ.radius, 2) +
    " m</text>\n",
  )

  sb.write_string("</g>\n")

  // Bottom panel: 4-Method Factor of Safety Comparison Bars
  let bar_y0 = 494.0
  sb.write_string(
    "<rect x=\"20\" y=\"486\" width=\"940\" height=\"120\" rx=\"6\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "<text x=\"34\" y=\"506\" fill=\"#0f172a\" font-size=\"12\" font-weight=\"700\">Limit Equilibrium 4-Method Comparison (Factor of Safety Fs)</text>\n",
  )
  let methods : FixedArray[(String, Double, String)] = [
    ("Fellenius (OMS)", analysis.fellenius.fs, "#64748b"),
    ("Janbu Simplified (F0)", analysis.janbu.uncorrected_fs, "#f59e0b"),
    ("Janbu Corrected (f0*F0)", analysis.janbu.corrected_fs, "#d97706"),
    ("Bishop Simplified", analysis.bishop.fs, "#2563eb"),
    ("Spencer Rigorous", analysis.spencer.fs, "#0f766e"),
  ]
  let mut max_fs = 1.5
  for item in methods {
    if item.1 > max_fs {
      max_fs = item.1
    }
  }
  max_fs = max_fs * 1.12
  let max_bar_w = 560.0
  for idx in 0..<methods.length() {
    let (label, val, col) = methods[idx]
    let y = bar_y0 + 21.0 + idx.to_double() * 18.0
    let bw = val / max_fs * max_bar_w
    sb.write_string(
      "<text x=\"34\" y=\"" +
      fmt_fixed(y + 10.0, 1) +
      "\" fill=\"#334155\" font-size=\"10.8\">" +
      label +
      "</text>\n",
    )
    sb.write_string(
      "<rect x=\"205\" y=\"" +
      fmt_fixed(y, 1) +
      "\" width=\"" +
      fmt_fixed(bw, 1) +
      "\" height=\"12\" rx=\"2\" fill=\"" +
      col +
      "\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(212.0 + bw, 1) +
      "\" y=\"" +
      fmt_fixed(y + 10.0, 1) +
      "\" fill=\"#0f172a\" font-size=\"10.8\" font-weight=\"700\">" +
      fmt_fixed(val, 4) +
      "</text>\n",
    )
  }
  // Right-side summary box inside bottom panel
  sb.write_string(
    "<text x=\"800\" y=\"522\" fill=\"#475569\" font-size=\"10.2\">Spencer theta*: " +
    fmt_fixed(analysis.spencer.theta_deg, 3) +
    " deg</text>\n",
  )
  sb.write_string(
    "<text x=\"800\" y=\"539\" fill=\"#475569\" font-size=\"10.2\">|Ff - Fm|: " +
    fmt_sci(analysis.spencer.closure_gap) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"800\" y=\"556\" fill=\"#475569\" font-size=\"10.2\">Janbu f0: " +
    fmt_fixed(analysis.janbu.correction_f0, 4) +
    " (d/L=" +
    fmt_fixed(analysis.janbu.d_over_l, 3) +
    ")</text>\n",
  )
  sb.write_string(
    "<text x=\"800\" y=\"573\" fill=\"#475569\" font-size=\"10.2\">Bishop min m_a: " +
    fmt_fixed(analysis.bishop.min_m_alpha, 4) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"800\" y=\"590\" fill=\"#475569\" font-size=\"10.2\">Total W: " +
    fmt_fixed(analysis.discretization.total_weight_kn, 1) +
    " kN/m</text>\n",
  )

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render Spencer's Method force-equilibrium `F_f(theta)` vs moment-equilibrium `F_m(theta)` crossover SVG plot
/// directly from any `SpencerResult` (circular or non-circular).
pub fn render_spencer_result_svg(
  sp : SpencerResult,
  title~ : String = "",
) -> String {
  let px0 = 72.0
  let py0 = 56.0
  let pw = 560.0
  let ph = 240.0
  let mut t_min = -20.0
  let mut t_max = 40.0
  let mut f_min = sp.fs * 0.75
  let mut f_max = sp.fs * 1.25
  if sp.curve.length() > 0 {
    t_min = sp.curve[0].theta_deg
    t_max = sp.curve[0].theta_deg
    f_min = sp.curve[0].fs_force
    f_max = sp.curve[0].fs_force
    for pt in sp.curve {
      if pt.theta_deg < t_min {
        t_min = pt.theta_deg
      }
      if pt.theta_deg > t_max {
        t_max = pt.theta_deg
      }
      if pt.fs_force < f_min {
        f_min = pt.fs_force
      }
      if pt.fs_moment < f_min {
        f_min = pt.fs_moment
      }
      if pt.fs_force > f_max {
        f_max = pt.fs_force
      }
      if pt.fs_moment > f_max {
        f_max = pt.fs_moment
      }
    }
    // Clamp extreme asymptotes so crossover remains crisp
    let cap_hi = sp.fs * 1.65
    let cap_lo = sp.fs * 0.55
    if f_max > cap_hi {
      f_max = cap_hi
    }
    if f_min < cap_lo {
      f_min = cap_lo
    }
  }
  let t_span = if t_max > t_min + 1.0 { t_max - t_min } else { 10.0 }
  let f_span = if f_max > f_min + 0.05 { f_max - f_min } else { 0.5 }
  let map_x = fn(t : Double) -> Double { px0 + (t - t_min) / t_span * pw }
  let map_y = fn(f : Double) -> Double {
    let clamped = if f < f_min { f_min } else if f > f_max { f_max } else { f }
    py0 + (f_max - clamped) / f_span * ph
  }
  let heading = if title.length() > 0 {
    title
  } else {
    "Spencer (1967) Force vs Moment Equilibrium Crossover"
  }
  let sb = StringBuilder(capacity=4096)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 680 350\" width=\"680\" height=\"350\" font-family=\"ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif\">\n",
  )
  sb.write_string("<rect width=\"680\" height=\"350\" fill=\"#ffffff\"/>\n")
  sb.write_string(
    "<text x=\"72\" y=\"30\" fill=\"#0f172a\" font-size=\"14\" font-weight=\"700\">" +
    escape_xml(heading) +
    "</text>\n",
  )
  sb.write_string(
    "<rect x=\"72\" y=\"56\" width=\"560\" height=\"240\" fill=\"#f8fafc\" stroke=\"#cbd5e1\" stroke-width=\"1.2\"/>\n",
  )
  for k in 0..<=5 {
    let frac = k.to_double() / 5.0
    let fv = f_min + frac * f_span
    let py = map_y(fv)
    sb.write_string(
      "<line x1=\"72\" y1=\"" +
      fmt_fixed(py, 1) +
      "\" x2=\"632\" y2=\"" +
      fmt_fixed(py, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"0.9\"/>\n",
    )
    sb.write_string(
      "<text x=\"65\" y=\"" +
      fmt_fixed(py + 3.5, 1) +
      "\" text-anchor=\"end\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(fv, 2) +
      "</text>\n",
    )
    let tv = t_min + frac * t_span
    let px = map_x(tv)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(px, 1) +
      "\" y1=\"56\" x2=\"" +
      fmt_fixed(px, 1) +
      "\" y2=\"296\" stroke=\"#e2e8f0\" stroke-width=\"0.9\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(px, 1) +
      "\" y=\"313\" text-anchor=\"middle\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(tv, 0) +
      " deg</text>\n",
    )
  }
  let ff_pts = StringBuilder(capacity=512)
  let fm_pts = StringBuilder(capacity=512)
  for pt in sp.curve {
    let x = fmt_fixed(map_x(pt.theta_deg), 1)
    ff_pts.write_string(x + "," + fmt_fixed(map_y(pt.fs_force), 1) + " ")
    fm_pts.write_string(x + "," + fmt_fixed(map_y(pt.fs_moment), 1) + " ")
  }
  sb.write_string(
    "<polyline points=\"" +
    ff_pts.to_string() +
    "\" fill=\"none\" stroke=\"#d97706\" stroke-width=\"2.4\"/>\n",
  )
  sb.write_string(
    "<polyline points=\"" +
    fm_pts.to_string() +
    "\" fill=\"none\" stroke=\"#0f766e\" stroke-width=\"2.4\"/>\n",
  )
  let sx_star = map_x(sp.theta_deg)
  let sy_star = map_y(sp.fs)
  sb.write_string(
    "<line x1=\"" +
    fmt_fixed(sx_star, 1) +
    "\" y1=\"56\" x2=\"" +
    fmt_fixed(sx_star, 1) +
    "\" y2=\"296\" stroke=\"#dc2626\" stroke-dasharray=\"4,3\" stroke-width=\"1.1\"/>\n",
  )
  sb.write_string(
    "<circle cx=\"" +
    fmt_fixed(sx_star, 1) +
    "\" cy=\"" +
    fmt_fixed(sy_star, 1) +
    "\" r=\"5.5\" fill=\"#dc2626\" stroke=\"#ffffff\" stroke-width=\"1.6\"/>\n",
  )
  sb.write_string(
    "<text x=\"" +
    fmt_fixed(sx_star + 8.0, 1) +
    "\" y=\"" +
    fmt_fixed(sy_star - 8.0, 1) +
    "\" fill=\"#991b1b\" font-size=\"11\" font-weight=\"700\">Fs=" +
    fmt_fixed(sp.fs, 4) +
    ", theta*=" +
    fmt_fixed(sp.theta_deg, 2) +
    " deg</text>\n",
  )
  // Legend
  sb.write_string(
    "<line x1=\"76\" y1=\"334\" x2=\"98\" y2=\"334\" stroke=\"#d97706\" stroke-width=\"2.5\"/>\n",
  )
  sb.write_string(
    "<text x=\"104\" y=\"338\" fill=\"#334155\" font-size=\"11\">Ff(theta) Force Equilibrium</text>\n",
  )
  sb.write_string(
    "<line x1=\"280\" y1=\"334\" x2=\"302\" y2=\"334\" stroke=\"#0f766e\" stroke-width=\"2.5\"/>\n",
  )
  sb.write_string(
    "<text x=\"308\" y=\"338\" fill=\"#334155\" font-size=\"11\">Fm(theta) Moment Equilibrium</text>\n",
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render Spencer's Method force-equilibrium `F_f(theta)` vs moment-equilibrium `F_m(theta)` crossover SVG plot.
pub fn render_spencer_curve_svg(
  analysis : StabilityAnalysis,
  title~ : String = "",
) -> String {
  render_spencer_result_svg(analysis.spencer, title~)
}

///|
/// Render a 2D geotechnical cross-section SVG for an arbitrary non-circular / composite piecewise-linear slip surface,
/// including multi-layer soil hatching, phreatic water table, surface surcharges, composite slip polyline vertices,
/// vertical slice dividers, and Janbu/Spencer/GLE comparison bars.
pub fn render_noncircular_section_svg(
  profile : SlopeProfile,
  analysis : NonCircularAnalysis,
  cert : SlopeAuditCertificate,
  gle? : MorgensternPriceResult,
  title~ : String = "",
) -> String {
  let w = 980.0
  let h = 620.0
  let plot_x = 64.0
  let plot_y = 66.0
  let plot_w = 886.0
  let plot_h = 398.0

  let mut wx_min = profile.ground[0].x
  let mut wx_max = profile.ground[0].x
  let mut wy_min = profile.ground[0].y
  let mut wy_max = profile.ground[0].y
  for p in profile.ground {
    if p.x < wx_min {
      wx_min = p.x
    }
    if p.x > wx_max {
      wx_max = p.x
    }
    if p.y < wy_min {
      wy_min = p.y
    }
    if p.y > wy_max {
      wy_max = p.y
    }
  }
  for p in analysis.discretization.slip_surface {
    if p.x < wx_min {
      wx_min = p.x
    }
    if p.x > wx_max {
      wx_max = p.x
    }
    if p.y < wy_min {
      wy_min = p.y
    }
    if p.y > wy_max {
      wy_max = p.y
    }
  }
  for layer in profile.layers {
    for p in layer.top_boundary {
      if p.y < wy_min {
        wy_min = p.y
      }
    }
  }
  let raw_dx = if wx_max > wx_min { wx_max - wx_min } else { 10.0 }
  let raw_dy = if wy_max > wy_min { wy_max - wy_min } else { 10.0 }
  let world_x0 = wx_min - 0.04 * raw_dx
  let world_x1 = wx_max + 0.04 * raw_dx
  let world_y0 = wy_min - 0.16 * raw_dy
  let world_y1 = wy_max + 0.14 * raw_dy
  let span_x = world_x1 - world_x0
  let span_y = world_y1 - world_y0
  let sx = plot_w / span_x
  let sy = plot_h / span_y
  let scale = if sx < sy { sx } else { sy }
  let used_w = span_x * scale
  let used_h = span_y * scale
  let off_x = plot_x + 0.5 * (plot_w - used_w)
  let off_y = plot_y + 0.5 * (plot_h - used_h)
  let to_px = fn(x : Double) -> Double { off_x + (x - world_x0) * scale }
  let to_py = fn(y : Double) -> Double { off_y + (world_y1 - y) * scale }

  let heading = if title.length() > 0 { title } else { profile.name }
  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 980 620\" width=\"980\" height=\"620\" font-family=\"ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif\">\n",
  )
  sb.write_string("<defs>\n")
  sb.write_string(
    "  <pattern id=\"hatch0\" width=\"10\" height=\"10\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\"><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"10\" stroke=\"#5c4028\" stroke-opacity=\"0.18\" stroke-width=\"1.2\"/></pattern>\n",
  )
  sb.write_string(
    "  <pattern id=\"hatch1\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\"><line x1=\"0\" y1=\"4\" x2=\"8\" y2=\"4\" stroke=\"#3b2a1a\" stroke-opacity=\"0.24\" stroke-width=\"1\"/></pattern>\n",
  )
  sb.write_string(
    "  <pattern id=\"hatch2\" width=\"10\" height=\"10\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(-45)\"><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"10\" stroke=\"#1f2937\" stroke-opacity=\"0.22\" stroke-width=\"1.3\"/><line x1=\"0\" y1=\"0\" x2=\"10\" y2=\"0\" stroke=\"#1f2937\" stroke-opacity=\"0.14\" stroke-width=\"1\"/></pattern>\n",
  )
  sb.write_string(
    "  <clipPath id=\"plotClipNC\"><rect x=\"" +
    fmt_fixed(plot_x, 1) +
    "\" y=\"" +
    fmt_fixed(plot_y, 1) +
    "\" width=\"" +
    fmt_fixed(plot_w, 1) +
    "\" height=\"" +
    fmt_fixed(plot_h, 1) +
    "\"/></clipPath>\n",
  )
  sb.write_string("</defs>\n")
  sb.write_string(
    "<rect width=\"" +
    fmt_fixed(w, 0) +
    "\" height=\"" +
    fmt_fixed(h, 0) +
    "\" fill=\"#f8fafc\"/>\n",
  )
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"980\" height=\"52\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"20\" y=\"24\" fill=\"#f8fafc\" font-size=\"16\" font-weight=\"700\">" +
    escape_xml(heading) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"20\" y=\"42\" fill=\"#94a3b8\" font-size=\"11\">moonbit-slope Non-Circular Composite Slip | Spencer Fs=" +
    fmt_fixed(analysis.spencer.fs, 4) +
    " (theta*=" +
    fmt_fixed(analysis.spencer.theta_deg, 2) +
    " deg) | Janbu f0*F0=" +
    fmt_fixed(analysis.janbu.corrected_fs, 4) +
    " | Vertices=" +
    analysis.discretization.slip_surface.length().to_string() +
    "</text>\n",
  )
  let badge_fill = if cert.certified { "#16a34a" } else { "#dc2626" }
  let badge_text = if cert.certified {
    "AUDIT CERTIFIED"
  } else {
    "AUDIT FAILED"
  }
  sb.write_string(
    "<rect x=\"820\" y=\"13\" width=\"140\" height=\"26\" rx=\"4\" fill=\"" +
    badge_fill +
    "\"/>\n",
  )
  sb.write_string(
    "<text x=\"890\" y=\"30\" text-anchor=\"middle\" fill=\"#ffffff\" font-size=\"11.5\" font-weight=\"700\">" +
    badge_text +
    "</text>\n",
  )

  sb.write_string(
    "<rect x=\"" +
    fmt_fixed(plot_x, 1) +
    "\" y=\"" +
    fmt_fixed(plot_y, 1) +
    "\" width=\"" +
    fmt_fixed(plot_w, 1) +
    "\" height=\"" +
    fmt_fixed(plot_h, 1) +
    "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1.2\"/>\n",
  )
  for k in 0..<=6 {
    let frac = k.to_double() / 6.0
    let wx = world_x0 + frac * span_x
    let px = to_px(wx)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(px, 1) +
      "\" y1=\"" +
      fmt_fixed(plot_y, 1) +
      "\" x2=\"" +
      fmt_fixed(px, 1) +
      "\" y2=\"" +
      fmt_fixed(plot_y + plot_h, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"0.8\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(px, 1) +
      "\" y=\"" +
      fmt_fixed(plot_y + plot_h + 15.0, 1) +
      "\" text-anchor=\"middle\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(wx, 1) +
      " m</text>\n",
    )
  }
  for k in 0..<=5 {
    let frac = k.to_double() / 5.0
    let wy = world_y0 + frac * span_y
    let py = to_py(wy)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(plot_x, 1) +
      "\" y1=\"" +
      fmt_fixed(py, 1) +
      "\" x2=\"" +
      fmt_fixed(plot_x + plot_w, 1) +
      "\" y2=\"" +
      fmt_fixed(py, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"0.8\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(plot_x - 6.0, 1) +
      "\" y=\"" +
      fmt_fixed(py + 3.5, 1) +
      "\" text-anchor=\"end\" fill=\"#475569\" font-size=\"10\">" +
      fmt_fixed(wy, 1) +
      "</text>\n",
    )
  }

  sb.write_string("<g clip-path=\"url(#plotClipNC)\">\n")
  let g_x0 = profile.ground[0].x
  let g_x1 = profile.ground[profile.ground.length() - 1].x
  let samples = 64
  let m_layers = profile.layers.length()
  for k in 0..<m_layers {
    let layer = profile.layers[k]
    let poly = StringBuilder(capacity=512)
    for j in 0..<=samples {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let zs = layer_interface_elevations(profile, x)
      poly.write_string(
        fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(zs[k]), 1) + " ",
      )
    }
    let mut j = samples
    while j >= 0 {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let zs = layer_interface_elevations(profile, x)
      let y_bot = if k + 1 < m_layers { zs[k + 1] } else { world_y0 }
      poly.write_string(
        fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(y_bot), 1) + " ",
      )
      j = j - 1
    }
    let pts_str = poly.to_string()
    let hatch_id = "hatch" + (k % 3).to_string()
    sb.write_string(
      "  <polygon points=\"" +
      pts_str +
      "\" fill=\"" +
      layer.color_hex +
      "\" fill-opacity=\"0.75\" stroke=\"#64748b\" stroke-width=\"0.7\"/>\n",
    )
    sb.write_string(
      "  <polygon points=\"" +
      pts_str +
      "\" fill=\"url(#" +
      hatch_id +
      ")\"/>\n",
    )
  }

  if profile.water_table.length() >= 2 {
    let wt_poly = StringBuilder(capacity=256)
    let wt_line = StringBuilder(capacity=256)
    for j in 0..<=samples {
      let x = g_x0 + (g_x1 - g_x0) * (j.to_double() / samples.to_double())
      let yg = eval_polyline(profile.ground, x)
      let yw_raw = eval_polyline(profile.water_table, x)
      let yw = if yw_raw < yg { yw_raw } else { yg }
      let pt = fmt_fixed(to_px(x), 1) + "," + fmt_fixed(to_py(yw), 1) + " "
      wt_line.write_string(pt)
      wt_poly.write_string(pt)
    }
    wt_poly.write_string(
      fmt_fixed(to_px(g_x1), 1) + "," + fmt_fixed(to_py(world_y0), 1) + " ",
    )
    wt_poly.write_string(
      fmt_fixed(to_px(g_x0), 1) + "," + fmt_fixed(to_py(world_y0), 1),
    )
    sb.write_string(
      "  <polygon points=\"" +
      wt_poly.to_string() +
      "\" fill=\"#0284c7\" fill-opacity=\"0.14\"/>\n",
    )
    sb.write_string(
      "  <polyline points=\"" +
      wt_line.to_string() +
      "\" fill=\"none\" stroke=\"#0284c7\" stroke-width=\"2.2\" stroke-dasharray=\"7,4\"/>\n",
    )
  }

  let g_line = StringBuilder(capacity=256)
  for p in profile.ground {
    g_line.write_string(
      fmt_fixed(to_px(p.x), 1) + "," + fmt_fixed(to_py(p.y), 1) + " ",
    )
  }
  sb.write_string(
    "  <polyline points=\"" +
    g_line.to_string() +
    "\" fill=\"none\" stroke=\"#1e293b\" stroke-width=\"2.6\"/>\n",
  )

  for sc in profile.surcharges {
    let sx0 = to_px(sc.x_start)
    let sx1 = to_px(sc.x_end)
    let sy0 = to_py(eval_polyline(profile.ground, sc.x_start))
    let sy1 = to_py(eval_polyline(profile.ground, sc.x_end))
    let sy_top = (if sy0 < sy1 { sy0 } else { sy1 }) - 20.0
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(sx0, 1) +
      "\" y1=\"" +
      fmt_fixed(sy_top, 1) +
      "\" x2=\"" +
      fmt_fixed(sx1, 1) +
      "\" y2=\"" +
      fmt_fixed(sy_top, 1) +
      "\" stroke=\"#b91c1c\" stroke-width=\"2\"/>\n",
    )
    sb.write_string(
      "  <text x=\"" +
      fmt_fixed(0.5 * (sx0 + sx1), 1) +
      "\" y=\"" +
      fmt_fixed(sy_top - 4.0, 1) +
      "\" text-anchor=\"middle\" fill=\"#b91c1c\" font-size=\"10\" font-weight=\"600\">" +
      escape_xml(sc.label) +
      " (" +
      fmt_fixed(sc.pressure_kpa, 1) +
      " kPa)</text>\n",
    )
  }

  // Non-circular slice dividers and composite piecewise-linear slip polyline
  let disc = analysis.discretization
  for s in disc.slices {
    let px_l = to_px(s.x_left)
    let py_top_l = to_py(eval_polyline(profile.ground, s.x_left))
    let py_bot_l = to_py(eval_polyline(disc.slip_surface, s.x_left))
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(px_l, 1) +
      "\" y1=\"" +
      fmt_fixed(py_top_l, 1) +
      "\" x2=\"" +
      fmt_fixed(px_l, 1) +
      "\" y2=\"" +
      fmt_fixed(py_bot_l, 1) +
      "\" stroke=\"#dc2626\" stroke-opacity=\"0.42\" stroke-width=\"0.9\"/>\n",
    )
  }
  if disc.slices.length() > 0 {
    let last = disc.slices[disc.slices.length() - 1]
    let px_r = to_px(last.x_right)
    let py_top_r = to_py(eval_polyline(profile.ground, last.x_right))
    let py_bot_r = to_py(eval_polyline(disc.slip_surface, last.x_right))
    sb.write_string(
      "  <line x1=\"" +
      fmt_fixed(px_r, 1) +
      "\" y1=\"" +
      fmt_fixed(py_top_r, 1) +
      "\" x2=\"" +
      fmt_fixed(px_r, 1) +
      "\" y2=\"" +
      fmt_fixed(py_bot_r, 1) +
      "\" stroke=\"#dc2626\" stroke-opacity=\"0.42\" stroke-width=\"0.9\"/>\n",
    )
  }
  let slip_line = StringBuilder(capacity=256)
  for p in disc.slip_surface {
    slip_line.write_string(
      fmt_fixed(to_px(p.x), 1) + "," + fmt_fixed(to_py(p.y), 1) + " ",
    )
  }
  sb.write_string(
    "  <polyline points=\"" +
    slip_line.to_string() +
    "\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"3.2\"/>\n",
  )
  for p in disc.slip_surface {
    sb.write_string(
      "  <circle cx=\"" +
      fmt_fixed(to_px(p.x), 1) +
      "\" cy=\"" +
      fmt_fixed(to_py(p.y), 1) +
      "\" r=\"4.0\" fill=\"#dc2626\" stroke=\"#ffffff\" stroke-width=\"1.4\"/>\n",
    )
  }
  sb.write_string("</g>\n")

  // Bottom panel: Non-Circular Method Comparison Bars
  let bar_y0 = 494.0
  sb.write_string(
    "<rect x=\"20\" y=\"486\" width=\"940\" height=\"120\" rx=\"6\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "<text x=\"34\" y=\"506\" fill=\"#0f172a\" font-size=\"12\" font-weight=\"700\">Non-Circular Composite Slip Comparison (Factor of Safety Fs)</text>\n",
  )
  let methods : Array[(String, Double, String)] = [
    ("Janbu Simplified (F0)", analysis.janbu.uncorrected_fs, "#f59e0b"),
    ("Janbu Corrected (f0*F0)", analysis.janbu.corrected_fs, "#d97706"),
    ("Spencer Rigorous", analysis.spencer.fs, "#0f766e"),
  ]
  match gle {
    Some(mp) =>
      methods.push(
        (
          "Morgenstern-Price (" + mp.interslice_fn.label() + ")",
          mp.fs,
          "#2563eb",
        ),
      )
    None => ()
  }
  let mut max_fs = 1.5
  for item in methods {
    if item.1 > max_fs {
      max_fs = item.1
    }
  }
  max_fs = max_fs * 1.12
  let max_bar_w = 540.0
  for idx in 0..<methods.length() {
    let (label, val, col) = methods[idx]
    let y = bar_y0 + 23.0 + idx.to_double() * 21.0
    let bw = val / max_fs * max_bar_w
    sb.write_string(
      "<text x=\"34\" y=\"" +
      fmt_fixed(y + 10.0, 1) +
      "\" fill=\"#334155\" font-size=\"10.8\">" +
      label +
      "</text>\n",
    )
    sb.write_string(
      "<rect x=\"225\" y=\"" +
      fmt_fixed(y, 1) +
      "\" width=\"" +
      fmt_fixed(bw, 1) +
      "\" height=\"13\" rx=\"2\" fill=\"" +
      col +
      "\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(232.0 + bw, 1) +
      "\" y=\"" +
      fmt_fixed(y + 10.5, 1) +
      "\" fill=\"#0f172a\" font-size=\"10.8\" font-weight=\"700\">" +
      fmt_fixed(val, 4) +
      "</text>\n",
    )
  }
  sb.write_string(
    "<text x=\"795\" y=\"522\" fill=\"#475569\" font-size=\"10.2\">Spencer theta*: " +
    fmt_fixed(analysis.spencer.theta_deg, 3) +
    " deg</text>\n",
  )
  sb.write_string(
    "<text x=\"795\" y=\"539\" fill=\"#475569\" font-size=\"10.2\">|Ff - Fm|: " +
    fmt_sci(analysis.spencer.closure_gap) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"795\" y=\"556\" fill=\"#475569\" font-size=\"10.2\">Origin inv err: " +
    fmt_sci(analysis.moment_origin_invariance_err) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"795\" y=\"573\" fill=\"#475569\" font-size=\"10.2\">Janbu f0: " +
    fmt_fixed(analysis.janbu.correction_f0, 4) +
    " (d/L=" +
    fmt_fixed(analysis.janbu.d_over_l, 3) +
    ")</text>\n",
  )
  sb.write_string(
    "<text x=\"795\" y=\"590\" fill=\"#475569\" font-size=\"10.2\">Total W: " +
    fmt_fixed(disc.total_weight_kn, 1) +
    " kN/m</text>\n",
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a self-contained offline HTML5 engineering report for a non-circular / composite slip surface analysis.
pub fn render_noncircular_report_html(
  profile : SlopeProfile,
  analysis : NonCircularAnalysis,
  cert : SlopeAuditCertificate,
  gle? : MorgensternPriceResult,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 { title } else { profile.name }
  let section_svg = match gle {
    Some(mp) =>
      render_noncircular_section_svg(
        profile,
        analysis,
        cert,
        gle=mp,
        title=heading,
      )
    None =>
      render_noncircular_section_svg(profile, analysis, cert, title=heading)
  }
  let spencer_svg = render_spencer_result_svg(
    analysis.spencer,
    title="Non-Circular Spencer (1967/1973) Force vs Moment Equilibrium",
  )
  let sb = StringBuilder(capacity=16384)
  sb.write_string("<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n")
  sb.write_string("<meta charset=\"utf-8\"/>\n")
  sb.write_string(
    "<title>" +
    escape_xml(heading) +
    " — Non-Circular Stability Report</title>\n",
  )
  sb.write_string(
    "<style>body{font-family:ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#f1f5f9;color:#0f172a;margin:0;padding:24px;}main{max-width:1040px;margin:0 auto;background:#fff;border-radius:10px;box-shadow:0 4px 20px rgba(15,23,42,.08);padding:28px;}h1{margin:0 0 6px;font-size:22px;}h2{margin:24px 0 10px;font-size:16px;border-bottom:1px solid #e2e8f0;padding-bottom:6px;}.meta{color:#475569;font-size:13px;margin-bottom:18px;}.kpis{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin:16px 0;}.kpi{background:#f8fafc;border:1px solid #cbd5e1;border-radius:8px;padding:12px;}.kpi .lbl{font-size:11px;color:#64748b;text-transform:uppercase;}.kpi .val{font-size:20px;font-weight:700;margin-top:4px;}.ok{color:#15803d;}.fail{color:#b91c1c;}table{width:100%;border-collapse:collapse;font-size:12.5px;margin-top:10px;}th,td{border:1px solid #e2e8f0;padding:6px 8px;text-align:right;}th:first-child,td:first-child{text-align:left;}th{background:#f8fafc;color:#334155;}.svgbox{overflow-x:auto;margin:14px 0;text-align:center;}code{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:11.5px;background:#f1f5f9;padding:2px 5px;border-radius:4px;}</style>\n",
  )
  sb.write_string("</head>\n<body>\n<main>\n")
  sb.write_string("<h1>" + escape_xml(heading) + "</h1>\n")
  sb.write_string(
    "<div class=\"meta\">Generated offline by <strong>moonbit-slope</strong> (Non-Circular Composite Limit Equilibrium Engine) | Canonical SHA-256: <code>" +
    cert.canonical_sha256_hex +
    "</code></div>\n",
  )
  sb.write_string("<div class=\"kpis\">\n")
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Spencer Rigorous Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.spencer.fs, 4) +
    "</div><div>theta* = " +
    fmt_fixed(analysis.spencer.theta_deg, 2) +
    " deg</div></div>\n",
  )
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Janbu Corrected Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.janbu.corrected_fs, 4) +
    "</div><div>F0=" +
    fmt_fixed(analysis.janbu.uncorrected_fs, 4) +
    ", f0=" +
    fmt_fixed(analysis.janbu.correction_f0, 3) +
    "</div></div>\n",
  )
  match gle {
    Some(mp) =>
      sb.write_string(
        "  <div class=\"kpi\"><div class=\"lbl\">Morgenstern-Price (" +
        mp.interslice_fn.label() +
        ")</div><div class=\"val\">" +
        fmt_fixed(mp.fs, 4) +
        "</div><div>lambda* = " +
        fmt_fixed(mp.lambda, 4) +
        "</div></div>\n",
      )
    None =>
      sb.write_string(
        "  <div class=\"kpi\"><div class=\"lbl\">Moment Origin Invariance</div><div class=\"val\">" +
        fmt_sci(analysis.moment_origin_invariance_err) +
        "</div><div>Shifted (+100 m, +50 m)</div></div>\n",
      )
  }
  let status_cls = if cert.certified { "ok" } else { "fail" }
  let status_lbl = if cert.certified { "CERTIFIED" } else { "FAILED" }
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Equilibrium Audit</div><div class=\"val " +
    status_cls +
    "\">" +
    status_lbl +
    "</div><div>|Ff-Fm|=" +
    fmt_sci(cert.spencer_closure_gap) +
    "</div></div>\n",
  )
  sb.write_string("</div>\n")

  sb.write_string("<h2>1. Non-Circular Composite Slip Cross-Section</h2>\n")
  sb.write_string("<div class=\"svgbox\">\n" + section_svg + "</div>\n")
  sb.write_string("<h2>2. Spencer (1967/1973) Force-vs-Moment Closure</h2>\n")
  sb.write_string("<div class=\"svgbox\">\n" + spencer_svg + "</div>\n")

  sb.write_string("<h2>Independent Equilibrium Audit Certificate</h2>\n")
  sb.write_string(
    "<table><tr><th>Verification Check</th><th>Measured Value</th></tr>\n",
  )
  sb.write_string(
    "<tr><td>8-Panel Independent Weight Relative Drift</td><td>" +
    fmt_sci(cert.independent_weight_rel_err) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer |F_f - F_m| Closure Gap</td><td>" +
    fmt_sci(cert.spencer_closure_gap) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer Horizontal / Vertical Force Residual</td><td>" +
    fmt_sci(cert.spencer_force_x_residual_rel) +
    " / " +
    fmt_sci(cert.spencer_force_y_residual_rel) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Moment Origin Translation Invariance Error (+100 m, +50 m)</td><td>" +
    fmt_sci(analysis.moment_origin_invariance_err) +
    "</td></tr>\n",
  )
  sb.write_string("</table>\n")
  sb.write_string("</main>\n</body>\n</html>\n")
  sb.to_string()
}

///|
/// Render a self-contained offline HTML5 geotechnical slope stability engineering report.
pub fn render_report_html(
  profile : SlopeProfile,
  analysis : StabilityAnalysis,
  cert : SlopeAuditCertificate,
  search? : CriticalSearchResult,
  diff? : SlopeDiffReport,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 { title } else { profile.name }
  let section_svg = match search {
    Some(sr) =>
      render_cross_section_svg(
        profile,
        analysis,
        cert,
        search=sr,
        title=heading,
      )
    None => render_cross_section_svg(profile, analysis, cert, title=heading)
  }
  let spencer_svg = render_spencer_curve_svg(analysis)
  let sb = StringBuilder(capacity=16384)
  sb.write_string("<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n")
  sb.write_string("<meta charset=\"utf-8\"/>\n")
  sb.write_string(
    "<title>" +
    escape_xml(heading) +
    " — Geotechnical Stability Report</title>\n",
  )
  sb.write_string(
    "<style>body{font-family:ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#f1f5f9;color:#0f172a;margin:0;padding:24px;}main{max-width:1040px;margin:0 auto;background:#fff;border-radius:10px;box-shadow:0 4px 20px rgba(15,23,42,.08);padding:28px;}h1{margin:0 0 6px;font-size:22px;}h2{margin:24px 0 10px;font-size:16px;border-bottom:1px solid #e2e8f0;padding-bottom:6px;}.meta{color:#475569;font-size:13px;margin-bottom:18px;}.kpis{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin:16px 0;}.kpi{background:#f8fafc;border:1px solid #cbd5e1;border-radius:8px;padding:12px;}.kpi .lbl{font-size:11px;color:#64748b;text-transform:uppercase;}.kpi .val{font-size:20px;font-weight:700;margin-top:4px;}.ok{color:#15803d;}.fail{color:#b91c1c;}table{width:100%;border-collapse:collapse;font-size:12.5px;margin-top:10px;}th,td{border:1px solid #e2e8f0;padding:6px 8px;text-align:right;}th:first-child,td:first-child{text-align:left;}th{background:#f8fafc;color:#334155;}.svgbox{overflow-x:auto;margin:14px 0;text-align:center;}code{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:11.5px;background:#f1f5f9;padding:2px 5px;border-radius:4px;}</style>\n",
  )
  sb.write_string("</head>\n<body>\n<main>\n")
  sb.write_string("<h1>" + escape_xml(heading) + "</h1>\n")
  sb.write_string(
    "<div class=\"meta\">Generated offline by <strong>moonbit-slope</strong> (pure MoonBit 1.0 Limit Equilibrium Engine) | Canonical SHA-256: <code>" +
    cert.canonical_sha256_hex +
    "</code></div>\n",
  )

  // KPI strip
  sb.write_string("<div class=\"kpis\">\n")
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Spencer Rigorous Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.spencer.fs, 4) +
    "</div><div>theta* = " +
    fmt_fixed(analysis.spencer.theta_deg, 2) +
    " deg</div></div>\n",
  )
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Bishop Simplified Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.bishop.fs, 4) +
    "</div><div>min m_alpha = " +
    fmt_fixed(analysis.bishop.min_m_alpha, 3) +
    "</div></div>\n",
  )
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Janbu Corrected Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.janbu.corrected_fs, 4) +
    "</div><div>F0=" +
    fmt_fixed(analysis.janbu.uncorrected_fs, 4) +
    ", f0=" +
    fmt_fixed(analysis.janbu.correction_f0, 3) +
    "</div></div>\n",
  )
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Fellenius (OMS) Fs</div><div class=\"val\">" +
    fmt_fixed(analysis.fellenius.fs, 4) +
    "</div><div>M_drv=" +
    fmt_fixed(analysis.fellenius.driving_moment_knm, 1) +
    " kN*m</div></div>\n",
  )
  let status_cls = if cert.certified { "ok" } else { "fail" }
  let status_lbl = if cert.certified { "CERTIFIED" } else { "FAILED" }
  sb.write_string(
    "  <div class=\"kpi\"><div class=\"lbl\">Equilibrium Audit</div><div class=\"val " +
    status_cls +
    "\">" +
    status_lbl +
    "</div><div>|Ff-Fm|=" +
    fmt_sci(cert.spencer_closure_gap) +
    "</div></div>\n",
  )
  sb.write_string("</div>\n")

  // Cross-section SVG
  sb.write_string(
    "<h2>1. Slope Cross-Section &amp; Critical Slip Circle</h2>\n",
  )
  sb.write_string("<div class=\"svgbox\">\n" + section_svg + "</div>\n")

  // Spencer crossover SVG
  sb.write_string("<h2>2. Spencer (1967) Force-vs-Moment Closure</h2>\n")
  sb.write_string("<div class=\"svgbox\">\n" + spencer_svg + "</div>\n")

  // Optional Remediation Diff
  match diff {
    Some(d) => {
      sb.write_string(
        "<h2>3. Remediation Snapshot Comparison (Diff Gate)</h2>\n",
      )
      sb.write_string("<p><strong>" + escape_xml(d.summary) + "</strong></p>\n")
      sb.write_string(
        "<table><tr><th>Metric</th><th>Baseline</th><th>Modified</th><th>Delta</th></tr>\n",
      )
      sb.write_string(
        "<tr><td>Spencer Rigorous Fs</td><td>" +
        fmt_fixed(d.baseline_spencer_fs, 4) +
        "</td><td>" +
        fmt_fixed(d.modified_spencer_fs, 4) +
        "</td><td>" +
        fmt_fixed(d.delta_spencer, 4) +
        " (" +
        fmt_fixed(d.delta_spencer_pct, 2) +
        "%)</td></tr>\n",
      )
      sb.write_string(
        "<tr><td>Bishop Simplified Fs</td><td>" +
        fmt_fixed(d.baseline_bishop_fs, 4) +
        "</td><td>" +
        fmt_fixed(d.modified_bishop_fs, 4) +
        "</td><td>" +
        fmt_fixed(d.delta_bishop, 4) +
        "</td></tr>\n",
      )
      sb.write_string(
        "<tr><td>Delta Total Pore Force (kN/m)</td><td>-</td><td>-</td><td>" +
        fmt_fixed(d.delta_pore_force_kn, 2) +
        "</td></tr>\n",
      )
      sb.write_string("</table>\n")
    }
    None => ()
  }

  // Soil strata table
  sb.write_string("<h2>Soil Strata Parameters (Normalized SI)</h2>\n")
  sb.write_string(
    "<table><tr><th>Layer</th><th>Cohesion c' (kPa)</th><th>Friction phi' (deg)</th><th>Unit Weight gamma (kN/m^3)</th><th>Sat. Weight gamma_sat (kN/m^3)</th><th>Pore Ratio r_u</th></tr>\n",
  )
  for l in profile.layers {
    sb.write_string(
      "<tr><td>" +
      escape_xml(l.name) +
      "</td><td>" +
      fmt_fixed(l.cohesion_kpa, 3) +
      "</td><td>" +
      fmt_fixed(l.friction_deg, 2) +
      "</td><td>" +
      fmt_fixed(l.unit_weight_kn_m3, 3) +
      "</td><td>" +
      fmt_fixed(l.sat_unit_weight_kn_m3, 3) +
      "</td><td>" +
      fmt_fixed(l.ru, 3) +
      "</td></tr>\n",
    )
  }
  sb.write_string("</table>\n")

  // Independent Audit Certificate table
  sb.write_string("<h2>Independent Equilibrium Audit Certificate</h2>\n")
  sb.write_string(
    "<table><tr><th>Verification Check</th><th>Measured Value</th></tr>\n",
  )
  sb.write_string(
    "<tr><td>8-Panel Independent Weight Relative Drift</td><td>" +
    fmt_sci(cert.independent_weight_rel_err) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Bishop Moment Equilibrium Residual</td><td>" +
    fmt_sci(cert.bishop_moment_residual_rel) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Bishop Minimum m_alpha (Guard >= 0.2)</td><td>" +
    fmt_fixed(cert.bishop_min_m_alpha, 5) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer |F_f - F_m| Closure Gap</td><td>" +
    fmt_sci(cert.spencer_closure_gap) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer Global Horizontal Force Residual |sum Fx| / sum W</td><td>" +
    fmt_sci(cert.spencer_force_x_residual_rel) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer Global Vertical Force Residual |sum Fy| / sum W</td><td>" +
    fmt_sci(cert.spencer_force_y_residual_rel) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Spencer Global Moment Residual |sum M_res - M_drv| / M_drv</td><td>" +
    fmt_sci(cert.spencer_moment_residual_rel) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Minimum Effective Normal Force N' (Bishop / Spencer, kN/m)</td><td>" +
    fmt_fixed(cert.bishop_min_effective_normal_kn, 2) +
    " / " +
    fmt_fixed(cert.spencer_min_effective_normal_kn, 2) +
    "</td></tr>\n",
  )
  sb.write_string("</table>\n")

  // Slice summary table (first 15 or all slices)
  sb.write_string("<h2>Slice-by-Slice Equilibrium Summary</h2>\n")
  sb.write_string(
    "<table><tr><th>#</th><th>x_mid (m)</th><th>Width (m)</th><th>alpha (deg)</th><th>Weight (kN/m)</th><th>Pore u (kPa)</th><th>Bishop N' (kN/m)</th><th>Spencer E_R (kN/m)</th></tr>\n",
  )
  let disc = analysis.discretization
  for i in 0..<disc.slices.length() {
    let s = disc.slices[i]
    let bn = if i < analysis.bishop.normal_forces_eff_kn.length() {
      analysis.bishop.normal_forces_eff_kn[i]
    } else {
      0.0
    }
    let se = if i + 1 < analysis.spencer.interslice_e_kn.length() {
      analysis.spencer.interslice_e_kn[i + 1]
    } else {
      0.0
    }
    sb.write_string(
      "<tr><td>" +
      (i + 1).to_string() +
      "</td><td>" +
      fmt_fixed(s.x_mid, 2) +
      "</td><td>" +
      fmt_fixed(s.width, 2) +
      "</td><td>" +
      fmt_fixed(s.alpha_rad * RAD_TO_DEG, 2) +
      "</td><td>" +
      fmt_fixed(s.weight_kn, 2) +
      "</td><td>" +
      fmt_fixed(s.pore_pressure_kpa, 2) +
      "</td><td>" +
      fmt_fixed(bn, 2) +
      "</td><td>" +
      fmt_fixed(se, 2) +
      "</td></tr>\n",
    )
  }
  sb.write_string("</table>\n")
  sb.write_string("</main>\n</body>\n</html>\n")
  sb.to_string()
}
