#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="slope-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        env = os.environ.copy()
        run_cmd(["moon", "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd(
                ["moon", "-C", str(receiver), "check", "--target", target, "--deny-warn"],
                ws,
                env,
            )
            out = run_cmd(
                ["moon", "-C", str(receiver), "run", ".", "--target", target],
                ws,
                env,
            )
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True
            assert payload["fk77_fellenius_fs"] < payload["fk77_bishop_fs"]
            assert 2.0 < payload["fk77_spencer_fs"] < 2.15
            assert payload["unit_drift_fs"] < 1e-12
            assert 0.96 <= payload["acads_critical_fs"] <= 1.015
            assert 0.9 < payload["noncircular_spencer_fs"] < 1.65
            assert payload["noncircular_certified"] is True
            assert 2.0 < payload["gle_dry_halfsine_fs"] < 2.15
            assert 0.9 < payload["gle_nc_halfsine_fs"] < 1.65
            assert payload["fosm_beta_lognormal"] > 2.5
            assert 1.8 < payload["mc_mean_fs"] < 2.3
            assert payload["nc_svg_len"] > 3000
            assert payload["nc_html_len"] > 6000
            assert 0.15 < payload["phreatic_yield_kh"] < 0.40
            assert payload["drawdown_monotone"] is True
            assert payload["drainage_delta_spencer"] > 0.15
            assert payload["drainage_within_gate"] is True
            assert payload["seismic_certified"] is True
            assert len(payload["seismic_sha256"]) == 64
            assert payload["section_svg_len"] > 3000
            assert payload["spencer_svg_len"] > 1500
            assert payload["html_len"] > 8000
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | FK77={payload['fk77_spencer_fs']:.4f} "
                f"| NC={payload['noncircular_spencer_fs']:.4f} | ky={payload['phreatic_yield_kh']:.4f} "
                f"| ACADS={payload['acads_critical_fs']:.4f} | drift={payload['unit_drift_fs']:.2e}"
            )

        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in (
                "noncircular_certified",
                "drawdown_monotone",
                "drainage_within_gate",
                "seismic_certified",
                "seismic_sha256",
            ):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            for fk in (
                "fk77_fellenius_fs",
                "fk77_bishop_fs",
                "fk77_janbu_fs",
                "fk77_spencer_fs",
                "fk77_spencer_theta_deg",
                "unit_drift_fs",
                "acads_critical_fs",
                "noncircular_spencer_fs",
                "gle_dry_halfsine_fs",
                "gle_nc_halfsine_fs",
                "fosm_beta_lognormal",
                "mc_mean_fs",
                "phreatic_yield_kh",
                "drainage_delta_spencer",
            ):
                assert abs(cur[fk] - base[fk]) < 1e-11, (
                    f"Float mismatch on {fk}: js={base[fk]} vs {t}={cur[fk]}"
                )

    print("PASS Standalone public-package consumer verified identical on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
