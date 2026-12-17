"""Installer smoke test for CI (Windows, admin). Starts a server, silently installs
OfficeGuard-Setup.exe, then verifies enrollment, heartbeat and a real live-screen frame."""
import glob
import os
import subprocess
import sys
import time
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parents[2]
URL = "http://127.0.0.1:8765"


def step(msg):
    print(f"\n=== {msg}", flush=True)


def wait_for(fn, timeout, what):
    t = time.time()
    while time.time() - t < timeout:
        try:
            v = fn()
            if v:
                return v
        except Exception:
            pass
        time.sleep(2)
    raise SystemExit(f"FAILED: {what} (waited {timeout}s)")


def main():
    env = {**os.environ, "DATABASE_URL": "sqlite:///smoke.db", "DATA_DIR": "smoke-data",
           "JWT_SECRET": "smoke-" + "x" * 40}
    srv = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "8765"],
                           cwd=ROOT / "server", env=env)
    try:
        wait_for(lambda: requests.get(URL + "/api/health").ok, 60, "server start")
        tok = requests.post(URL + "/api/auth/signup", json={"company": "CI", "name": "CI Admin",
                                                            "email": "ci@example.com", "password": "CiSecret123"}).json()["token"]
        H = {"Authorization": "Bearer " + tok}
        enroll = requests.get(URL + "/api/me", headers=H).json()["company"]["enroll_token"]

        step("silent install")
        setup = glob.glob(str(ROOT / "agent" / "dist" / "OfficeGuard-Setup-*.exe"))[0]
        rc = subprocess.run([setup, "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", f"/SERVER={URL}",
                             f"/TOKEN={enroll}", "/EMPLOYEE=CI Runner", "/LOG=install.log"]).returncode
        print("installer exit code", rc)
        assert rc == 0, "installer failed"
        cfg = Path(os.environ["PROGRAMDATA"]) / "OfficeGuard" / "config.json"
        print(cfg.read_text())
        assert URL in cfg.read_text()

        step("scheduled task")
        out = subprocess.run(["schtasks", "/Query", "/TN", "OfficeGuard", "/V", "/FO", "LIST"],
                             capture_output=True, text=True).stdout
        print(out)
        assert "SYSTEM" in out.upper()

        step("device enrolls and reports")
        dev = wait_for(lambda: [d for d in requests.get(URL + "/api/devices", headers=H).json() if d["online"]],
                       120, "device online")[0]
        print(dev)
        assert dev["employee_name"] == "CI Runner"

        step("live screen frame from the real Windows desktop")
        def frame():
            requests.post(f"{URL}/api/devices/{dev['id']}/live", headers=H)
            r = requests.get(f"{URL}/api/devices/{dev['id']}/live.jpg", headers=H)
            return r.content if r.ok else None
        jpg = wait_for(frame, 90, "live frame")
        Path("live-frame.jpg").write_bytes(jpg)
        print(f"live frame received: {len(jpg)} bytes")

        step("remote message command delivered")
        requests.post(f"{URL}/api/devices/{dev['id']}/commands", headers=H, json={"action": "message", "payload": "CI test"})
        wait_for(lambda: requests.get(f"{URL}/api/devices/{dev['id']}/commands", headers=H).json()[0]["status"] == "done",
                 90, "command done")

        step("block rule applied to hosts file")
        requests.post(URL + "/api/rules", headers=H, json={"kind": "site", "value": "example-blocked.com"})
        hosts = Path(r"C:\Windows\System32\drivers\etc\hosts")
        wait_for(lambda: "example-blocked.com" in hosts.read_text(errors="ignore"), 90, "hosts updated")

        step("agent runs as SYSTEM (employees cannot close it)")
        print(subprocess.run(["tasklist", "/V", "/FI", "IMAGENAME eq officeguard.exe"], capture_output=True, text=True).stdout)

        import shutil
        shutil.copytree(Path(os.environ["PROGRAMDATA"]) / "OfficeGuard" / "logs", "agent-logs", dirs_exist_ok=True)
        step("uninstall cleans up")
        unins = glob.glob(os.path.join(os.environ["ProgramFiles"], "OfficeGuard", "unins*.exe"))[0]
        subprocess.run([unins, "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART"], check=True)
        time.sleep(5)
        assert "example-blocked.com" not in hosts.read_text(errors="ignore"), "hosts not cleaned"
        assert subprocess.run(["schtasks", "/Query", "/TN", "OfficeGuard"], capture_output=True).returncode != 0
        print("\nALL WINDOWS SMOKE CHECKS PASSED")
    finally:
        srv.terminate()


if __name__ == "__main__":
    main()
