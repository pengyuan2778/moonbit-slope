///|
fn main {
  let profile = @slope.benchmark_fk77_phreatic()
  match
    @slope.search_critical_circle(
      profile,
      method_kind=BishopSimplified,
      num_slices=25,
      refine_nelder_mead=true,
    ) {
    Ok(search) => {
      let cert = @slope.audit_analysis(profile, search.analysis)
      let svg = @slope.render_cross_section_svg(
        profile,
        search.analysis,
        cert,
        search~,
      )
      println(svg)
    }
    Err(e) => println("ERROR: " + e.message())
  }
}
