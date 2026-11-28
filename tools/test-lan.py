#!/usr/bin/env python3
"""Exercise production ENet/RPC paths using two independent Godot processes.

Uses loopback only. It does not claim two-machine or inter-VLAN verification.
"""
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")

def free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]

def main():
    base = Path(tempfile.mkdtemp(prefix="last-pocket-lan-"))
    game_port, discovery_port = free_port(), free_port()
    while game_port == discovery_port:
        discovery_port = free_port()
    processes, handles = [], []
    print(f"Loopback peer logs: {base}", flush=True)
    try:
        for role in ("host", "guest"):
            env = os.environ.copy()
            env["XDG_DATA_HOME"] = str(base / role / "data")
            env["XDG_CONFIG_HOME"] = str(base / role / "config")
            env["APPDATA"] = str(base / role / "roaming")
            Path(env["APPDATA"]).mkdir(parents=True, exist_ok=True)
            log = (base / f"{role}.log").open("w", encoding="utf-8")
            handles.append(log)
            cmd = [GODOT, "--headless", "--path", str(ROOT), "--script", "tests/lan_peer.gd", "--",
                   f"--role={role}", f"--run-dir={base}", f"--port={game_port}", f"--discovery={discovery_port}"]
            processes.append(subprocess.Popen(cmd, env=env, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT))
        deadline = time.monotonic() + 230
        while any(p.poll() is None for p in processes):
            if time.monotonic() > deadline:
                raise RuntimeError("Two-peer test timed out")
            for role in ("host", "guest"):
                report = base / f"{role}-report"
                if report.exists() and json.loads(report.read_text()).get("failures"):
                    raise RuntimeError(f"{role} peer reported a failed assertion")
            for p in processes:
                if p.poll() not in (None, 0):
                    raise RuntimeError("Godot peer exited unsuccessfully")
            time.sleep(0.25)
        total = 0
        for role in ("host", "guest"):
            log = (base / f"{role}.log").read_text(encoding="utf-8", errors="replace")
            if any(text in log for text in ("SCRIPT ERROR", "Parse Error", "Compile Error")):
                raise RuntimeError(f"{role} had a script error")
            report = json.loads((base / f"{role}-report").read_text())
            total += report["checks"]
            if report["failures"]:
                raise RuntimeError(f"{role} reported failures")
        print(f"PASS: {total} independent-peer assertions; all nine modes", flush=True)
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        for handle in handles:
            handle.close()
        for role in ("host", "guest"):
            path = base / f"{role}.log"
            if path.exists():
                print(f"--- {role} ---\n{path.read_text(encoding='utf-8', errors='replace')[-10000:]}")

if __name__ == "__main__":
    main()
