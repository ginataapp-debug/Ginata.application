"""Run Ginata's offline regression checks. Never deploy or use a live workspace."""
import argparse
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--report", type=Path, default=Path("host-checks.json"))
parser.add_argument("--flutter", default=shutil.which("flutter") or "flutter")
parser.add_argument("--python", default=sys.executable)
parser.add_argument("--only", choices=["backend", "frontend", "metadata", "holiday"])
args = parser.parse_args()
jobs = {
    "backend": (ROOT, [args.python, "-m", "pytest", "-q", "backend/tests"]),
    "frontend": (ROOT / "frontend", [
        args.flutter, "test", "--no-pub", "--concurrency=3",
        "--dart-define=STOREFRONT_SHARING=true", "-r", "expanded",
    ]),
    "metadata": (ROOT, [args.python, "scripts/test_site_metadata.py"]),
    "holiday": (ROOT, ["node", "scripts/test_holiday_interactions.mjs"]),
}
report = {"utc": datetime.datetime.now(datetime.timezone.utc).isoformat(), "checks": {}}
for name, (cwd, cmd) in jobs.items():
    if args.only and name != args.only:
        continue
    started = time.monotonic()
    env = dict(os.environ, PYTHONUTF8="1")
    if name == "backend":
        # tests/conftest.py generates and disposes its own temporary SQLite DB.
        if "_test_database" not in (ROOT / "backend/tests/conftest.py").read_text():
            raise SystemExit("Check isolation of backend test database before proceeding")
        env["DATABASE_URL"] = "sqlite:///:memory:"
    print("Running", name, flush=True)
    try:
        with tempfile.TemporaryFile() as output:
            result = subprocess.run(cmd, cwd=cwd, env=env, stdout=output,
                                    stderr=subprocess.STDOUT, timeout=1200, check=False)
            output.seek(0)
            lines = output.read().decode("utf-8", "replace").splitlines()
        ok = result.returncode == 0
        if name == "backend" and any(re.search(r"\d+ skipped", line) for line in lines[-4:]):
            print("Skipped backend tests. Configure a disposable local ginata_test database for PostgreSQL coverage.")
            ok = False
        if name == "frontend" and lines and "~" in lines[-1]:
            ok = False
        for line in lines[-(1 if ok else 14):]:
            print(line)
        status = "passed" if ok else "review"
    except (OSError, subprocess.TimeoutExpired) as exc:
        status = "blocked"
        print(type(exc).__name__, "while running", name)
    report["checks"][name] = {"status": status, "seconds": round(time.monotonic()-started, 1)}
    args.report.write_text(json.dumps(report, indent=2), encoding="utf8")
sys.exit(int(any(entry["status"] != "passed" for entry in report["checks"].values())))
