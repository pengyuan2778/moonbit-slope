#!/usr/bin/env python3
"""46 real subprocess CLI contract tests exercising `tools/slope.cjs`."""

from __future__ import annotations

import json
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "slope.cjs"
EX = ROOT / "examples"


def run_cli(args: list[str], stdin_bytes: bytes | None = None, cwd: Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(cwd or ROOT),
        input=stdin_bytes,
        capture_output=True,
        timeout=30,
    )


def main() -> int:
    passed = 0

    def check(name: str, cond: bool, detail: str = "") -> None:
        nonlocal passed
        if not cond:
            raise AssertionError(f"FAIL [{name}]: {detail}")
        passed += 1

    # 1. --help exits 0 and documents subcommands & schema
    r = run_cli(["--help"])
    out = r.stdout.decode("utf-8")
    check("help_exit_0", r.returncode == 0 and "moonbit.slope.v1" in out and "render-html" in out, out[:200])

    # 2. analyze fk77_dry.slope
    r = run_cli(["analyze", str(EX / "fk77_dry.slope")])
    obj_si = json.loads(r.stdout.decode("utf-8"))
    check(
        "analyze_fk77_dry",
        r.returncode == 0
        and obj_si["ok"] is True
        and obj_si["schema"] == "moonbit.slope.v1"
        and obj_si["audit"]["certified"] is True
        and 2.0 < obj_si["analysis"]["spencer"]["fs"] < 2.15,
        str(obj_si)[:200],
    )

    # 3. analyze fk77_dry_imperial.slope -> exact unit invariance < 1e-12
    r = run_cli(["analyze", str(EX / "fk77_dry_imperial.slope")])
    obj_imp = json.loads(r.stdout.decode("utf-8"))
    drift = abs(obj_si["analysis"]["spencer"]["fs"] - obj_imp["analysis"]["spencer"]["fs"])
    check(
        "analyze_unit_invariance",
        r.returncode == 0 and obj_imp["ok"] is True and drift < 1e-12,
        f"drift={drift}",
    )

    # 4. analyze with explicit --xc --yc --radius override & --slices 40
    r = run_cli([
        "analyze", "--slices", "40", "--xc", "18.288", "--yc", "27.432", "--radius", "24.384",
        str(EX / "fk77_dry.slope"),
    ])
    obj_ov = json.loads(r.stdout.decode("utf-8"))
    check(
        "analyze_circle_override",
        r.returncode == 0 and obj_ov["ok"] is True and len(obj_ov["analysis"]["discretization"]["slices"]) == 40,
        str(r.returncode),
    )

    # 5. analyze partial circle override (--xc without --yc/--radius) -> exit 2
    r = run_cli(["analyze", "--xc", "18.0", str(EX / "fk77_dry.slope")])
    check("analyze_partial_circle_fail", r.returncode == 2, f"rc={r.returncode}")

    # 6. analyze via --stdin
    raw_dry = (EX / "fk77_dry.slope").read_bytes()
    r = run_cli(["analyze", "--stdin"], stdin_bytes=raw_dry)
    obj_stdin = json.loads(r.stdout.decode("utf-8"))
    check(
        "analyze_stdin",
        r.returncode == 0
        and abs(obj_stdin["analysis"]["spencer"]["fs"] - obj_si["analysis"]["spencer"]["fs"]) < 1e-15,
        f"rc={r.returncode}",
    )

    # 7. analyze via '-' dash alias
    r = run_cli(["analyze", "-"], stdin_bytes=raw_dry)
    obj_dash = json.loads(r.stdout.decode("utf-8"))
    check("analyze_dash_stdin", r.returncode == 0 and obj_dash["ok"] is True, f"rc={r.returncode}")

    # 8. analyze UTF-8 BOM + CRLF via stdin
    bom_crlf = b"\xef\xbb\xbf" + raw_dry.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    r = run_cli(["analyze", "--stdin"], stdin_bytes=bom_crlf)
    obj_bom = json.loads(r.stdout.decode("utf-8"))
    check(
        "analyze_utf8_bom_crlf",
        r.returncode == 0
        and abs(obj_bom["analysis"]["spencer"]["fs"] - obj_si["analysis"]["spencer"]["fs"]) < 1e-15,
        f"rc={r.returncode}",
    )

    # 9. analyze JSON input via stdin
    json_model = json.dumps({
        "name": "CLI JSON Test",
        "units": "SI",
        "ground": [[0, 10], [20, 10], [40, 20], [60, 20]],
        "layers": [{"name": "Soil", "cohesion": 3.0, "friction_deg": 19.6, "unit_weight": 20.0}],
        "default_circle": {"xc": 20.0, "yc": 38.0, "radius": 28.0},
    }).encode("utf-8")
    r = run_cli(["analyze", "--stdin"], stdin_bytes=json_model)
    obj_j = json.loads(r.stdout.decode("utf-8"))
    check(
        "analyze_json_input",
        r.returncode == 0 and obj_j["ok"] is True and 0.96 < obj_j["analysis"]["spencer"]["fs"] < 1.02,
        str(obj_j)[:200],
    )

    # 10. search critical slip circle on acads_ex1a.slope
    r = run_cli(["search", "--method", "bishop", "--slices", "25", str(EX / "acads_ex1a.slope")])
    obj_sr = json.loads(r.stdout.decode("utf-8"))
    check(
        "search_acads_ex1a",
        r.returncode == 0
        and obj_sr["ok"] is True
        and 0.96 <= obj_sr["search"]["critical_fs"] <= 1.015
        and len(obj_sr["search"]["grid_points"]) >= 10,
        str(obj_sr.get("search", {}).get("critical_fs")),
    )

    # 11. search with --no-refine
    r = run_cli(["search", "--no-refine", "--slices", "20", str(EX / "acads_ex1a.slope")])
    obj_nr = json.loads(r.stdout.decode("utf-8"))
    check(
        "search_no_refine",
        r.returncode == 0 and obj_nr["ok"] is True and obj_nr["search"]["refined_used"] is False,
        f"rc={r.returncode}",
    )

    # 12. benchmarks subcommand returns all 7 certified benchmarks
    r = run_cli(["benchmarks", "--slices", "30"])
    obj_bm = json.loads(r.stdout.decode("utf-8"))
    check(
        "benchmarks_7_certified",
        r.returncode == 0
        and obj_bm["ok"] is True
        and len(obj_bm["benchmarks"]) == 7
        and all(row["certified"] is True for row in obj_bm["benchmarks"]),
        f"count={len(obj_bm.get('benchmarks', []))}",
    )

    # 13. audit pass (exit 0) on seismic_embankment.slope with --strict-normal
    r = run_cli(["audit", "--strict-normal", str(EX / "seismic_embankment.slope")])
    obj_aud_ok = json.loads(r.stdout.decode("utf-8"))
    check(
        "audit_pass_exit_0",
        r.returncode == 0 and obj_aud_ok["ok"] is True and obj_aud_ok["audit"]["certified"] is True,
        f"rc={r.returncode}",
    )

    # 14. audit fail (exit 3) when --min-fs 2.5 exceeds actual Spencer F_s
    r = run_cli(["audit", "--min-fs", "2.5", str(EX / "fk77_phreatic.slope")])
    obj_aud_fail = json.loads(r.stdout.decode("utf-8"))
    check(
        "audit_min_fs_exit_3",
        r.returncode == 3 and obj_aud_fail["ok"] is True and obj_aud_fail["audit"]["certified"] is False,
        f"rc={r.returncode}",
    )

    # 15. audit fail (exit 3) when --strict-normal flags uncracked cohesive crest tension
    r = run_cli(["audit", "--strict-normal", str(EX / "fk77_dry.slope")])
    obj_aud_st = json.loads(r.stdout.decode("utf-8"))
    check(
        "audit_strict_normal_exit_3",
        r.returncode == 3 and obj_aud_st["ok"] is True and obj_aud_st["audit"]["certified"] is False,
        f"rc={r.returncode}",
    )

    # 16. diff pass (exit 0): phreatic baseline -> horizontal drainage remediation
    r = run_cli(["diff", str(EX / "fk77_phreatic.slope"), str(EX / "fk77_phreatic_drained.slope")])
    obj_diff_ok = json.loads(r.stdout.decode("utf-8"))
    check(
        "diff_remediation_exit_0",
        r.returncode == 0
        and obj_diff_ok["ok"] is True
        and obj_diff_ok["diff"]["within_gate"] is True
        and obj_diff_ok["diff"]["delta_spencer"] > 0.15,
        f"rc={r.returncode}",
    )

    # 17. diff fail (exit 3): dry baseline -> wet phreatic regression
    r = run_cli(["diff", "--max-drop", "0.05", str(EX / "fk77_dry.slope"), str(EX / "fk77_phreatic.slope")])
    obj_diff_fail = json.loads(r.stdout.decode("utf-8"))
    check(
        "diff_regression_exit_3",
        r.returncode == 3
        and obj_diff_fail["ok"] is True
        and obj_diff_fail["diff"]["within_gate"] is False
        and obj_diff_fail["diff"]["delta_spencer"] < -0.25,
        f"rc={r.returncode}",
    )

    # 18. render-svg section mode with --search
    r = run_cli(["render-svg", "--mode", "section", "--search", "--slices", "20", "--title", "ACADS <Test>", str(EX / "acads_ex1a.slope")])
    svg_sec = r.stdout.decode("utf-8")
    check(
        "render_svg_section",
        r.returncode == 0 and svg_sec.startswith("<svg ") and "</svg>" in svg_sec and "ACADS &lt;Test&gt;" in svg_sec,
        svg_sec[:120],
    )

    # 19. render-svg spencer mode
    r = run_cli(["render-svg", "--mode", "spencer", str(EX / "fk77_dry.slope")])
    svg_sp = r.stdout.decode("utf-8")
    check(
        "render_svg_spencer",
        r.returncode == 0 and svg_sp.startswith("<svg ") and "Ff(theta)" in svg_sp and "Fm(theta)" in svg_sp,
        svg_sp[:120],
    )

    # 20. render-html report to stdout
    r = run_cli(["render-html", str(EX / "seismic_embankment.slope")])
    html = r.stdout.decode("utf-8")
    check(
        "render_html_stdout",
        r.returncode == 0 and html.startswith("<!DOCTYPE html>") and "</html>" in html and "<svg " in html,
        html[:120],
    )

    with tempfile.TemporaryDirectory(prefix="slope-cli-test-") as td:
        tmp = Path(td)

        # 21. --out --exclusive atomic write creates target SVG
        svg_out = tmp / "section.svg"
        r = run_cli(["render-svg", "--out", str(svg_out), "--exclusive", str(EX / "fk77_weak_layer.slope")])
        meta = json.loads(r.stdout.decode("utf-8"))
        check(
            "out_exclusive_create",
            r.returncode == 0 and meta["ok"] is True and svg_out.is_file() and svg_out.read_text(encoding="utf-8").startswith("<svg "),
            f"rc={r.returncode}",
        )

        # 22. --out --exclusive collision on existing file MUST exit 2 without overwriting
        orig_bytes = svg_out.read_bytes()
        r = run_cli(["render-svg", "--out", str(svg_out), "--exclusive", str(EX / "fk77_dry.slope")])
        check(
            "out_exclusive_collision_exit_2",
            r.returncode == 2 and svg_out.read_bytes() == orig_bytes,
            f"rc={r.returncode}",
        )

        # 23. --out without --exclusive writes HTML file cleanly
        html_out = tmp / "report.html"
        r = run_cli(["render-html", "--out", str(html_out), str(EX / "fk77_phreatic.slope")])
        meta_h = json.loads(r.stdout.decode("utf-8"))
        check(
            "render_html_out_file",
            r.returncode == 0 and meta_h["ok"] is True and html_out.read_text(encoding="utf-8").startswith("<!DOCTYPE html>"),
            f"rc={r.returncode}",
        )

        # 24. Non-ASCII + space path + cross-CWD invocation
        sub = tmp / "边坡 算例 dir"
        sub.mkdir()
        copied = sub / "测试 slope.slope"
        copied.write_bytes(raw_dry)
        out_nonascii = sub / "结果 输出.json"
        r = run_cli(["analyze", "--out", str(out_nonascii), str(copied)], cwd=tmp)
        check(
            "non_ascii_space_path_cross_cwd",
            r.returncode == 0 and out_nonascii.is_file() and json.loads(out_nonascii.read_text(encoding="utf-8"))["ok"] is True,
            f"rc={r.returncode}",
        )

        # 25. Invalid raw UTF-8 bytes fail closed with exit 2
        bad_utf8 = tmp / "bad_utf8.slope"
        bad_utf8.write_bytes(b"SLOPE_V1\nNAME \xff\xfe bad\n")
        r = run_cli(["analyze", str(bad_utf8)])
        check("invalid_utf8_exit_2", r.returncode == 2, f"rc={r.returncode}")

        # 26. Valid UTF-16 LE BOM + CRLF and UTF-16 BE BOM + CRLF produce < 1e-15 Fs drift
        utf16_le = tmp / "fk77_utf16le.slope"
        utf16_le.write_bytes(b"\xff\xfe" + raw_dry.decode("utf-8").replace("\n", "\r\n").encode("utf-16-le"))
        r = run_cli(["analyze", str(utf16_le)])
        obj_le = json.loads(r.stdout.decode("utf-8"))
        check(
            "utf16_le_bom_parity",
            r.returncode == 0
            and abs(obj_le["analysis"]["spencer"]["fs"] - obj_si["analysis"]["spencer"]["fs"]) < 1e-15,
            f"rc={r.returncode}",
        )

        # 27. Valid UTF-16 BE BOM + CRLF produces < 1e-15 Fs drift
        utf16_be = tmp / "fk77_utf16be.slope"
        utf16_be.write_bytes(b"\xfe\xff" + raw_dry.decode("utf-8").replace("\n", "\r\n").encode("utf-16-be"))
        r = run_cli(["analyze", str(utf16_be)])
        obj_be = json.loads(r.stdout.decode("utf-8"))
        check(
            "utf16_be_bom_parity",
            r.returncode == 0
            and abs(obj_be["analysis"]["spencer"]["fs"] - obj_si["analysis"]["spencer"]["fs"]) < 1e-15,
            f"rc={r.returncode}",
        )

        # 28. Truncated odd-length UTF-16 LE BOM fails closed with exit 2
        bad_utf16 = tmp / "bad_utf16.slope"
        bad_utf16.write_bytes(b"\xff\xfe\x41")
        r = run_cli(["analyze", str(bad_utf16)])
        check("truncated_utf16_exit_2", r.returncode == 2, f"rc={r.returncode}")

        # 29. Malformed .slope syntax returns ok=false JSON with 1-based line number and exit 2
        bad_slope = tmp / "bad_directive.slope"
        bad_slope.write_text("SLOPE_V1\nNAME Bad\nUNITS SI\nUNKNOWN_DIRECTIVE 123\n", encoding="utf-8")
        r = run_cli(["analyze", str(bad_slope)])
        obj_err = json.loads(r.stdout.decode("utf-8"))
        check(
            "malformed_slope_line_diag_exit_2",
            r.returncode == 2 and obj_err["ok"] is False and "Line 4" in obj_err["message"],
            str(obj_err),
        )

        # 30. Negative-control audit P0-5: steep high-friction toe (m_alpha < 0.2) returns exit 3
        bad_ma = tmp / "steep_toe_low_m_alpha.slope"
        bad_ma.write_text(
            "SLOPE_V1\nNAME Steep Toe Low m_alpha\nUNITS SI\nCIRCLE 25.0 22.0 17.0\n"
            "GROUND\n  0 10\n  20 10\n  35 20\n  60 20\nEND\n"
            "LAYER Undrained Clay | c=14.0 phi=2.0 gamma=19.0\nEND\n"
            "LAYER Toe Gravel | c=0.5 phi=40.0 gamma=20.0\n  0 10.5\n  17 10.5\n  19 4.0\n  60 4.0\nEND\n",
            encoding="utf-8",
        )
        r = run_cli(["audit", str(bad_ma)])
        obj_ma = json.loads(r.stdout.decode("utf-8"))
        check(
            "audit_negative_control_m_alpha_exit_3",
            r.returncode == 3
            and obj_ma["ok"] is True
            and obj_ma["audit"]["certified"] is False
            and obj_ma["audit"]["bishop_min_m_alpha"] < 0.2
            and any("m_alpha" in f for f in obj_ma["audit"]["findings"]),
            f"rc={r.returncode} ma={obj_ma.get('audit', {}).get('bishop_min_m_alpha')}",
        )

    # 31. noncircular subcommand on Fredlund & Krahn weak clay seam composite slip
    r = run_cli(["noncircular", "--slip", "fk77_composite", "--slices", "30", str(EX / "fk77_weak_layer.slope")])
    obj_nc = json.loads(r.stdout.decode("utf-8"))
    check(
        "noncircular_fk77_composite",
        r.returncode == 0
        and obj_nc["ok"] is True
        and obj_nc["audit"]["certified"] is True
        and obj_nc["noncircular"]["moment_origin_invariance_err"] < 1e-11
        and obj_nc["noncircular"]["spencer"]["closure_gap"] < 1e-10,
        str(obj_nc)[:200],
    )

    # 32. yield-accel subcommand solves Newmark ky where Spencer Fs(ky) == 1.0
    r = run_cli(["yield-accel", "--method", "spencer", str(EX / "fk77_phreatic.slope")])
    obj_ky = json.loads(r.stdout.decode("utf-8"))
    check(
        "yield_accel_spencer",
        r.returncode == 0
        and obj_ky["ok"] is True
        and abs(obj_ky["yield_acceleration"]["fs_at_yield"] - 1.0) < 1e-10
        and 0.15 < obj_ky["yield_acceleration"]["yield_kh"] < 0.40,
        str(obj_ky)[:200],
    )

    # 33. drawdown subcommand verifies strict monotonic stability change across offsets
    r = run_cli(["drawdown", "--offsets", "-4,-2,0,1,2", str(EX / "fk77_phreatic.slope")])
    obj_dd = json.loads(r.stdout.decode("utf-8"))
    check(
        "drawdown_monotonic_sweep",
        r.returncode == 0
        and obj_dd["ok"] is True
        and obj_dd["drawdown"]["monotone_decreasing_with_rise"] is True
        and len(obj_dd["drawdown"]["points"]) == 5,
        str(obj_dd)[:200],
    )

    # 34. Missing input file exits 2
    r = run_cli(["analyze", str(EX / "does_not_exist_12345.slope")])
    check("missing_file_exit_2", r.returncode == 2, f"rc={r.returncode}")

    # 35. Unknown subcommand exits 2
    r = run_cli(["nonexistent-cmd", str(EX / "fk77_dry.slope")])
    check("unknown_subcmd_exit_2", r.returncode == 2, f"rc={r.returncode}")

    # 36. --exclusive without --out exits 2
    r = run_cli(["analyze", "--exclusive", str(EX / "fk77_dry.slope")])
    check("exclusive_without_out_exit_2", r.returncode == 2, f"rc={r.returncode}")

    # 37. gle circular HalfSine + certified audit
    r = run_cli(["gle", "--fn", "half_sine", str(EX / "fk77_dry.slope")])
    obj_gle = json.loads(r.stdout.decode("utf-8"))
    check(
        "gle_circular_half_sine",
        r.returncode == 0
        and obj_gle["ok"] is True
        and obj_gle["audit"]["certified"] is True
        and obj_gle["morgenstern_price"]["closure_gap"] < 1e-10
        and obj_gle["morgenstern_price"]["moment_origin_invariance_err"] < 1e-11,
        str(obj_gle)[:200],
    )

    # 38. gle Constant matches circular Spencer Fs identically (< 1e-11)
    r = run_cli(["gle", "--fn", "constant", str(EX / "fk77_dry.slope")])
    obj_gle_c = json.loads(r.stdout.decode("utf-8"))
    check(
        "gle_constant_equals_spencer",
        r.returncode == 0
        and abs(obj_gle_c["morgenstern_price"]["fs"] - obj_si["analysis"]["spencer"]["fs"]) < 1e-11,
        str(obj_gle_c)[:200],
    )

    # 39. noncircular reads embedded SLIP_SURFACE directly without --slip
    r = run_cli(["noncircular", str(EX / "fk77_weak_layer_composite.slope")])
    obj_nc_emb = json.loads(r.stdout.decode("utf-8"))
    check(
        "noncircular_embedded_slip_surface",
        r.returncode == 0
        and obj_nc_emb["ok"] is True
        and obj_nc_emb["audit"]["certified"] is True
        and abs(obj_nc_emb["noncircular"]["spencer"]["fs"] - obj_nc["noncircular"]["spencer"]["fs"]) < 1e-12,
        str(obj_nc_emb)[:200],
    )

    # 40. noncircular --search vertex optimization
    r = run_cli([
        "noncircular", "--search", "--method", "spencer", "--max-passes", "4",
        "--slip", "6.0,6.096;11.0,5.2;20.0,5.2;29.0,5.5;36.0,11.0;43.0,18.288",
        str(EX / "fk77_weak_layer.slope"),
    ])
    obj_nc_sr = json.loads(r.stdout.decode("utf-8"))
    check(
        "noncircular_search_improves",
        r.returncode == 0
        and obj_nc_sr["ok"] is True
        and obj_nc_sr["noncircular_search"]["improved"] is True
        and obj_nc_sr["noncircular_search"]["critical_fs"] < obj_nc_sr["noncircular_search"]["initial_fs"],
        str(obj_nc_sr)[:200],
    )

    # 41. gle --noncircular on embedded SLIP_SURFACE
    r = run_cli(["gle", "--noncircular", "--fn", "half_sine", str(EX / "fk77_weak_layer_composite.slope")])
    obj_gle_nc = json.loads(r.stdout.decode("utf-8"))
    check(
        "gle_noncircular_half_sine",
        r.returncode == 0
        and obj_gle_nc["ok"] is True
        and obj_gle_nc["surface_type"] == "noncircular"
        and obj_gle_nc["audit"]["certified"] is True,
        str(obj_gle_nc)[:200],
    )

    # 42. audit --noncircular pass (exit 0) and --min-fs 2.0 fail (exit 3)
    r_ok = run_cli(["audit", "--noncircular", str(EX / "fk77_weak_layer_composite.slope")])
    r_fail = run_cli(["audit", "--noncircular", "--min-fs", "2.0", str(EX / "fk77_weak_layer_composite.slope")])
    check(
        "audit_noncircular_exit_0_and_3",
        r_ok.returncode == 0 and r_fail.returncode == 3,
        f"ok={r_ok.returncode} fail={r_fail.returncode}",
    )

    # 43. yield-accel --noncircular on embedded SLIP_SURFACE
    r = run_cli(["yield-accel", "--noncircular", "--method", "spencer", str(EX / "fk77_weak_layer_composite.slope")])
    obj_ky_nc = json.loads(r.stdout.decode("utf-8"))
    check(
        "yield_accel_noncircular",
        r.returncode == 0
        and obj_ky_nc["ok"] is True
        and abs(obj_ky_nc["yield_acceleration"]["fs_at_yield"] - 1.0) < 1e-10,
        str(obj_ky_nc)[:200],
    )

    # 44. render-svg & render-html --noncircular --with-gle
    r_svg = run_cli(["render-svg", "--noncircular", "--with-gle", str(EX / "fk77_weak_layer_composite.slope")])
    r_htm = run_cli(["render-html", "--noncircular", "--with-gle", str(EX / "fk77_weak_layer_composite.slope")])
    s_svg = r_svg.stdout.decode("utf-8")
    s_htm = r_htm.stdout.decode("utf-8")
    check(
        "render_noncircular_svg_and_html",
        r_svg.returncode == 0
        and s_svg.startswith("<svg ")
        and "Morgenstern-Price (half_sine)" in s_svg
        and r_htm.returncode == 0
        and s_htm.startswith("<!DOCTYPE html>")
        and "Non-Circular Composite" in s_htm,
        s_svg[:120],
    )

    # 45. reliability FOSM and deterministic Monte Carlo
    r_fosm = run_cli(["reliability", "--mode", "fosm", "--cov-c", "0.2", "--cov-phi", "0.1", str(EX / "fk77_dry.slope")])
    r_mc = run_cli(["reliability", "--mode", "mc", "--samples", "50", "--seed", "777", str(EX / "fk77_dry.slope")])
    obj_fosm = json.loads(r_fosm.stdout.decode("utf-8"))
    obj_mc = json.loads(r_mc.stdout.decode("utf-8"))
    check(
        "reliability_fosm_and_mc",
        r_fosm.returncode == 0
        and obj_fosm["ok"] is True
        and obj_fosm["reliability"]["beta_lognormal"] > 2.5
        and r_mc.returncode == 0
        and obj_mc["ok"] is True
        and obj_mc["reliability"]["valid_samples"] == 50,
        str(obj_fosm)[:200],
    )

    # 46. Whitespace-only numeric flag fails closed with exit 2
    r = run_cli(["audit", "--min-fs", "   ", str(EX / "fk77_dry.slope")])
    check("whitespace_numeric_flag_exit_2", r.returncode == 2, f"rc={r.returncode}")

    print(f"PASS All {passed}/46 Node.js CLI consumer contract tests passed!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
