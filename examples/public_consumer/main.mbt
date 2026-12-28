///|
fn fail_json(msg : String) -> Unit {
  let err : Json = { "ok": ToJson::to_json(false), "error": ToJson::to_json(msg) }
  println(err.stringify())
}

///|
fn main {
  let dry = @slope.benchmark_fk77_dry()
  let imp_text = @slope.benchmark_fk77_dry_imperial_text()
  let imp_prof = match @slope.parse_slope(imp_text) {
    Ok(p) => p
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let c_dry = match dry.default_circle {
    Some(c) => c
    None => {
      fail_json("missing dry default circle")
      return
    }
  }
  let c_imp = match imp_prof.default_circle {
    Some(c) => c
    None => {
      fail_json("missing imperial default circle")
      return
    }
  }
  let a_dry = match @slope.analyze_circle(dry, c_dry, num_slices=30) {
    Ok(a) => a
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let a_imp = match @slope.analyze_circle(imp_prof, c_imp, num_slices=30) {
    Ok(a) => a
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let unit_drift = (a_dry.spencer.fs - a_imp.spencer.fs).abs()

  let acads = @slope.benchmark_acads_ex1a()
  let sr = match
    @slope.search_critical_circle(
      acads,
      method_kind=BishopSimplified,
      num_slices=25,
      refine_nelder_mead=true,
    ) {
    Ok(r) => r
    Err(e) => {
      fail_json(e.message())
      return
    }
  }

  let wet = @slope.benchmark_fk77_phreatic()
  let drn = @slope.benchmark_fk77_phreatic_drained()
  let cw = match wet.default_circle {
    Some(c) => c
    None => {
      fail_json("missing phreatic circle")
      return
    }
  }
  let aw = match @slope.analyze_circle(wet, cw, num_slices=30) {
    Ok(a) => a
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let ad = match @slope.analyze_circle(drn, cw, num_slices=30) {
    Ok(a) => a
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let diff = @slope.diff_analyses(wet, aw, drn, ad)

  let seis = @slope.benchmark_seismic_embankment()
  let cs = match seis.default_circle {
    Some(c) => c
    None => {
      fail_json("missing seismic circle")
      return
    }
  }
  let a_seis = match @slope.analyze_circle(seis, cs, num_slices=30) {
    Ok(a) => a
    Err(e) => {
      fail_json(e.message())
      return
    }
  }
  let cert = @slope.audit_analysis(seis, a_seis)
  let svg = @slope.render_cross_section_svg(seis, a_seis, cert)
  let sp_svg = @slope.render_spencer_curve_svg(a_seis)
  let html = @slope.render_report_html(seis, a_seis, cert, diff~)

  let payload : Json = {
    "ok": ToJson::to_json(true),
    "fk77_fellenius_fs": ToJson::to_json(a_dry.fellenius.fs),
    "fk77_bishop_fs": ToJson::to_json(a_dry.bishop.fs),
    "fk77_janbu_fs": ToJson::to_json(a_dry.janbu.corrected_fs),
    "fk77_spencer_fs": ToJson::to_json(a_dry.spencer.fs),
    "fk77_spencer_theta_deg": ToJson::to_json(a_dry.spencer.theta_deg),
    "unit_drift_fs": ToJson::to_json(unit_drift),
    "acads_critical_fs": ToJson::to_json(sr.critical_fs),
    "drainage_delta_spencer": ToJson::to_json(diff.delta_spencer),
    "drainage_within_gate": ToJson::to_json(diff.within_gate),
    "seismic_certified": ToJson::to_json(cert.certified),
    "seismic_sha256": ToJson::to_json(cert.canonical_sha256_hex),
    "section_svg_len": ToJson::to_json(svg.length()),
    "spencer_svg_len": ToJson::to_json(sp_svg.length()),
    "html_len": ToJson::to_json(html.length()),
  }
  println(payload.stringify())
}
