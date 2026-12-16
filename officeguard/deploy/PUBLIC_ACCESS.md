# Access OfficeGuard from anywhere (public)

Your Ubuntu laptop server works on the office network after `install_ubuntu.sh`.
To reach it from outside (home laptops, your phone on mobile data, other companies), pick ONE:

## A) Cloudflare Tunnel — recommended (free, HTTPS, no router changes)
Needs a domain name managed in Cloudflare (e.g. officeguard.com).
```bash
# 1. install
curl -L https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb -o cf.deb
sudo dpkg -i cf.deb
# 2. log in and create tunnel
cloudflared tunnel login
cloudflared tunnel create officeguard
cloudflared tunnel route dns officeguard app.yourdomain.com
# 3. config
sudo mkdir -p /etc/cloudflared
sudo tee /etc/cloudflared/config.yml <<CFG
tunnel: officeguard
credentials-file: /root/.cloudflared/<TUNNEL-ID>.json
ingress:
  - hostname: app.yourdomain.com
    service: http://localhost:80
  - service: http_status:404
CFG
sudo cloudflared service install && sudo systemctl enable --now cloudflared
```
If the installer said "dashboard port 8080" (because another website already uses port 80
on this server), write `service: http://localhost:8080` instead.
Then use `"server": "https://app.yourdomain.com"` in every laptop's config.json.
Works even if your internet has no public/static IP.

## B) Port forwarding + Let's Encrypt
Needs a static public IP (or dynamic DNS) and access to the router.
1. Router: forward ports 80 and 443 to this laptop's LAN IP.
2. Point `app.yourdomain.com` (A record) to your public IP.
3. `sudo apt install certbot python3-certbot-nginx && sudo certbot --nginx -d app.yourdomain.com`

## C) Tailscale — private, only your own devices
Install Tailscale on the server, your phone and the laptops. Use the server's Tailscale IP.
Good for your own office only; not for SaaS customers.

> Always use HTTPS when public — otherwise passwords and screen images travel unencrypted.

## Laptop server tips
- Keep it plugged in; the installer disables sleep and lid-close suspend.
- Use a wired connection if possible (live screens use bandwidth).
- Rough sizing: 8 GB RAM handles ~100 laptops; disk ≈ 10–30 GB per 50 laptops with recording on.
- Move to a cloud VPS later by running the same installer there and restoring the backup.
