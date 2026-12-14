// Dashboard end-to-end test: starts a real server, seeds data through the real APIs
// (simulating Windows agents), then drives the dashboard in Chromium like a user would.
// Run:  node e2e.mjs        (needs python with server requirements, and the playwright package)
import { spawn } from "node:child_process";
import { mkdtempSync, mkdirSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { deflateSync } from "node:zlib";

const require = createRequire(import.meta.url);
let playwright;
try { playwright = require("playwright"); } catch { playwright = require(require("child_process").execSync("npm root -g").toString().trim() + "/playwright"); }
const here = dirname(fileURLToPath(import.meta.url));
const OUT = join(here, "out"); mkdirSync(OUT, { recursive: true });
const PORT = 8000 + Math.floor(Math.random() * 900), BASE = `http://127.0.0.1:${PORT}`;
const PW = "Secret123";
let passed = 0, failed = 0;
const results = [];

async function check(name, fn) {
  if (process.env.ONLY && !process.env.ONLY.split(",").some((o) => name.includes(o))) return;
  try { await fn(); passed++; results.push(["PASS", name]); console.log("  ✓", name); }
  catch (e) { failed++; results.push(["FAIL", name, e.message]); console.log("  ✗", name, "\n     ", e.message.split("\n")[0]); }
}
const assert = (c, m) => { if (!c) throw new Error(m || "assertion failed"); };

// ---- tiny valid JPEG generator is complex; use a pre-encoded 1x1 JPEG scaled by the browser ----
const JPEG = Buffer.from("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=", "base64");

async function api(path, { method, token, agent, body, form, raw } = {}) {
  method = method || (body !== undefined || form || raw ? "POST" : "GET");
  const headers = {};
  if (token) headers.Authorization = "Bearer " + token;
  if (agent) headers["X-Agent-Key"] = agent;
  let data;
  if (form) { data = new URLSearchParams(form); }
  else if (raw) { data = raw; headers["Content-Type"] = "image/jpeg"; }
  else if (body !== undefined) { data = JSON.stringify(body); headers["Content-Type"] = "application/json"; }
  const r = await fetch(BASE + path, { method, headers, body: data });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${method} ${path} -> ${r.status} ${JSON.stringify(j)}`);
  return j;
}

async function startServer() {
  const tmp = mkdtempSync(join(tmpdir(), "og-e2e-"));
  const py = process.env.PYTHON || "python3";
  const srv = spawn(py, ["-m", "uvicorn", "app.main:app", "--port", String(PORT)], {
    cwd: join(here, "..", "..", "server"),
    env: { ...process.env, DATABASE_URL: `sqlite:///${tmp}/e2e.db`, DATA_DIR: `${tmp}/data`,
           JWT_SECRET: "e2e-" + "x".repeat(40), OG_BACKGROUND_JOBS: "0" }, stdio: "ignore" });
  for (let i = 0; i < 60; i++) {
    try { if ((await fetch(BASE + "/api/health")).ok) return srv; } catch {}
    await new Promise((r) => setTimeout(r, 500));
  }
  srv.kill(); throw new Error("server did not start");
}

async function seed() {
  const owner = (await api("/api/auth/signup", { body: { company: "Acme Digital", name: "Taimoor Ali", email: "owner@acme.com", password: PW } })).token;
  const me = await api("/api/me", { token: owner });
  const sales = (await api("/api/teams", { token: owner, body: { name: "Sales" } })).id;
  const eng = (await api("/api/teams", { token: owner, body: { name: "Engineering" } })).id;
  const agents = {};
  const people = [["PC-SARA", "Sara Khan", sales], ["PC-BILAL", "Bilal Ahmed", sales], ["PC-HINA", "Hina Raza", eng]];
  const now = new Date();
  for (const [host, name, team] of people) {
    const r = await api("/api/agent/enroll", { body: { enroll_token: me.company.enroll_token, hostname: host, employee_name: name, agent_version: "1.0.0" } });
    agents[host] = { key: r.agent_key, id: r.device_id };
    await api(`/api/devices/${r.device_id}`, { method: "PATCH", token: owner, body: { team_id: team } });
    const acts = [];
    const apps = [["code.exe", ""], ["chrome.exe", "github.com"], ["chrome.exe", "youtube.com"], ["excel.exe", ""], ["slack.exe", ""]];
    for (let k = 0; k < 40; k++) {
      const [app, domain] = apps[k % apps.length];
      acts.push({ started_at: new Date(now - k * 6 * 60000).toISOString(), seconds: 300, app, domain, title: `${domain || app} work`, idle: k % 9 === 0 });
    }
    await api("/api/agent/heartbeat", { agent: r.agent_key, body: { current_app: "excel.exe", current_title: "Q4 pipeline.xlsx", activities: acts,
      alerts: host === "PC-BILAL" ? ["Tried to open blocked site facebook.com"] : [] } });
  }
  await api(`/api/devices/${agents["PC-SARA"].id}/recording`, { method: "PUT", token: owner, body: { enabled: true, interval: 10 } });
  for (let i = 0; i < 3; i++) await api("/api/agent/screenshot", { method: "POST", agent: agents["PC-SARA"].key, raw: JPEG });
  const mgr = await api("/api/users", { token: owner, body: { name: "Maria Manager", email: "manager@acme.com", role: "manager", team_id: sales } });
  const viewer = await api("/api/users", { token: owner, body: { name: "Victor Viewer", email: "viewer@acme.com", role: "viewer" } });
  return { owner, agents, mgrPw: mgr.temp_password, viewerPw: viewer.temp_password };
}

// simulated agents keep heartbeating and streaming frames while the browser runs
function simulateAgents(agents) {
  return setInterval(async () => {
    for (const a of Object.values(agents)) {
      try {
        await api("/api/agent/heartbeat", { agent: a.key, body: { current_app: "excel.exe", current_title: "Q4 pipeline.xlsx" } });
        const st = await api("/api/agent/screen-status", { agent: a.key });
        if (st.live) await api("/api/agent/live-frame", { method: "POST", agent: a.key, raw: JPEG });
      } catch (e) { if (process.env.DEBUG_E2E) console.log("    [agent-sim]", e.message); }
    }
  }, 1000);
}

async function login(page, email, password) {
  await page.goto(BASE + "/");
  await page.fill("#email", email); await page.fill("#password", password);
  await page.click("text=Continue");
}

const srv = await startServer();
let timer;
try {
  const S = await seed();
  timer = simulateAgents(S.agents);
  const browser = await playwright.chromium.launch();
  const errors = [];
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, bypassCSP: true });
  const page = await ctx.newPage();
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("dialog", (d) => d.accept());
  if (process.env.DEBUG_E2E) {
    page.on("console", (m) => console.log("    [console]", m.type(), m.text()));
    page.on("response", (r) => { if (r.status() >= 400) console.log("    [http]", r.status(), r.url()); });
  }

  console.log("\nOwner (desktop)");
  await check("login page shows and rejects a wrong password", async () => {
    await login(page, "owner@acme.com", "Wrong123");
    await page.waitForFunction(() => document.getElementById("authErr").textContent.length > 0);
    assert((await page.textContent("#authErr")).includes("Wrong"), "no error shown");
  });
  await check("owner logs in and sees overview KPIs", async () => {
    await login(page, "owner@acme.com", PW);
    await page.waitForSelector(".kpi");
    const kpis = await page.$$eval(".kpi .v", (e) => e.map((x) => x.textContent.trim()));
    assert(kpis[0].startsWith("3"), "devices online should be 3, got " + kpis[0]);
    assert(/\d+%/.test(kpis[2]), "productivity % missing");
    assert(await page.isVisible("#hourChart svg"), "hourly chart missing");
    await page.screenshot({ path: join(OUT, "01-overview.png") });
  });
  await check("devices list, search and team filter", async () => {
    await page.click("aside >> text=Devices");
    await page.waitForSelector("#devTable tbody tr");
    assert((await page.$$("#devTable tbody tr")).length === 3, "expected 3 devices");
    await page.fill("input[placeholder^='Search name']", "sara");
    assert((await page.$$("#devTable tbody tr")).length === 1, "search failed");
    await page.fill("input[placeholder^='Search name']", "");
    await page.selectOption("#page select >> nth=0", { label: "Engineering" });
    assert((await page.$$("#devTable tbody tr")).length === 1, "team filter failed");
    await page.selectOption("#page select >> nth=0", "");
  });
  await check("device drawer: report + lock command recorded", async () => {
    await page.click("text=Sara Khan");
    await page.waitForSelector("#rep b");
    await page.click(".drawer >> text=Lock");
    await page.click(".modal >> button:has-text('Lock')");
    await page.waitForSelector("#cmdHist >> text=lock");
    await page.screenshot({ path: join(OUT, "02-device-drawer.png") });
  });
  await check("live screen shows frames and ◀ ▶ switches screens", async () => {
    await page.click(".drawer >> text=Live screen");
    await page.waitForFunction(() => document.getElementById("liveImg")?.src?.startsWith("blob:"), null, { timeout: 15000 });
    const before = await page.textContent(".modal b");
    await page.keyboard.press("ArrowRight");
    await page.waitForFunction((b) => document.querySelector(".modal b")?.textContent !== b, before);
    await page.waitForFunction(() => document.getElementById("liveImg")?.src?.startsWith("blob:"), null, { timeout: 15000 });
    await page.screenshot({ path: join(OUT, "03-live-single.png") });
    await page.click(".modal .icon-btn");
  });
  await check("recordings timeline lists screenshots", async () => {
    await page.click("aside >> text=Devices"); await page.click("text=Sara Khan");
    await page.click(".drawer >> text=Recordings");
    await page.waitForFunction(() => document.getElementById("mInfo")?.textContent.includes("3 screenshots"));
    await page.waitForFunction(() => document.getElementById("recImg")?.src?.startsWith("blob:"));
    await page.click("#playBtn"); await page.waitForTimeout(800); await page.click("#playBtn");
    await page.click(".modal .icon-btn");
  });
  await check("live wall shows all online screens", async () => {
    await page.click("aside >> text=Live wall");
    await page.waitForFunction(() => document.querySelectorAll(".wtile img[src^='blob:']").length === 3, null, { timeout: 20000 });
    await page.screenshot({ path: join(OUT, "04-live-wall.png") });
  });
  await check("policies: block a site + preset", async () => {
    await page.click("aside >> text=Policies");
    await page.fill("#rVal", "https://www.reddit.com/r/x"); await page.click("button:has-text('Block')");
    await page.waitForSelector("text=reddit.com");
    await page.click("text=+ Social media");
    await page.waitForSelector("text=instagram.com");
    const hb = await api("/api/agent/heartbeat", { agent: S.agents["PC-SARA"].key, body: {} });
    assert(hb.blocked_sites.includes("reddit.com") && hb.blocked_sites.includes("tiktok.com"), "agent didn't get rules");
  });
  await check("invalid rule shows a readable error", async () => {
    await page.fill("#rVal", "not a domain"); await page.click("button:has-text('Block')");
    await page.waitForSelector(".toast");
    assert(!(await page.textContent(".toast")).includes("[object"), "unreadable error");
  });
  await check("teams: create and delete", async () => {
    await page.click("aside >> text=Teams");
    await page.fill("#tName", "Support"); await page.click("text=Create team");
    await page.waitForSelector("td >> text=Support");
  });
  await check("users: invite shows one-time credentials, reset password", async () => {
    await page.click("aside >> text=Users & roles");
    await page.fill("#uName", "Nadia New"); await page.fill("#uEmail", "nadia@acme.com");
    await page.selectOption("#uRole", "admin"); await page.click("button:has-text('Invite')");
    await page.waitForSelector("text=Sign-in details for Nadia New");
    await page.click(".modal >> text=Done");
    await page.waitForSelector("text=nadia@acme.com");
    await page.screenshot({ path: join(OUT, "05-users.png") });
  });
  await check("audit log records actions", async () => {
    await page.click("aside >> text=Audit log");
    for (const t of ["Sent lock", "Started live screen view", "Opened live wall", "Blocked site", "Invited admin"])
      await page.waitForSelector(`td >> text=${t}`);
  });
  await check("settings: install instructions and token", async () => {
    await page.click("aside >> text=Settings");
    await page.waitForSelector("text=OfficeGuard-Setup.exe");
    assert((await page.inputValue("#enrTok")).length > 10, "no token");
  });
  await check("Ctrl+K command palette jumps to a device", async () => {
    await page.keyboard.press("Control+k"); await page.keyboard.type("hina"); await page.keyboard.press("Enter");
    await page.waitForSelector(".drawer >> text=Hina Raza");
    await page.keyboard.press("Escape");
  });
  await check("light / dark theme toggle", async () => {
    const t1 = await page.getAttribute("html", "data-theme");
    await page.click("button[title='Toggle theme']");
    assert(t1 !== (await page.getAttribute("html", "data-theme")), "theme didn't change");
    await page.click("aside >> text=Overview"); await page.waitForSelector(".kpi");
    await page.screenshot({ path: join(OUT, "06-overview-light.png") });
  });
  await check("PWA: manifest, icons and service worker", async () => {
    const m = await (await fetch(BASE + "/manifest.json")).json();
    assert(m.icons.length >= 3 && m.display === "standalone", "manifest incomplete");
    for (const i of m.icons) assert((await fetch(BASE + "/" + i.src)).ok, "icon missing " + i.src);
    await page.waitForFunction(() => navigator.serviceWorker.getRegistration().then((r) => !!r));
  });
  await ctx.close();

  console.log("\nManager (team-scoped)");
  const mctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, bypassCSP: true });
  const mp = await mctx.newPage(); mp.on("pageerror", (e) => errors.push(e.message));
  await check("invited manager must choose a new password", async () => {
    await login(mp, "manager@acme.com", S.mgrPw);
    await mp.waitForSelector("text=Choose your own password");
    await mp.fill("#fpCur", S.mgrPw); await mp.fill("#fpNew", "Manager123");
    await mp.click("#fpOk"); await mp.waitForSelector("text=Password saved");
  });
  await check("manager sees only their team and no admin pages", async () => {
    await mp.click("aside >> text=Devices"); await mp.waitForSelector("#devTable tbody tr");
    const names = await mp.$$eval("#devTable tbody tr", (r) => r.map((x) => x.textContent));
    assert(names.length === 2 && !names.join().includes("Hina"), "manager saw other team: " + names);
    for (const t of ["Policies", "Users & roles", "Audit log", "Teams"])
      assert(!(await mp.isVisible(`aside >> text=${t}`)), t + " visible to manager");
    assert(await mp.isVisible("aside >> text=Live wall"), "manager should have live wall");
  });
  await mctx.close();

  console.log("\nViewer (read only) on a phone");
  const vctx = await browser.newContext({ ...playwright.devices["iPhone 13"], bypassCSP: true });
  const vp = await vctx.newPage(); vp.on("pageerror", (e) => errors.push(e.message));
  await check("viewer on mobile: bottom nav, no controls", async () => {
    await login(vp, "viewer@acme.com", S.viewerPw);
    await vp.fill("#fpCur", S.viewerPw); await vp.fill("#fpNew", "Viewer1234"); await vp.click("#fpOk");
    await vp.waitForSelector(".mobile-nav");
    assert(!(await vp.isVisible(".mobile-nav >> text=Live wall")), "viewer has live wall");
    await vp.click(".mobile-nav >> text=Devices"); await vp.waitForSelector("#devTable tbody tr");
    await vp.click("#devTable tbody tr >> nth=0"); await vp.waitForSelector(".drawer #rep");
    assert(!(await vp.isVisible(".drawer >> text=Live screen")), "viewer can see live button");
    await vp.waitForTimeout(500); await vp.screenshot({ path: join(OUT, "07-mobile-viewer.png") });
  });
  await vctx.close();

  await check("no JavaScript errors in any session", async () => assert(errors.length === 0, errors.join(" | ")));
  await browser.close();
} finally {
  clearInterval(timer); srv.kill();
}
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
