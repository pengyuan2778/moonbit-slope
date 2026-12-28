///|
fn main {
  for name in @slope.benchmark_names() {
    match @slope.benchmark_by_name(name) {
      Err(e) => {
        let err_obj : Json = {
          "benchmark": ToJson::to_json(name),
          "ok": ToJson::to_json(false),
          "error": ToJson::to_json(e.message()),
        }
        println(err_obj.stringify())
      }
      Ok(prof) =>
        match prof.default_circle {
          None => {
            let err_obj : Json = {
              "benchmark": ToJson::to_json(name),
              "ok": ToJson::to_json(false),
              "error": ToJson::to_json("missing default circle"),
            }
            println(err_obj.stringify())
          }
          Some(circ) =>
            match @slope.analyze_circle(prof, circ, num_slices=30) {
              Err(e) => {
                let err_obj : Json = {
                  "benchmark": ToJson::to_json(name),
                  "ok": ToJson::to_json(false),
                  "error": ToJson::to_json(e.message()),
                }
                println(err_obj.stringify())
              }
              Ok(an) => {
                let cert = @slope.audit_analysis(prof, an)
                let row : Json = {
                  "benchmark": ToJson::to_json(name),
                  "ok": ToJson::to_json(true),
                  "certified": ToJson::to_json(cert.certified),
                  "slices": ToJson::to_json(an.discretization.slices.length()),
                  "total_weight_kn": ToJson::to_json(
                    an.discretization.total_weight_kn,
                  ),
                  "total_pore_force_kn": ToJson::to_json(
                    an.discretization.total_pore_force_kn,
                  ),
                  "fellenius_fs": ToJson::to_json(an.fellenius.fs),
                  "bishop_fs": ToJson::to_json(an.bishop.fs),
                  "bishop_min_m_alpha": ToJson::to_json(an.bishop.min_m_alpha),
                  "janbu_f0_fs": ToJson::to_json(an.janbu.uncorrected_fs),
                  "janbu_correction_f0": ToJson::to_json(an.janbu.correction_f0),
                  "janbu_corrected_fs": ToJson::to_json(an.janbu.corrected_fs),
                  "spencer_fs": ToJson::to_json(an.spencer.fs),
                  "spencer_theta_deg": ToJson::to_json(an.spencer.theta_deg),
                  "spencer_closure_gap": ToJson::to_json(an.spencer.closure_gap),
                  "spencer_force_x_res": ToJson::to_json(
                    cert.spencer_force_x_residual_rel,
                  ),
                  "spencer_force_y_res": ToJson::to_json(
                    cert.spencer_force_y_residual_rel,
                  ),
                  "spencer_moment_res": ToJson::to_json(
                    cert.spencer_moment_residual_rel,
                  ),
                  "canonical_sha256_hex": ToJson::to_json(
                    cert.canonical_sha256_hex,
                  ),
                }
                println(row.stringify())
              }
            }
        }
    }
  }
}
