///|
const SCHEMA_V1 : String = "moonbit.slope.v1"

///|
fn error_envelope(e : @slope.SlopeError) -> Json {
  {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json(SCHEMA_V1),
    "error": ToJson::to_json(e),
    "message": ToJson::to_json(e.message()),
  }
}

///|
fn parse_method_name(
  raw : String,
) -> Result[@slope.MethodKind, @slope.SlopeError] {
  match raw {
    "fellenius" | "oms" => Ok(Fellenius)
    "bishop" | "bishop_simplified" => Ok(BishopSimplified)
    "janbu" | "janbu_simplified" => Ok(JanbuSimplified)
    "spencer" => Ok(Spencer)
    other =>
      Err(
        @slope.SlopeError::ValidationError(
          "Unknown method '" +
          other +
          "' (expected fellenius, bishop, janbu, or spencer)",
        ),
      )
  }
}

///|
fn resolve_circle(
  profile : @slope.SlopeProfile,
  use_override : Bool,
  xc : Double,
  yc : Double,
  radius : Double,
) -> Result[@slope.SlipCircle, @slope.SlopeError] {
  if use_override {
    if radius <= 0.0 || xc.is_nan() || yc.is_nan() || radius.is_nan() {
      Err(
        @slope.SlopeError::ValidationError(
          "Override circle requires finite xc, yc and radius > 0",
        ),
      )
    } else {
      Ok({ xc, yc, radius, })
    }
  } else {
    match profile.default_circle {
      Some(c) => Ok(c)
      None =>
        Err(
          @slope.SlopeError::GeometryError(
            "Profile defines no default CIRCLE; pass --xc/--yc/--radius or use `search`",
          ),
        )
    }
  }
}

///|
/// Parse a `.slope` or JSON slope profile and run all 4 Limit Equilibrium methods on a slip circle.
#export_name("analyze_json")
pub fn analyze_json(
  text : String,
  num_slices : Int32,
  use_circle_override : Bool,
  xc : Double,
  yc : Double,
  radius : Double,
) -> String {
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) =>
      match resolve_circle(profile, use_circle_override, xc, yc, radius) {
        Err(e) => error_envelope(e)
        Ok(circle) =>
          match @slope.analyze_circle(profile, circle, num_slices~) {
            Err(e) => error_envelope(e)
            Ok(analysis) => {
              let cert = @slope.audit_analysis(profile, analysis)
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "profile_name": ToJson::to_json(profile.name),
                "source_units": ToJson::to_json(profile.source_units),
                "analysis": ToJson::to_json(analysis),
                "audit": ToJson::to_json(cert),
              }
            }
          }
      }
  }
  out.stringify()
}

///|
/// Run global critical slip-circle search (3D grid sweep + optional Nelder-Mead simplex refinement).
#export_name("search_json")
pub fn search_json(
  text : String,
  method_name : String,
  num_slices : Int32,
  refine : Bool,
) -> String {
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) =>
      match parse_method_name(method_name) {
        Err(e) => error_envelope(e)
        Ok(mk) =>
          match
            @slope.search_critical_circle(
              profile,
              method_kind=mk,
              num_slices~,
              refine_nelder_mead=refine,
            ) {
            Err(e) => error_envelope(e)
            Ok(sr) => {
              let cert = @slope.audit_analysis(profile, sr.analysis)
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "profile_name": ToJson::to_json(profile.name),
                "search": ToJson::to_json(sr),
                "audit": ToJson::to_json(cert),
              }
            }
          }
      }
  }
  out.stringify()
}

///|
/// Run all 7 built-in literature geotechnical benchmarks and return structured JSON summary.
#export_name("benchmarks_json")
pub fn benchmarks_json(num_slices : Int32) -> String {
  let rows : Array[Json] = []
  for name in @slope.benchmark_names() {
    match @slope.benchmark_by_name(name) {
      Err(e) => return error_envelope(e).stringify()
      Ok(profile) =>
        match profile.default_circle {
          None =>
            return error_envelope(
              @slope.SlopeError::AuditError(
                "Benchmark missing default circle: " + name,
              ),
            ).stringify()
          Some(circ) =>
            match @slope.analyze_circle(profile, circ, num_slices~) {
              Err(e) => return error_envelope(e).stringify()
              Ok(an) => {
                let cert = @slope.audit_analysis(profile, an)
                rows.push({
                  "id": ToJson::to_json(name),
                  "name": ToJson::to_json(profile.name),
                  "fellenius_fs": ToJson::to_json(an.fellenius.fs),
                  "bishop_fs": ToJson::to_json(an.bishop.fs),
                  "janbu_uncorrected_fs": ToJson::to_json(
                    an.janbu.uncorrected_fs,
                  ),
                  "janbu_correction_f0": ToJson::to_json(an.janbu.correction_f0),
                  "janbu_corrected_fs": ToJson::to_json(an.janbu.corrected_fs),
                  "spencer_fs": ToJson::to_json(an.spencer.fs),
                  "spencer_theta_deg": ToJson::to_json(an.spencer.theta_deg),
                  "spencer_closure_gap": ToJson::to_json(an.spencer.closure_gap),
                  "certified": ToJson::to_json(cert.certified),
                  "canonical_sha256_hex": ToJson::to_json(
                    cert.canonical_sha256_hex,
                  ),
                })
              }
            }
        }
    }
  }
  let out : Json = {
    "ok": ToJson::to_json(true),
    "schema": ToJson::to_json(SCHEMA_V1),
    "num_slices": ToJson::to_json(num_slices),
    "benchmarks": ToJson::to_json(rows),
  }
  out.stringify()
}

///|
/// Run independent geotechnical equilibrium audit returning a `SlopeAuditCertificate`.
#export_name("audit_json")
pub fn audit_json(
  text : String,
  num_slices : Int32,
  use_search : Bool,
  min_required_fs : Double,
  min_m_alpha : Double,
  require_all_positive_normal : Bool,
) -> String {
  let cfg : @slope.AuditConfig = {
    ..@slope.default_audit_config(),
    min_m_alpha,
    min_required_fs,
    require_all_slices_positive_normal: require_all_positive_normal,
  }
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) => {
      let an_res = if use_search {
        match
          @slope.search_critical_circle(
            profile,
            method_kind=BishopSimplified,
            num_slices~,
            refine_nelder_mead=true,
          ) {
          Ok(sr) => Ok(sr.analysis)
          Err(e) => Err(e)
        }
      } else {
        match profile.default_circle {
          Some(c) => @slope.analyze_circle(profile, c, num_slices~)
          None =>
            match
              @slope.search_critical_circle(
                profile,
                method_kind=BishopSimplified,
                num_slices~,
                refine_nelder_mead=true,
              ) {
              Ok(sr) => Ok(sr.analysis)
              Err(e) => Err(e)
            }
        }
      }
      match an_res {
        Err(e) => error_envelope(e)
        Ok(an) => {
          let cert = @slope.audit_analysis(profile, an, config=cfg)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "audit": ToJson::to_json(cert),
          }
        }
      }
    }
  }
  out.stringify()
}

///|
/// Compare a baseline slope against a modified/remediated slope and return a `SlopeDiffReport`.
#export_name("diff_json")
pub fn diff_json(
  text_a : String,
  text_b : String,
  num_slices : Int32,
  use_search : Bool,
  max_fs_drop : Double,
  min_delta_fs : Double,
) -> String {
  let solve_one = fn(
    prof : @slope.SlopeProfile,
  ) -> Result[@slope.StabilityAnalysis, @slope.SlopeError] {
    if use_search {
      match
        @slope.search_critical_circle(
          prof,
          method_kind=BishopSimplified,
          num_slices~,
          refine_nelder_mead=true,
        ) {
        Ok(sr) => Ok(sr.analysis)
        Err(e) => Err(e)
      }
    } else {
      match prof.default_circle {
        Some(c) => @slope.analyze_circle(prof, c, num_slices~)
        None =>
          match
            @slope.search_critical_circle(
              prof,
              method_kind=BishopSimplified,
              num_slices~,
              refine_nelder_mead=true,
            ) {
            Ok(sr) => Ok(sr.analysis)
            Err(e) => Err(e)
          }
      }
    }
  }
  let out : Json = match @slope.parse_slope(text_a) {
    Err(e) => error_envelope(e)
    Ok(prof_a) =>
      match @slope.parse_slope(text_b) {
        Err(e) => error_envelope(e)
        Ok(prof_b) =>
          match solve_one(prof_a) {
            Err(e) => error_envelope(e)
            Ok(an_a) =>
              match solve_one(prof_b) {
                Err(e) => error_envelope(e)
                Ok(an_b) => {
                  let report = @slope.diff_analyses(
                    prof_a,
                    an_a,
                    prof_b,
                    an_b,
                    max_fs_drop~,
                    min_delta_fs~,
                  )
                  {
                    "ok": ToJson::to_json(true),
                    "schema": ToJson::to_json(SCHEMA_V1),
                    "diff": ToJson::to_json(report),
                  }
                }
              }
          }
      }
  }
  out.stringify()
}

///|
/// Render 2D slope cross-section SVG (optionally running critical circle search for F_s contour grid).
#export_name("render_svg_section")
pub fn render_svg_section(
  text : String,
  num_slices : Int32,
  with_search : Bool,
  title : String,
) -> String {
  match @slope.parse_slope(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(profile) =>
      if with_search {
        match
          @slope.search_critical_circle(
            profile,
            method_kind=BishopSimplified,
            num_slices~,
            refine_nelder_mead=true,
          ) {
          Err(e) => error_envelope(e).stringify()
          Ok(sr) => {
            let cert = @slope.audit_analysis(profile, sr.analysis)
            @slope.render_cross_section_svg(
              profile,
              sr.analysis,
              cert,
              search=sr,
              title~,
            )
          }
        }
      } else {
        match profile.default_circle {
          None =>
            error_envelope(
              @slope.SlopeError::GeometryError(
                "Profile has no default CIRCLE; pass --search to locate critical circle",
              ),
            ).stringify()
          Some(c) =>
            match @slope.analyze_circle(profile, c, num_slices~) {
              Err(e) => error_envelope(e).stringify()
              Ok(an) => {
                let cert = @slope.audit_analysis(profile, an)
                @slope.render_cross_section_svg(profile, an, cert, title~)
              }
            }
        }
      }
  }
}

///|
/// Render Spencer (1967) `F_f(theta)` vs `F_m(theta)` crossover SVG plot.
#export_name("render_svg_spencer")
pub fn render_svg_spencer(
  text : String,
  num_slices : Int32,
  with_search : Bool,
  title : String,
) -> String {
  match @slope.parse_slope(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(profile) => {
      let an_res = if with_search {
        match
          @slope.search_critical_circle(
            profile,
            method_kind=BishopSimplified,
            num_slices~,
            refine_nelder_mead=true,
          ) {
          Ok(sr) => Ok(sr.analysis)
          Err(e) => Err(e)
        }
      } else {
        match profile.default_circle {
          Some(c) => @slope.analyze_circle(profile, c, num_slices~)
          None =>
            Err(
              @slope.SlopeError::GeometryError(
                "Profile has no default CIRCLE; pass --search",
              ),
            )
        }
      }
      match an_res {
        Err(e) => error_envelope(e).stringify()
        Ok(an) => @slope.render_spencer_curve_svg(an, title~)
      }
    }
  }
}

///|
/// Render self-contained offline HTML5 geotechnical engineering report.
#export_name("render_html_report")
pub fn render_html_report(
  text : String,
  num_slices : Int32,
  with_search : Bool,
  title : String,
) -> String {
  match @slope.parse_slope(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(profile) =>
      if with_search {
        match
          @slope.search_critical_circle(
            profile,
            method_kind=BishopSimplified,
            num_slices~,
            refine_nelder_mead=true,
          ) {
          Err(e) => error_envelope(e).stringify()
          Ok(sr) => {
            let cert = @slope.audit_analysis(profile, sr.analysis)
            @slope.render_report_html(
              profile,
              sr.analysis,
              cert,
              search=sr,
              title~,
            )
          }
        }
      } else {
        match profile.default_circle {
          None =>
            error_envelope(
              @slope.SlopeError::GeometryError(
                "Profile has no default CIRCLE; pass --search",
              ),
            ).stringify()
          Some(c) =>
            match @slope.analyze_circle(profile, c, num_slices~) {
              Err(e) => error_envelope(e).stringify()
              Ok(an) => {
                let cert = @slope.audit_analysis(profile, an)
                @slope.render_report_html(profile, an, cert, title~)
              }
            }
        }
      }
  }
}

///|
/// Export a built-in benchmark as canonical `.slope` text in `si` or `imperial` units.
#export_name("export_benchmark_text")
pub fn export_benchmark_text(name : String, units_str : String) -> String {
  match @slope.benchmark_by_name(name) {
    Err(e) => error_envelope(e).stringify()
    Ok(prof) => {
      let u : @slope.UnitSystem = if units_str == "imperial" ||
        units_str == "IMPERIAL" {
        Imperial
      } else {
        SI
      }
      @slope.serialize_slope(prof, units=u)
    }
  }
}

///|
fn parse_slip_polyline_csv(
  raw : String,
) -> Result[Array[@slope.Point2D], @slope.SlopeError] {
  if raw == "fk77_composite" {
    return Ok(@slope.benchmark_fk77_composite_slip())
  }
  let pts : Array[@slope.Point2D] = []
  for seg in raw.split(";") {
    let trimmed = seg.trim().to_owned()
    if trimmed.length() == 0 {
      continue
    }
    let parts : Array[String] = []
    for p in trimmed.split(",") {
      let pt = p.trim().to_owned()
      if pt.length() > 0 {
        parts.push(pt)
      }
    }
    if parts.length() != 2 {
      return Err(
        @slope.SlopeError::ParseError(
          1,
          "Slip polyline point must be 'x,y' separated by ';', got '" +
          trimmed +
          "'",
        ),
      )
    }
    let x = try @string.parse_double(parts[0][:]) catch {
      _ =>
        return Err(
          @slope.SlopeError::ParseError(
            1,
            "Invalid slip x coordinate: '" + parts[0] + "'",
          ),
        )
    } noraise {
      v => v
    }
    let y = try @string.parse_double(parts[1][:]) catch {
      _ =>
        return Err(
          @slope.SlopeError::ParseError(
            1,
            "Invalid slip y coordinate: '" + parts[1] + "'",
          ),
        )
    } noraise {
      v => v
    }
    pts.push({ x, y, })
  }
  if pts.length() < 2 {
    return Err(
      @slope.SlopeError::ValidationError(
        "Non-circular slip polyline requires at least 2 points",
      ),
    )
  }
  Ok(pts)
}

///|
fn parse_offsets_csv(raw : String) -> Result[Array[Double], @slope.SlopeError] {
  let vals : Array[Double] = []
  for seg in raw.split(",") {
    let t = seg.trim().to_owned()
    if t.length() == 0 {
      continue
    }
    let v = try @string.parse_double(t[:]) catch {
      _ =>
        return Err(
          @slope.SlopeError::ParseError(
            1,
            "Invalid drawdown offset number: '" + t + "'",
          ),
        )
    } noraise {
      x => x
    }
    vals.push(v)
  }
  if vals.length() == 0 {
    return Err(
      @slope.SlopeError::ValidationError(
        "Offsets list must contain at least one numeric offset",
      ),
    )
  }
  Ok(vals)
}

///|
/// Analyze an arbitrary non-circular / composite piecewise-linear slip surface using Janbu + f0 and rigorous Spencer's Method.
#export_name("noncircular_json")
pub fn noncircular_json(
  text : String,
  slip_spec : String,
  num_slices : Int32,
) -> String {
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) =>
      match parse_slip_polyline_csv(slip_spec) {
        Err(e) => error_envelope(e)
        Ok(slip_pts) =>
          match @slope.analyze_noncircular(profile, slip_pts, num_slices~) {
            Err(e) => error_envelope(e)
            Ok(an) => {
              let cert = @slope.audit_noncircular(profile, an)
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "profile_name": ToJson::to_json(profile.name),
                "noncircular": ToJson::to_json(an),
                "audit": ToJson::to_json(cert),
              }
            }
          }
      }
  }
  out.stringify()
}

///|
/// Solve for the Newmark sliding-block seismic yield acceleration `k_y` where `F_s(k_h = k_y) == 1.0`.
#export_name("yield_accel_json")
pub fn yield_accel_json(
  text : String,
  method_name : String,
  num_slices : Int32,
  kv_ratio : Double,
) -> String {
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) =>
      match parse_method_name(method_name) {
        Err(e) => error_envelope(e)
        Ok(mk) =>
          match profile.default_circle {
            None =>
              error_envelope(
                @slope.SlopeError::GeometryError(
                  "Profile has no default CIRCLE for yield-accel analysis",
                ),
              )
            Some(circ) =>
              match
                @slope.solve_yield_acceleration(
                  profile,
                  circ,
                  method_kind=mk,
                  num_slices~,
                  kv_ratio~,
                ) {
                Err(e) => error_envelope(e)
                Ok(res) =>
                  {
                    "ok": ToJson::to_json(true),
                    "schema": ToJson::to_json(SCHEMA_V1),
                    "yield_acceleration": ToJson::to_json(res),
                  }
              }
          }
      }
  }
  out.stringify()
}

///|
/// Run a water-table drawdown sensitivity sweep across comma-separated elevation offsets in meters.
#export_name("drawdown_json")
pub fn drawdown_json(
  text : String,
  offsets_csv : String,
  num_slices : Int32,
) -> String {
  let out : Json = match @slope.parse_slope(text) {
    Err(e) => error_envelope(e)
    Ok(profile) =>
      match parse_offsets_csv(offsets_csv) {
        Err(e) => error_envelope(e)
        Ok(offsets) =>
          match profile.default_circle {
            None =>
              error_envelope(
                @slope.SlopeError::GeometryError(
                  "Profile has no default CIRCLE for drawdown sweep",
                ),
              )
            Some(circ) =>
              match
                @slope.sweep_water_table(profile, circ, offsets, num_slices~) {
                Err(e) => error_envelope(e)
                Ok(sw) =>
                  {
                    "ok": ToJson::to_json(true),
                    "schema": ToJson::to_json(SCHEMA_V1),
                    "drawdown": ToJson::to_json(sw),
                  }
              }
          }
      }
  }
  out.stringify()
}
