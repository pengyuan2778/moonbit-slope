///|
fn main {
  println(
    "moonbit-slope — 4-Method Geotechnical Limit Equilibrium Benchmark Suite",
  )
  println(
    "========================================================================",
  )
  for name in @slope.benchmark_names() {
    match @slope.benchmark_by_name(name) {
      Err(e) => println("ERROR " + name + ": " + e.message())
      Ok(prof) =>
        match prof.default_circle {
          None => println("SKIP " + name + ": no default circle")
          Some(circ) =>
            match @slope.analyze_circle(prof, circ, num_slices=30) {
              Err(e) => println("SOLVE ERROR " + name + ": " + e.message())
              Ok(an) => {
                let cert = @slope.audit_analysis(prof, an)
                println(
                  name +
                  " | Fell=" +
                  an.fellenius.fs.to_string() +
                  " | Bish=" +
                  an.bishop.fs.to_string() +
                  " | Janbu(F0/f0F0)=" +
                  an.janbu.uncorrected_fs.to_string() +
                  "/" +
                  an.janbu.corrected_fs.to_string() +
                  " | Spen=" +
                  an.spencer.fs.to_string() +
                  " (theta*=" +
                  an.spencer.theta_deg.to_string() +
                  " deg, gap=" +
                  an.spencer.closure_gap.to_string() +
                  ") | certified=" +
                  cert.certified.to_string(),
                )
              }
            }
        }
    }
  }
}
