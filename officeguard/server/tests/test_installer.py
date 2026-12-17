"""Download button for the laptop installer."""
from app.core.config import settings


def test_installer_missing(client):
    assert client.get("/api/installer").json() == {"available": False}
    assert client.get("/download/OfficeGuard-Setup.exe").status_code == 404


def test_installer_download(client):
    d = settings.data_dir / "downloads"
    d.mkdir(parents=True, exist_ok=True)
    (d / "OfficeGuard-Setup.exe").write_bytes(b"MZ" + b"\0" * 1000)
    info = client.get("/api/installer").json()
    assert info["available"] and info["size"] == 1002 and info["url"] == "/download/OfficeGuard-Setup.exe"
    r = client.get(info["url"])  # no login needed: useless without the enrollment token
    assert r.status_code == 200 and r.content[:2] == b"MZ"
    assert 'filename="OfficeGuard-Setup.exe"' in r.headers["content-disposition"]
