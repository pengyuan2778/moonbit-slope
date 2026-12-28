///|
/// Mathematical constant `pi`.
pub const PI : Double = @math.PI

///|
/// Degrees-to-radians conversion factor (`pi / 180`).
pub const DEG_TO_RAD : Double = 0.017453292519943295

///|
/// Radians-to-degrees conversion factor (`180 / pi`).
pub const RAD_TO_DEG : Double = 57.29577951308232

///|
/// Exact international foot-to-meter conversion factor (`1 ft = 0.3048 m`).
pub const FT_TO_METERS : Double = 0.3048

///|
/// Exact NIST/ISO 80000 pound-force to Newton conversion (`1 lbf = 4.4482216152605 N`).
pub const LBF_TO_NEWTONS : Double = 4.4482216152605

///|
/// Exact psf-to-kPa conversion (`lbf / (1000 * ft^2)`).
pub const PSF_TO_KPA : Double = 4.4482216152605 / (1000.0 * 0.3048 * 0.3048)

///|
/// Exact pcf-to-kN/m^3 conversion (`lbf / (1000 * ft^3)`).
pub const PCF_TO_KN_M3 : Double = 4.4482216152605 /
  (1000.0 * 0.3048 * 0.3048 * 0.3048)

///|
/// Standard unit weight of water in SI (`9.81 kN/m^3`).
pub const DEFAULT_WATER_UNIT_WEIGHT_KN_M3 : Double = 9.81

///|
/// Maximum permitted raw input size in bytes (16 MiB) for fail-closed DoS protection.
pub const MAX_SLOPE_INPUT_BYTES : Int32 = 16777216

///|
/// Physical unit system of a `.slope` or JSON geotechnical model file.
#derive(Debug, Eq, ToJson)
pub(all) enum UnitSystem {
  /// Metric SI units: length `m`, stress/cohesion/surcharge `kPa`, unit weight `kN/m^3`.
  SI
  /// US Customary / Imperial units: length `ft`, stress/cohesion/surcharge `psf`, unit weight `pcf`.
  Imperial
}

///|
/// Return the canonical text keyword (`"SI"` or `"IMPERIAL"`) for a unit system.
pub fn UnitSystem::keyword(self : UnitSystem) -> String {
  match self {
    SI => "SI"
    Imperial => "IMPERIAL"
  }
}

///|
/// Detected downslope sliding direction along the circular failure arc.
#derive(Debug, Eq, ToJson)
pub(all) enum SlidingDirection {
  /// Crest on the left, toe on the right: failure mass slides toward `+x` (counter-clockwise).
  LeftToRight
  /// Toe on the left, crest on the right: failure mass slides toward `-x` (clockwise).
  RightToLeft
}

///|
/// Return `+1.0` for `RightToLeft` and `-1.0` for `LeftToRight` so `sin(alpha) = sign * (x_m - x_c) / R` is positive on driving slices.
pub fn SlidingDirection::angle_sign(self : SlidingDirection) -> Double {
  match self {
    RightToLeft => 1.0
    LeftToRight => -1.0
  }
}

///|
/// Limit Equilibrium analysis method identifier.
#derive(Debug, Eq, ToJson)
pub(all) enum MethodKind {
  /// Ordinary Method of Slices (Fellenius / Swedish Circle, 1927).
  Fellenius
  /// Bishop's Simplified Method (1955) with `m_alpha` guard.
  BishopSimplified
  /// Janbu's Simplified Method (1954) with official correction factor `f_0` (1956).
  JanbuSimplified
  /// Spencer's Rigorous Method (1967) satisfying simultaneous force and moment equilibrium.
  Spencer
}

///|
/// Interslice shear-to-normal force function `f(xi)` (`X_i = lambda * f(xi_i) * E_i`) for Morgenstern-Price (1965) / GLE.
#derive(Debug, Eq, ToJson)
pub(all) enum IntersliceFunction {
  /// Constant `f(xi) = 1.0` (mathematically identical to Spencer's Method with `lambda = tan(theta)`).
  Constant
  /// Classical Morgenstern-Price half-sine `f(xi) = sin(pi * xi)` vanishing at slip entry and exit.
  HalfSine
  /// Clipped half-sine `f(xi) = 0.5 + 0.5 * sin(pi * xi)` blending boundary and interior shear transfer.
  ClippedSine
  /// Symmetric trapezoidal ramp (`0 -> 1` on `[0, 0.25]`, `1` on `[0.25, 0.75]`, `1 -> 0` on `[0.75, 1]`).
  Trapezoidal
}

///|
/// Return a concise canonical label for an `IntersliceFunction`.
pub fn IntersliceFunction::label(self : IntersliceFunction) -> String {
  match self {
    Constant => "constant"
    HalfSine => "half_sine"
    ClippedSine => "clipped_sine"
    Trapezoidal => "trapezoidal"
  }
}

///|
/// Return a concise human-readable method display name.
pub fn MethodKind::label(self : MethodKind) -> String {
  match self {
    Fellenius => "Fellenius (OMS)"
    BishopSimplified => "Bishop Simplified"
    JanbuSimplified => "Janbu Simplified (f0)"
    Spencer => "Spencer Rigorous"
  }
}

///|
/// Fail-closed geotechnical parsing, validation, geometry, and numerical solver errors.
#derive(Debug, Eq, ToJson)
pub(all) enum SlopeError {
  /// Malformed syntax, invalid directive, or bad numeric token at 1-based `line`.
  ParseError(Int32, String)
  /// Physically invalid soil/loading/profile parameter.
  ValidationError(String)
  /// Slip circle does not intersect ground cleanly or produces an inadmissible failure surface.
  GeometryError(String)
  /// Iterative equilibrium solver failed to converge or hit a physical singularity (`m_alpha <= 0`).
  ConvergenceError(String)
  /// Independent audit or benchmark lookup failure.
  AuditError(String)
}

///|
/// Format a `SlopeError` as a human-readable diagnostic message.
pub fn SlopeError::message(self : SlopeError) -> String {
  match self {
    ParseError(line, msg) => "Line " + line.to_string() + ": " + msg
    ValidationError(msg) => "Validation error: " + msg
    GeometryError(msg) => "Geometry error: " + msg
    ConvergenceError(msg) => "Convergence error: " + msg
    AuditError(msg) => "Audit error: " + msg
  }
}

///|
/// 2D Cartesian point `(x, y)` in normalized SI meters (`x` horizontal, `y` elevation upward).
#derive(Debug, Eq, ToJson)
pub(all) struct Point2D {
  x : Double
  y : Double
}

///|
/// Mohr-Coulomb soil stratum bounded above by `top_boundary` (Layer 0 defaults to `ground`) and below by the next layer's top boundary.
#derive(Debug, Eq, ToJson)
pub(all) struct SoilLayer {
  name : String
  top_boundary : Array[Point2D]
  cohesion_kpa : Double
  friction_deg : Double
  unit_weight_kn_m3 : Double
  sat_unit_weight_kn_m3 : Double
  ru : Double
  color_hex : String
}

///|
/// Uniform strip surface surcharge load on `[x_start, x_end]` in SI `kPa`.
#derive(Debug, Eq, ToJson)
pub(all) struct SurchargeLoad {
  label : String
  x_start : Double
  x_end : Double
  pressure_kpa : Double
}

///|
/// Vertical tension crack at the upslope scarp of depth `depth_m`, optionally filled to `water_depth_m` from crack bottom.
#derive(Debug, Eq, ToJson)
pub(all) struct TensionCrack {
  depth_m : Double
  water_depth_m : Double
}

///|
/// Pseudostatic seismic coefficients (`kh >= 0` acting in sliding direction; `kv` positive downward).
#derive(Debug, Eq, ToJson)
pub(all) struct SeismicLoad {
  kh : Double
  kv : Double
}

///|
/// Circular slip surface centered at `(xc, yc)` with radius `radius` in SI meters.
#derive(Debug, Eq, ToJson)
pub(all) struct SlipCircle {
  xc : Double
  yc : Double
  radius : Double
}

///|
/// Complete normalized (SI) 2D multi-layer geotechnical slope stability profile.
#derive(Debug, Eq, ToJson)
pub(all) struct SlopeProfile {
  name : String
  source_units : UnitSystem
  ground : Array[Point2D]
  layers : Array[SoilLayer]
  water_table : Array[Point2D]
  water_unit_weight_kn_m3 : Double
  surcharges : Array[SurchargeLoad]
  tension_crack : TensionCrack?
  seismic : SeismicLoad
  default_circle : SlipCircle?
  default_slip_surface : Array[Point2D]
}

///|
/// Discretized vertical soil slice along a circular slip surface (all values in SI: `m`, `kPa`, `kN/m`).
#derive(Debug, Eq, ToJson)
pub(all) struct SliceData {
  index : Int32
  x_left : Double
  x_mid : Double
  x_right : Double
  width : Double
  y_top : Double
  y_base : Double
  y_cg : Double
  base_length : Double
  alpha_rad : Double
  layer_index : Int32
  cohesion_kpa : Double
  friction_deg : Double
  weight_kn : Double
  surcharge_kn : Double
  effective_vertical_kn : Double
  seismic_horiz_kn : Double
  pore_pressure_kpa : Double
  pore_force_kn : Double
}

///|
/// Complete slice discretization of a slip circle intersecting a slope profile.
#derive(Debug, Eq, ToJson)
pub(all) struct SliceDiscretization {
  circle : SlipCircle
  direction : SlidingDirection
  x_entry : Double
  y_entry : Double
  x_exit : Double
  y_exit : Double
  slices : Array[SliceData]
  crack_water_force_kn : Double
  crack_moment_arm_m : Double
  total_weight_kn : Double
  total_surcharge_kn : Double
  total_pore_force_kn : Double
  chord_length_m : Double
  max_depth_m : Double
  d_over_l : Double
}

///|
/// Equilibrium solution for Fellenius or Bishop's Simplified method.
#derive(Debug, Eq, ToJson)
pub(all) struct MethodResult {
  method_kind : MethodKind
  fs : Double
  iterations : Int32
  min_m_alpha : Double
  min_effective_normal_kn : Double
  resisting_moment_knm : Double
  driving_moment_knm : Double
  moment_residual_rel : Double
  force_residual_rel : Double
  normal_forces_eff_kn : Array[Double]
  shear_forces_mob_kn : Array[Double]
}

///|
/// Equilibrium solution for Janbu's Simplified Method (`F_0`) and empirical correction factor `f_0`.
#derive(Debug, Eq, ToJson)
pub(all) struct JanbuResult {
  uncorrected_fs : Double
  correction_f0 : Double
  corrected_fs : Double
  d_over_l : Double
  b1_coeff : Double
  iterations : Int32
  min_m_alpha : Double
  min_effective_normal_kn : Double
  force_residual_rel : Double
}

///|
/// Sample point `(theta_deg, F_f(theta), F_m(theta))` along Spencer's interslice-angle equilibrium curves.
#derive(Debug, Eq, ToJson)
pub(all) struct SpencerCurvePoint {
  theta_deg : Double
  fs_force : Double
  fs_moment : Double
}

///|
/// Rigorous Spencer (1967) simultaneous force-and-moment equilibrium solution `(F_s, theta*)`.
#derive(Debug, Eq, ToJson)
pub(all) struct SpencerResult {
  fs : Double
  fs_force : Double
  fs_moment : Double
  theta_deg : Double
  closure_gap : Double
  iterations : Int32
  min_denominator : Double
  min_effective_normal_kn : Double
  moment_residual_rel : Double
  force_x_residual_rel : Double
  force_y_residual_rel : Double
  interslice_e_kn : Array[Double]
  interslice_x_kn : Array[Double]
  curve : Array[SpencerCurvePoint]
}

///|
/// Full 4-method limit equilibrium analysis for a given slope profile and slip circle.
#derive(Debug, Eq, ToJson)
pub(all) struct StabilityAnalysis {
  profile_name : String
  discretization : SliceDiscretization
  fellenius : MethodResult
  bishop : MethodResult
  janbu : JanbuResult
  spencer : SpencerResult
}

///|
/// Search domain for critical slip-circle grid + Nelder-Mead optimization.
#derive(Debug, Eq, ToJson)
pub(all) struct SearchBounds {
  xc_min : Double
  xc_max : Double
  yc_min : Double
  yc_max : Double
  radius_min : Double
  radius_max : Double
  nx : Int32
  ny : Int32
  nr : Int32
  x_entry_min : Double?
  x_entry_max : Double?
  x_exit_min : Double?
  x_exit_max : Double?
}

///|
/// Minimum valid factor of safety found over trial radii at grid center `(xc, yc)`.
#derive(Debug, Eq, ToJson)
pub(all) struct SearchGridPoint {
  xc : Double
  yc : Double
  best_radius : Double
  best_fs : Double
}

///|
/// Result of global critical slip-circle search (grid scan + Nelder-Mead simplex refinement).
#derive(Debug, Eq, ToJson)
pub(all) struct CriticalSearchResult {
  objective_method : MethodKind
  bounds : SearchBounds
  evaluated_circles : Int32
  valid_circles : Int32
  grid_best_circle : SlipCircle
  grid_best_fs : Double
  refined_used : Bool
  simplex_evaluations : Int32
  critical_circle : SlipCircle
  critical_fs : Double
  grid_points : Array[SearchGridPoint]
  analysis : StabilityAnalysis
}

///|
/// Configurable thresholds for the independent geotechnical equilibrium audit certificate.
#derive(Debug, Eq, ToJson)
pub(all) struct AuditConfig {
  min_m_alpha : Double
  max_moment_residual_rel : Double
  max_force_residual_rel : Double
  max_spencer_closure_gap : Double
  require_positive_net_normal : Bool
  require_all_slices_positive_normal : Bool
  max_cohesive_tension_ratio : Double
  require_fellenius_le_bishop : Bool
  min_required_fs : Double
}

///|
/// Return the default strict geotechnical audit configuration.
pub fn default_audit_config() -> AuditConfig {
  {
    min_m_alpha: 0.2,
    max_moment_residual_rel: 1.0e-9,
    max_force_residual_rel: 1.0e-9,
    max_spencer_closure_gap: 1.0e-9,
    require_positive_net_normal: true,
    require_all_slices_positive_normal: false,
    max_cohesive_tension_ratio: 0.03,
    require_fellenius_le_bishop: true,
    min_required_fs: 0.0,
  }
}

///|
/// Independent geotechnical equilibrium & physical integrity audit certificate.
#derive(Debug, Eq, ToJson)
pub(all) struct SlopeAuditCertificate {
  certified : Bool
  profile_name : String
  slice_count : Int32
  total_weight_kn : Double
  independent_weight_rel_err : Double
  bishop_min_m_alpha : Double
  bishop_min_effective_normal_kn : Double
  bishop_moment_residual_rel : Double
  spencer_min_effective_normal_kn : Double
  spencer_net_effective_normal_kn : Double
  spencer_tension_slice_count : Int32
  spencer_closure_gap : Double
  spencer_force_x_residual_rel : Double
  spencer_force_y_residual_rel : Double
  spencer_moment_residual_rel : Double
  spencer_theta_deg : Double
  fellenius_le_bishop : Bool
  bishop_fs : Double
  spencer_fs : Double
  canonical_sha256_hex : String
  findings : Array[String]
}

///|
/// Snapshot comparison report between a baseline slope and a remediated/modified slope.
#derive(Debug, Eq, ToJson)
pub(all) struct SlopeDiffReport {
  baseline_name : String
  modified_name : String
  baseline_sha256_hex : String
  modified_sha256_hex : String
  delta_fellenius : Double
  delta_bishop : Double
  delta_janbu : Double
  delta_spencer : Double
  delta_spencer_pct : Double
  delta_theta_deg : Double
  delta_pore_force_kn : Double
  baseline_spencer_fs : Double
  modified_spencer_fs : Double
  baseline_bishop_fs : Double
  modified_bishop_fs : Double
  within_gate : Bool
  summary : String
}

///|
/// Discretized vertical soil slices along a general non-circular / composite piecewise-linear slip surface.
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularDiscretization {
  slip_surface : Array[Point2D]
  direction : SlidingDirection
  ref_x : Double
  ref_y : Double
  x_entry : Double
  y_entry : Double
  x_exit : Double
  y_exit : Double
  slices : Array[SliceData]
  crack_water_force_kn : Double
  crack_moment_arm_m : Double
  total_weight_kn : Double
  total_surcharge_kn : Double
  total_pore_force_kn : Double
  chord_length_m : Double
  max_depth_m : Double
  d_over_l : Double
}

///|
/// Non-circular / composite slip surface stability solution (Janbu Simplified + f0 and rigorous Spencer's Method).
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularAnalysis {
  profile_name : String
  discretization : NonCircularDiscretization
  janbu : JanbuResult
  spencer : SpencerResult
  moment_origin_invariance_err : Double
}

///|
/// Newmark seismic yield acceleration result solving `F_s(k_h = k_y) = 1.0`.
#derive(Debug, Eq, ToJson)
pub(all) struct YieldAccelerationResult {
  profile_name : String
  method_kind : MethodKind
  static_fs : Double
  yield_kh : Double
  kv_ratio : Double
  fs_at_yield : Double
  already_unstable : Bool
  iterations : Int32
  analysis_at_yield : StabilityAnalysis
}

///|
/// Single water-table elevation offset point in a drawdown / seepage sensitivity sweep.
#derive(Debug, Eq, ToJson)
pub(all) struct DrawdownPoint {
  offset_m : Double
  total_pore_force_kn : Double
  fellenius_fs : Double
  bishop_fs : Double
  janbu_fs : Double
  spencer_fs : Double
  spencer_theta_deg : Double
  certified : Bool
}

///|
/// Complete water-table drawdown sensitivity sweep across multiple elevation offsets.
#derive(Debug, Eq, ToJson)
pub(all) struct DrawdownSweepResult {
  profile_name : String
  points : Array[DrawdownPoint]
  monotone_decreasing_with_rise : Bool
}

///|
/// Sample point `(lambda, F_f(lambda), F_m(lambda))` along the Morgenstern-Price / GLE equilibrium curves.
#derive(Debug, Eq, ToJson)
pub(all) struct GleCurvePoint {
  lambda : Double
  fs_force : Double
  fs_moment : Double
}

///|
/// Rigorous Morgenstern-Price (1965) / GLE simultaneous force-and-moment equilibrium solution `(F_s, lambda*)`.
#derive(Debug, Eq, ToJson)
pub(all) struct MorgensternPriceResult {
  interslice_fn : IntersliceFunction
  fs : Double
  fs_force : Double
  fs_moment : Double
  lambda : Double
  equivalent_theta_deg : Double
  closure_gap : Double
  iterations : Int32
  min_denominator : Double
  min_effective_normal_kn : Double
  force_x_residual_rel : Double
  force_y_residual_rel : Double
  moment_residual_rel : Double
  moment_origin_invariance_err : Double
  interslice_e_kn : Array[Double]
  interslice_x_kn : Array[Double]
  curve : Array[GleCurvePoint]
}

///|
/// Result of critical non-circular / composite slip-surface vertex optimization.
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularSearchResult {
  objective_method : MethodKind
  initial_slip : Array[Point2D]
  initial_fs : Double
  critical_slip : Array[Point2D]
  critical_fs : Double
  evaluated_surfaces : Int32
  valid_surfaces : Int32
  improved : Bool
  analysis : NonCircularAnalysis
}

///|
/// Newmark seismic yield acceleration result on a non-circular / composite slip surface solving `F_s(k_h = k_y) = 1.0`.
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularYieldResult {
  profile_name : String
  method_kind : MethodKind
  static_fs : Double
  yield_kh : Double
  kv_ratio : Double
  fs_at_yield : Double
  already_unstable : Bool
  iterations : Int32
  analysis_at_yield : NonCircularAnalysis
}

///|
/// Single water-table elevation offset point in a non-circular drawdown sensitivity sweep.
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularDrawdownPoint {
  offset_m : Double
  total_pore_force_kn : Double
  janbu_fs : Double
  spencer_fs : Double
  spencer_theta_deg : Double
  certified : Bool
}

///|
/// Water-table drawdown sensitivity sweep along a non-circular / composite slip surface.
#derive(Debug, Eq, ToJson)
pub(all) struct NonCircularDrawdownSweepResult {
  profile_name : String
  points : Array[NonCircularDrawdownPoint]
  monotone_decreasing_with_rise : Bool
}

///|
/// Parameter uncertainty specification (coefficients of variation) for a single soil layer.
#derive(Debug, Eq, ToJson)
pub(all) struct LayerUncertainty {
  layer_index : Int32
  cov_cohesion : Double
  cov_friction : Double
  cov_unit_weight : Double
  cov_ru : Double
}

///|
/// Individual parameter sensitivity contribution in Duncan (2000) First-Order Second-Moment (FOSM) reliability analysis.
#derive(Debug, Eq, ToJson)
pub(all) struct FosmSensitivityItem {
  layer_index : Int32
  layer_name : String
  parameter : String
  mean_value : Double
  std_dev : Double
  fs_plus : Double
  fs_minus : Double
  delta_fs_half : Double
  variance_share_pct : Double
}

///|
/// Duncan (2000) First-Order Second-Moment (FOSM) slope reliability result (`beta`, `P_f`, variance breakdown).
#derive(Debug, Eq, ToJson)
pub(all) struct FosmReliabilityResult {
  profile_name : String
  method_kind : MethodKind
  mean_fs : Double
  std_fs : Double
  cov_fs : Double
  beta_normal : Double
  pf_normal : Double
  beta_lognormal : Double
  pf_lognormal : Double
  sensitivities : Array[FosmSensitivityItem]
}

///|
/// Deterministic SplitMix64 + Box-Muller lognormal Monte Carlo probabilistic slope reliability result.
#derive(Debug, Eq, ToJson)
pub(all) struct MonteCarloReliabilityResult {
  profile_name : String
  method_kind : MethodKind
  seed : UInt64
  requested_samples : Int32
  valid_samples : Int32
  failed_convergence_samples : Int32
  mean_fs : Double
  std_fs : Double
  min_fs : Double
  p05_fs : Double
  p50_fs : Double
  p95_fs : Double
  max_fs : Double
  failure_count : Int32
  failure_probability : Double
  beta_empirical : Double
}
