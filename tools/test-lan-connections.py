#!/usr/bin/env python3
"""Loopback-only admission, timeout and cleanup checks using independent processes."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from importlib.util import spec_from_file_location, module_from_spec

ROOT = Path(__file__).resolve().parents[1]
spec = spec_from_file_location("lan_test", ROOT / "tools/test-lan.py")
helpers = module_from_spec(spec)
spec.loader.exec_module(helpers)

def main():
    base = Path(tempfile.mkdtemp(prefix="last-pocket-lan-edges-"))
    port, scan = helpers.free_port(), helpers.free_port()
    while port == scan:
        scan = helpers.free_port()
    children, logs, roles = [], [], []
    print(f"Connection test logs: {base}", flush=True)
    def launch(role, target=None):
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(base / role / "data")
        env["XDG_CONFIG_HOME"] = str(base / role / "config")
        env["APPDATA"] = str(base / role / "roaming")
        Path(env["APPDATA"]).mkdir(parents=True, exist_ok=True)
        log = (base / f"{role}.log").open("w", encoding="utf-8")
        process = subprocess.Popen([helpers.GODOT, "--headless", "--path", str(ROOT), "--script", "tests/lan_edge_peer.gd", "--",
            f"--role={role}", f"--run-dir={base}", f"--port={target or port}", f"--discovery={scan}"], env=env, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        children.append(process);logs.append(log);roles.append(role)
    def wait(name, timeout=35):
        deadline = time.monotonic() + timeout
        while not (base / name).exists():
            if time.monotonic() > deadline:
                raise RuntimeError(f"Timed out waiting for {name}")
            for role in roles:
                report = base / f"{role}-edge-report"
                if report.exists() and json.loads(report.read_text())["failures"]:
                    raise RuntimeError(f"{role} failed")
            time.sleep(0.1)
    try:
        launch("host");wait("host-ready")
        launch("bad_version");wait("bad_version-rejected")
        launch("bad_profile");wait("bad_profile-rejected")
        launch("guest");wait("lobby-connected")
        launch("full");wait("full-rejected")
        wait("reserved-seat")
        launch("imposter");wait("imposter-rejected")
        wait("host-complete")
        launch("unreachable", helpers.free_port())
        for process in children:
            process.wait(timeout=20)
            if process.returncode:
                raise RuntimeError("Peer exited unsuccessfully")
        total = 0
        for role in roles:
            text = (base / f"{role}.log").read_text(encoding="utf-8", errors="replace")
            if any(item in text for item in ("SCRIPT ERROR", "Parse Error", "Compile Error")):
                raise RuntimeError(f"{role} script error")
            report = json.loads((base / f"{role}-edge-report").read_text())
            if report["failures"]:
                raise RuntimeError(f"{role} assertions failed")
            total += report["checks"]
        print(f"PASS: {total} independent-process connection assertions", flush=True)
    finally:
        for process in children:
            if process.poll() is None:
                process.terminate()
        for process in children:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill();process.wait()
        for log in logs:
            log.close()
        for role in roles:
            print(f"--- {role} ---\n{(base / (role + '.log')).read_text(encoding='utf-8', errors='replace')[-5000:]}")
if __name__ == "__main__":
    main()
