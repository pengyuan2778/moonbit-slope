///|
/// Fredlund & Krahn (1977) Example 1: Homogeneous dry 2H:1V slope (`H = 40 ft = 12.192 m`).
pub fn benchmark_fk77_dry() -> SlopeProfile {
  let c_si = 600.0 * PSF_TO_KPA
  let gam_si = 120.0 * PCF_TO_KN_M3
  {
    name: "Fredlund & Krahn (1977) Ex 1 - Homogeneous Dry",
    source_units: SI,
    ground: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
    ],
    layers: [
      {
        name: "Homogeneous Soil",
        top_boundary: [],
        cohesion_kpa: c_si,
        friction_deg: 20.0,
        unit_weight_kn_m3: gam_si,
        sat_unit_weight_kn_m3: gam_si,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({
      xc: 60.0 * FT_TO_METERS,
      yc: 90.0 * FT_TO_METERS,
      radius: 80.0 * FT_TO_METERS,
    }),
    default_slip_surface: [],
  }
}

///|
/// Exact Imperial (`ft`, `psf`, `pcf`) `.slope` text representation of `benchmark_fk77_dry()` for `< 1e-12` unit-invariance tests.
pub fn benchmark_fk77_dry_imperial_text() -> String {
  serialize_slope(benchmark_fk77_dry(), units=Imperial)
}

///|
/// Fredlund & Krahn (1977) Example 2: Multi-layer slope with a thin weak clay seam beneath the toe (`c' = 0, phi' = 10 deg`).
pub fn benchmark_fk77_weak_layer() -> SlopeProfile {
  let c_si = 600.0 * PSF_TO_KPA
  let gam_si = 120.0 * PCF_TO_KN_M3
  {
    name: "Fredlund & Krahn (1977) Ex 2 - Weak Clay Seam",
    source_units: SI,
    ground: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
    ],
    layers: [
      {
        name: "Upper Clay Slope",
        top_boundary: [],
        cohesion_kpa: c_si,
        friction_deg: 20.0,
        unit_weight_kn_m3: gam_si,
        sat_unit_weight_kn_m3: gam_si,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
      {
        name: "Weak Clay Seam",
        top_boundary: [
          { x: 0.0, y: 15.0 * FT_TO_METERS, },
          { x: 180.0 * FT_TO_METERS, y: 15.0 * FT_TO_METERS, },
        ],
        cohesion_kpa: 0.0,
        friction_deg: 10.0,
        unit_weight_kn_m3: gam_si,
        sat_unit_weight_kn_m3: gam_si,
        ru: 0.0,
        color_hex: "#a37b5c",
      },
      {
        name: "Stiff Foundation Base",
        top_boundary: [
          { x: 0.0, y: 9.0 * FT_TO_METERS, },
          { x: 180.0 * FT_TO_METERS, y: 9.0 * FT_TO_METERS, },
        ],
        cohesion_kpa: 45.0,
        friction_deg: 32.0,
        unit_weight_kn_m3: 21.0,
        sat_unit_weight_kn_m3: 21.5,
        ru: 0.0,
        color_hex: "#7d7468",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({
      xc: 60.0 * FT_TO_METERS,
      yc: 90.0 * FT_TO_METERS,
      radius: 80.0 * FT_TO_METERS,
    }),
    default_slip_surface: [],
  }
}

///|
/// Fredlund & Krahn (1977) Example 2 with embedded composite non-circular `SLIP_SURFACE` along the thin weak clay seam.
pub fn benchmark_fk77_weak_layer_composite() -> SlopeProfile {
  {
    ..benchmark_fk77_weak_layer(),
    name: "Fredlund & Krahn (1977) Ex 2 - Weak Clay Seam (Composite Slip)",
    default_slip_surface: benchmark_fk77_composite_slip(),
  }
}

///|
/// Fredlund & Krahn (1977) Example 3: 2H:1V slope with a rising phreatic water table.
pub fn benchmark_fk77_phreatic() -> SlopeProfile {
  let c_si = 600.0 * PSF_TO_KPA
  let gam_si = 120.0 * PCF_TO_KN_M3
  {
    name: "Fredlund & Krahn (1977) Ex 3 - Phreatic Water Table",
    source_units: SI,
    ground: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
    ],
    layers: [
      {
        name: "Silty Clay Slope",
        top_boundary: [],
        cohesion_kpa: c_si,
        friction_deg: 20.0,
        unit_weight_kn_m3: gam_si,
        sat_unit_weight_kn_m3: 20.0,
        ru: 0.0,
        color_hex: "#cfb085",
      },
    ],
    water_table: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 65.0 * FT_TO_METERS, y: 34.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 46.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 50.0 * FT_TO_METERS, },
    ],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({
      xc: 60.0 * FT_TO_METERS,
      yc: 90.0 * FT_TO_METERS,
      radius: 80.0 * FT_TO_METERS,
    }),
    default_slip_surface: [],
  }
}

///|
/// Remediated horizontal-drainage variant of `benchmark_fk77_phreatic()` lowering the phreatic table for `diff` verification.
pub fn benchmark_fk77_phreatic_drained() -> SlopeProfile {
  let base = benchmark_fk77_phreatic()
  {
    ..base,
    name: "Fredlund & Krahn (1977) Ex 3 - Horizontal Drainage Remediated",
    water_table: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 65.0 * FT_TO_METERS, y: 24.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 31.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 35.0 * FT_TO_METERS, },
    ],
  }
}

///|
/// ACADS Benchmark Example 1(a) (Donald & Giam 1989): `H = 10 m`, 2H:1V, `c' = 3.0 kPa`, `phi' = 19.6 deg`, `gamma = 20.0 kN/m^3` (critical `F_s ~ 0.99-1.00`).
pub fn benchmark_acads_ex1a() -> SlopeProfile {
  {
    name: "ACADS Benchmark EX1(a) (Donald & Giam 1989)",
    source_units: SI,
    ground: [
      { x: 0.0, y: 10.0, },
      { x: 20.0, y: 10.0, },
      { x: 40.0, y: 20.0, },
      { x: 60.0, y: 20.0, },
    ],
    layers: [
      {
        name: "ACADS Homogeneous Soil",
        top_boundary: [],
        cohesion_kpa: 3.0,
        friction_deg: 19.6,
        unit_weight_kn_m3: 20.0,
        sat_unit_weight_kn_m3: 20.0,
        ru: 0.0,
        color_hex: "#d6b78d",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({ xc: 20.0, yc: 38.0, radius: 28.0, }),
    default_slip_surface: [],
  }
}

///|
/// High pore-pressure ratio embankment (`r_u = 0.35`, Bishop & Morgenstern 1960 / Fredlund & Krahn Ex 4).
pub fn benchmark_high_ru() -> SlopeProfile {
  let c_si = 600.0 * PSF_TO_KPA
  let gam_si = 120.0 * PCF_TO_KN_M3
  {
    name: "Bishop-Morgenstern / F&K Ex 4 - High Pore Pressure (ru=0.35)",
    source_units: SI,
    ground: [
      { x: 0.0, y: 20.0 * FT_TO_METERS, },
      { x: 30.0 * FT_TO_METERS, y: 20.0 * FT_TO_METERS, },
      { x: 110.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
      { x: 180.0 * FT_TO_METERS, y: 60.0 * FT_TO_METERS, },
    ],
    layers: [
      {
        name: "High-ru Clay Embankment",
        top_boundary: [],
        cohesion_kpa: c_si,
        friction_deg: 20.0,
        unit_weight_kn_m3: gam_si,
        sat_unit_weight_kn_m3: gam_si,
        ru: 0.35,
        color_hex: "#c49f78",
      },
    ],
    water_table: [],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [],
    tension_crack: None,
    seismic: { kh: 0.0, kv: 0.0, },
    default_circle: Some({
      xc: 60.0 * FT_TO_METERS,
      yc: 90.0 * FT_TO_METERS,
      radius: 80.0 * FT_TO_METERS,
    }),
    default_slip_surface: [],
  }
}

///|
/// Multi-hazard right-facing engineered highway embankment (2 layers + phreatic table + crest surcharge + water-filled tension crack + seismic `kh=0.15, kv=0.05`).
pub fn benchmark_seismic_embankment() -> SlopeProfile {
  {
    name: "Multi-Hazard Seismic Highway Embankment (kh=0.15, kv=0.05)",
    source_units: SI,
    ground: [
      { x: 0.0, y: 20.0, },
      { x: 18.0, y: 20.0, },
      { x: 38.0, y: 10.0, },
      { x: 58.0, y: 10.0, },
    ],
    layers: [
      {
        name: "Compacted Fill",
        top_boundary: [],
        cohesion_kpa: 22.0,
        friction_deg: 28.0,
        unit_weight_kn_m3: 19.0,
        sat_unit_weight_kn_m3: 20.5,
        ru: 0.0,
        color_hex: "#d9b88c",
      },
      {
        name: "Alluvial Clay Foundation",
        top_boundary: [{ x: 0.0, y: 11.5, }, { x: 58.0, y: 11.5, }],
        cohesion_kpa: 18.0,
        friction_deg: 22.0,
        unit_weight_kn_m3: 18.5,
        sat_unit_weight_kn_m3: 19.8,
        ru: 0.0,
        color_hex: "#a88d71",
      },
    ],
    water_table: [
      { x: 0.0, y: 15.0, },
      { x: 18.0, y: 14.2, },
      { x: 38.0, y: 10.0, },
      { x: 58.0, y: 10.0, },
    ],
    water_unit_weight_kn_m3: DEFAULT_WATER_UNIT_WEIGHT_KN_M3,
    surcharges: [
      {
        label: "Highway Traffic",
        x_start: 4.0,
        x_end: 18.0,
        pressure_kpa: 20.0,
      },
    ],
    tension_crack: Some({ depth_m: 1.5, water_depth_m: 0.75, }),
    seismic: { kh: 0.15, kv: 0.05, },
    default_circle: Some({ xc: 31.0, yc: 30.0, radius: 22.0, }),
    default_slip_surface: [],
  }
}

///|
/// Fredlund & Krahn (1977) Example 2 composite non-circular slip surface running horizontally along the thin weak clay seam (`y = 4.2 m`).
pub fn benchmark_fk77_composite_slip() -> Array[Point2D] {
  [
    { x: 5.5, y: 20.0 * FT_TO_METERS, },
    { x: 9.5, y: 4.2, },
    { x: 18.0, y: 4.2, },
    { x: 28.0, y: 4.2, },
    { x: 34.0, y: 9.5, },
    { x: 39.0, y: 15.0, },
    { x: 42.5, y: 60.0 * FT_TO_METERS, },
  ]
}

///|
/// Return the ordered list of built-in geotechnical benchmark identifiers.
pub fn benchmark_names() -> Array[String] {
  [
    "fk77_dry", "fk77_weak_layer", "fk77_phreatic", "fk77_phreatic_drained", "acads_ex1a",
    "high_ru", "seismic_embankment",
  ]
}

///|
/// Look up a built-in geotechnical benchmark profile by canonical identifier.
pub fn benchmark_by_name(name : String) -> Result[SlopeProfile, SlopeError] {
  match name {
    "fk77_dry" => Ok(benchmark_fk77_dry())
    "fk77_weak_layer" => Ok(benchmark_fk77_weak_layer())
    "fk77_phreatic" => Ok(benchmark_fk77_phreatic())
    "fk77_phreatic_drained" => Ok(benchmark_fk77_phreatic_drained())
    "acads_ex1a" => Ok(benchmark_acads_ex1a())
    "high_ru" => Ok(benchmark_high_ru())
    "seismic_embankment" => Ok(benchmark_seismic_embankment())
    other =>
      Err(
        AuditError(
          "Unknown benchmark '" +
          other +
          "' (available: fk77_dry, fk77_weak_layer, fk77_phreatic, fk77_phreatic_drained, acads_ex1a, high_ru, seismic_embankment)",
        ),
      )
  }
}
