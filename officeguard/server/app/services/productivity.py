"""Classify app / website usage as productive, neutral or unproductive."""
UNPRODUCTIVE = frozenset({
    "youtube.com", "facebook.com", "instagram.com", "tiktok.com", "netflix.com", "x.com", "twitter.com",
    "reddit.com", "twitch.tv", "snapchat.com", "pinterest.com", "9gag.com", "primevideo.com", "roblox.com",
    "steam.exe", "spotify.exe", "epicgameslauncher.exe", "discord.exe", "battle.net.exe",
})
NEUTRAL = frozenset({
    "explorer.exe", "unknown", "lockapp.exe", "searchhost.exe", "web.whatsapp.com", "whatsapp.exe",
    "shellexperiencehost.exe", "applicationframehost.exe", "taskmgr.exe", "systemsettings.exe",
})


def classify(app: str, domain: str = "") -> str:
    app, domain = (app or "").lower(), (domain or "").lower()
    if domain:
        if domain in UNPRODUCTIVE or any(domain.endswith("." + d) for d in UNPRODUCTIVE):
            return "unproductive"
        if domain in NEUTRAL:
            return "neutral"
        return "productive"
    if app in UNPRODUCTIVE:
        return "unproductive"
    if app in NEUTRAL:
        return "neutral"
    return "productive"
