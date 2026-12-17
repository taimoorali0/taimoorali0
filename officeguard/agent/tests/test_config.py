import json

from officeguard_agent.config import Config, clean_server


def test_clean_server_accepts_browser_addresses():
    assert clean_server("192.168.100.21:8090") == "http://192.168.100.21:8090"
    assert clean_server(" http://192.168.100.21:8090/#overview ") == "http://192.168.100.21:8090"
    assert clean_server("http://og.example.com/download/OfficeGuard-Setup.exe") == "http://og.example.com"
    assert clean_server("https://og.example.com/") == "https://og.example.com"
    assert clean_server("") == ""


def test_config_cleans_server_on_load(tmp_path):
    p = tmp_path / "config.json"
    p.write_text(json.dumps({"server": "192.168.100.21:8090/#settings", "enroll_token": "x" * 20}))
    assert Config.load(p).server == "http://192.168.100.21:8090"
