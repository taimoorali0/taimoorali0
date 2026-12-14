from datetime import datetime, timezone

from officeguard_agent.activity import Tracker, domain_from, matches_blocked


def test_domain_from_titles():
    cases = {
        ("chrome.exe", "github.com/acme/app - Google Chrome"): "github.com",
        ("msedge.exe", "YouTube - Personal - Microsoft Edge"): "youtube.com",
        ("chrome.exe", "(3) Facebook - Google Chrome"): "facebook.com",
        ("firefox.exe", "Inbox (12) - ali@acme.com - Gmail — Mozilla Firefox"): "acme.com",
        ("chrome.exe", "Home / X - Google Chrome"): "x.com",
        ("chrome.exe", "New Tab - Google Chrome"): "",
        ("excel.exe", "youtube.com links.xlsx - Excel"): "",   # not a browser
        ("chrome.exe", ""): "",
        ("brave.exe", "www.daraz.pk - Brave"): "daraz.pk",
    }
    for (app, title), want in cases.items():
        assert domain_from(app, title) == want, (app, title)


def test_matches_blocked():
    assert matches_blocked("facebook.com", ["facebook.com"])
    assert matches_blocked("m.facebook.com", ["facebook.com"])
    assert not matches_blocked("notfacebook.com", ["facebook.com"])
    assert not matches_blocked("", ["facebook.com"])


def test_tracker_merges_and_splits():
    t = Tracker(idle_after=120)
    now = datetime(2026, 1, 1, tzinfo=timezone.utc)
    for _ in range(3):
        t.sample("excel.exe", "Budget", 0, 5, now)
    t.sample("chrome.exe", "YouTube - Google Chrome", 0, 5, now)
    t.sample("chrome.exe", "YouTube - Google Chrome", 300, 5, now)  # became idle
    segs = t.collect()
    assert [(s.app, s.seconds, s.domain, s.idle) for s in segs] == [
        ("excel.exe", 15, "", False), ("chrome.exe", 5, "youtube.com", False), ("chrome.exe", 5, "", True)]
    assert t.collect() == []


def test_tracker_caps_segment_length():
    t = Tracker()
    for _ in range(200):
        t.sample("code.exe", "x", 0, 5)
    segs = t.collect()
    assert sum(s.seconds for s in segs) == 1000 and max(s.seconds for s in segs) <= Tracker.MAX_SEGMENT + 5


def test_segment_json_truncates_title():
    t = Tracker()
    t.sample("a.exe", "x" * 2000, 0, 5)
    assert len(t.collect()[0].to_json()["title"]) == 500
