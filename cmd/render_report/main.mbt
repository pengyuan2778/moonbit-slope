///|
fn main {
  let baseline = @slope.benchmark_fk77_phreatic()
  let remediated = @slope.benchmark_fk77_phreatic_drained()
  match baseline.default_circle {
    None => println("ERROR: missing default circle")
    Some(circ) =>
      match @slope.analyze_circle(baseline, circ, num_slices=30) {
        Err(e) => println("ERROR baseline: " + e.message())
        Ok(a_base) =>
          match @slope.analyze_circle(remediated, circ, num_slices=30) {
            Err(e) => println("ERROR remediated: " + e.message())
            Ok(a_rem) => {
              let cert = @slope.audit_analysis(remediated, a_rem)
              let diff = @slope.diff_analyses(
                baseline, a_base, remediated, a_rem,
              )
              let html = @slope.render_report_html(
                remediated,
                a_rem,
                cert,
                diff~,
                title="Fredlund & Krahn Ex 3 — Horizontal Drainage Remediation Report",
              )
              println(html)
            }
          }
      }
  }
}
