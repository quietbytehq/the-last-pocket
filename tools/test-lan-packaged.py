#!/usr/bin/env python3
"""Verify actual exported game executables communicate over loopback ENet."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

def main():
    executable = Path(sys.argv[1]).resolve()
    if not executable.is_file():
        raise RuntimeError("Pass the path to the exported game executable")
    base = Path(tempfile.mkdtemp(prefix="last-pocket-packaged-lan-"))
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0));port = s.getsockname()[1]
    if port == 65535:
        port = 28772
    processes, logs = [], []
    print(f"Packaged peer logs: {base}", flush=True)
    try:
        for role in ("host", "guest"):
            env = os.environ.copy()
            env["XDG_DATA_HOME"] = str(base / role / "data")
            env["XDG_CONFIG_HOME"] = str(base / role / "config")
            env["APPDATA"] = str(base / role / "roaming")
            Path(env["APPDATA"]).mkdir(parents=True, exist_ok=True)
            log = (base / f"{role}.log").open("w", encoding="utf-8");logs.append(log)
            processes.append(subprocess.Popen([str(executable), "--headless", "--", f"--lan-smoke-{role}={port}", f"--lan-smoke-folder={base}"], cwd=executable.parent, env=env, stdout=log, stderr=subprocess.STDOUT))
        deadline = time.monotonic() + 50
        while any(p.poll() is None for p in processes):
            if time.monotonic() > deadline:
                raise RuntimeError("Packaged peers timed out")
            for role in ("host", "guest"):
                report = base / f"{role}-report"
                if report.exists() and json.loads(report.read_text())["failures"]:
                    raise RuntimeError(f"Packaged {role} failed")
            time.sleep(0.1)
        total = 0
        for role, process in zip(("host", "guest"), processes):
            log = (base / f"{role}.log").read_text(encoding="utf-8", errors="replace")
            if process.returncode or any(x in log for x in ("SCRIPT ERROR", "Parse Error", "Compile Error")):
                raise RuntimeError(f"Packaged {role} did not run cleanly")
            report = json.loads((base / f"{role}-report").read_text())
            if report["failures"]:
                raise RuntimeError(f"Packaged {role} assertions failed")
            total += report["checks"]
        print(f"PASS: {total} exported-executable LAN assertions", flush=True)
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill();process.wait()
        for log in logs:
            log.close()
        for role in ("host", "guest"):
            path = base / f"{role}.log"
            if path.exists():
                print(f"--- {role} ---\n{path.read_text(encoding='utf-8', errors='replace')[-7000:]}")
if __name__ == "__main__":
    main()
