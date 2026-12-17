/* ======================= core ======================= */
const API = location.origin;
let token = localStorage.getItem("og_token"), me = null, signup = false, page = "overview";
let teamsCache = [], devicesCache = [];
const $ = id => document.getElementById(id);
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const fmt = s => { s = Math.round(s||0); const h = Math.floor(s/3600), m = Math.floor(s%3600/60); return h ? `${h}h ${m}m` : `${m}m`; };
const ago = t => { if(!t) return "never"; const s=(Date.now()-new Date(t+"Z"))/1000; return s<60?"just now":s<3600?Math.floor(s/60)+"m ago":s<86400?Math.floor(s/3600)+"h ago":Math.floor(s/86400)+"d ago"; };
const initials = n => (n||"?").split(/\s+/).map(x=>x[0]).slice(0,2).join("").toUpperCase();
const can = { control: () => ["owner","admin","manager"].includes(me.role), admin: () => ["owner","admin"].includes(me.role) };
const I = { // icons
  overview:'<path d="M3 13h8V3H3zM13 21h8V11h-8zM3 21h8v-6H3zM13 3v6h8V3z"/>',
  devices:'<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M2 20h20"/>',
  policies:'<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/>',
  wall:'<rect x="3" y="3" width="8" height="8" rx="1.5"/><rect x="13" y="3" width="8" height="8" rx="1.5"/><rect x="3" y="13" width="8" height="8" rx="1.5"/><rect x="13" y="13" width="8" height="8" rx="1.5"/>',
  alerts:'<path d="M6 8a6 6 0 1 1 12 0c0 7 3 8 3 8H3s3-1 3-8M10 20a2 2 0 0 0 4 0"/>',
  teams:'<circle cx="9" cy="8" r="3.5"/><path d="M2 20c0-3.5 3-6 7-6s7 2.5 7 6M17 4.5a3.5 3.5 0 0 1 0 7M22 20c0-2.6-1.6-4.7-4-5.6"/>',
  users:'<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/>',
  audit:'<path d="M9 4h6M8 2h8v4H8zM6 4H5a1 1 0 0 0-1 1v15a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1V5a1 1 0 0 0-1-1h-1M8 12h8M8 16h5"/>',
  settings:'<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
  logout:'<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>',
};
const icon = k => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${I[k]}</svg>`;
const PAGES = [
  {id:"overview",label:"Overview",show:()=>true},
  {id:"devices",label:"Devices",show:()=>true},
  {id:"wall",label:"Live wall",show:()=>can.control()},
  {id:"alerts",label:"Alerts",show:()=>true},
  {id:"policies",label:"Policies",show:()=>can.admin(),group:"Manage"},
  {id:"teams",label:"Teams",show:()=>can.admin()},
  {id:"users",label:"Users & roles",show:()=>can.admin()},
  {id:"audit",label:"Audit log",show:()=>can.admin()},
  {id:"settings",label:"Settings",show:()=>true},
];

async function api(path, opts = {}) {
  const r = await fetch(API + path, {...opts, headers: {"Content-Type":"application/json", Authorization:"Bearer "+token, ...(opts.headers||{})}});
  if (r.status === 401) { logout(); throw new Error("Session expired"); }
  const j = await r.json().catch(()=>({})); if (!r.ok) throw new Error(j.detail || "Something went wrong"); return j;
}
const NICON={success:"✓",info:"i",warning:"!",critical:"⛔",request:"✋"};
function toast(msg, o={}){
  let box=$("toasts"); if(!box){ box=document.createElement("div"); box.id="toasts"; box.setAttribute("aria-live","polite"); document.body.appendChild(box); }
  while(box.children.length>=4) box.firstElementChild.remove();
  const level=o.level||"success", ms=o.ms||(level==="critical"||o.title?6000:3200);
  const t=document.createElement("div"); t.className=`ntf ${level}${o.onclick?" click":""}${o.title?"":" one"}`; t.setAttribute("role","status");
  t.innerHTML=`<div class="ic">${NICON[level]||"i"}</div><div style="min-width:0;flex:1">${o.title?`<div class="tt">${esc(o.title)}</div><div class="bd">${esc(msg)}</div>`:`<div class="tt" style="font-weight:550">${esc(msg)}</div>`}</div><button class="x" aria-label="Dismiss">✕</button><div class="pg" style="animation-duration:${ms}ms"></div>`;
  const close=()=>{ if(t.classList.contains("out")) return; t.classList.add("out"); setTimeout(()=>t.remove(),250); };
  t.querySelector(".x").onclick=e=>{ e.stopPropagation(); close(); };
  if(o.onclick) t.onclick=()=>{ o.onclick(); close(); };
  let timer=setTimeout(close,ms); t.onmouseenter=()=>{ clearTimeout(timer); t.querySelector(".pg").style.animationPlayState="paused"; };
  t.onmouseleave=()=>{ timer=setTimeout(close,1500); };
  box.appendChild(t); return t;
}
function toggleTheme(){ const t = document.documentElement.dataset.theme==="dark"?"light":"dark"; document.documentElement.dataset.theme=t; localStorage.setItem("og_theme",t); if(page==="overview") render(); }
document.documentElement.dataset.theme = localStorage.getItem("og_theme") || "dark";

/* ======================= auth ======================= */
function toggleSignup(){ signup=!signup; $("signupFields").classList.toggle("hidden",!signup);
  $("authTitle").textContent = signup ? "Create your workspace" : "Welcome back";
  $("authSub").textContent = signup ? "Free for up to 5 devices" : "Sign in to your workspace";
  $("authSwitch").textContent = signup ? "← I already have an account" : "New company? Create a workspace →"; }
async function doAuth(){
  $("authErr").textContent = "";
  try {
    let r;
    if (signup) r = await fetch(API+"/api/auth/signup",{method:"POST",headers:{"Content-Type":"application/json"},
      body:JSON.stringify({company:$("company").value,name:$("name").value,email:$("email").value,password:$("password").value})});
    else r = await fetch(API+"/api/auth/login",{method:"POST",body:new URLSearchParams({username:$("email").value,password:$("password").value})});
    const j = await r.json(); if (!r.ok) throw new Error(j.detail);
    token = j.token || j.access_token; localStorage.setItem("og_token", token); start();
  } catch(e){ $("authErr").textContent = e.message; }
}
function logout(){ localStorage.removeItem("og_token"); token=null; closeLayer(); closeNotifs(); clearInterval(pollTimer); pollTimer=null; $("toasts")?.remove(); $("appView").classList.add("hidden"); $("authView").classList.remove("hidden"); }

/* ======================= navigation ======================= */
function buildNav(){
  let html = `<div class="brand"><div class="logo">◆</div>OfficeGuard</div>`;
  PAGES.filter(p=>p.show()).forEach(p=>{
    if(p.group) html += `<div class="navlabel">${p.group}</div>`;
    html += `<button class="nav ${page===p.id?'on':''}" data-p="${p.id}" onclick="go('${p.id}')">${icon(p.id)}${p.label}</button>`;
  });
  html += `<div class="who"><div class="avatar">${esc(initials(me.name))}</div><div style="min-width:0;flex:1"><div style="font-weight:600;font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(me.name)}</div><div class="sub">${esc(me.company.name)} · <span style="text-transform:capitalize">${me.role}</span></div></div><button class="icon-btn" style="width:30px;height:30px" title="Log out" onclick="logout()">${icon("logout").replace('<svg','<svg width="15" height="15"')}</button></div>`;
  $("sidebar").innerHTML = html;
  $("mobileNav").innerHTML = (can.control()?["overview","devices","wall","alerts","settings"]:["overview","devices","alerts","settings"]).map(id=>`<button class="nav ${page===id?'on':''}" data-p="${id}" onclick="go('${id}')">${icon(id)}${PAGES.find(p=>p.id===id).label}</button>`).join("");
  updateBadge();
}
function go(p){ stopWall(); closeNotifs(); page=p; history.replaceState(null,"","#"+p); buildNav(); render(); }
async function render(silent){
  const P = PAGES.find(x=>x.id===page) || PAGES[0]; $("pageTitle").textContent = P.label;
  if(!silent) $("page").innerHTML = `<div class="card empty">Loading…</div>`;
  try { await ({overview:pOverview,devices:pDevices,wall:pWall,alerts:pAlerts,policies:pPolicies,teams:pTeams,users:pUsers,audit:pAudit,settings:pSettings})[P.id](); }
  catch(e){ $("page").innerHTML = `<div class="card empty">${esc(e.message)}</div>`; }
}

/* ======================= overview ======================= */
async function pOverview(){
  const [o] = await Promise.all([api(`/api/overview?days=1&tz_offset=${-new Date().getTimezoneOffset()}`), loadTeams()]);
  if(page!=="overview") return;
  const c = o.categories, tot = (c.productive||0)+(c.neutral||0)+(c.unproductive||0) || 1;
  const pct = k => ((c[k]||0)/tot*100);
  const barList = (rows) => { const mx = Math.max(1,...rows.map(r=>r.seconds));
    return rows.length ? rows.map(r=>`<div class="r"><div class="n">${esc(r.name)}</div><div class="t">${fmt(r.seconds)}</div><div class="track"><div class="fill ${r.category}" style="width:${r.seconds/mx*100}%"></div></div></div>`).join("") : `<div class="empty">No activity yet today</div>`; };
  $("page").innerHTML = `
  <div class="grid kpis">
    <div class="card kpi"><div class="l">Devices online</div><div class="v">${o.online}<span class="sub" style="font-size:15px"> / ${o.devices}</span></div></div>
    <div class="card kpi"><div class="l">Active time today</div><div class="v">${fmt(o.active_seconds)}</div><div class="sub">Idle ${fmt(o.idle_seconds)}</div></div>
    <div class="card kpi"><div class="l">Productivity</div><div class="v">${o.productivity==null?'—':o.productivity+'%'}</div><div class="sub">productive vs unproductive time</div></div>
    <div class="card kpi"><div class="l">Alerts (24h)</div><div class="v" style="color:${o.alerts_24h?'var(--bad)':'inherit'}">${o.alerts_24h}</div><div class="sub"><a href="#" onclick="go('alerts');return false">View alerts →</a></div></div>
  </div>
  <div class="grid two" style="margin-top:16px">
    <div class="card"><h3>Activity by hour</h3><div class="sub">Active time across all devices today, your local time</div><div class="chart" id="hourChart"></div></div>
    <div class="card"><h3>Time breakdown</h3><div class="sub">How active time was spent</div>
      <div class="row" style="margin-top:14px;gap:20px;flex-wrap:nowrap"><div class="ring" style="--p:${o.productivity??0}"><div><div><b>${o.productivity??'—'}</b><div class="sub">score</div></div></div></div>
      <div style="flex:1;min-width:0"><div class="seg">${["productive","neutral","unproductive"].map(k=>pct(k)?`<div title="${k}" style="width:${pct(k)}%;background:var(--${k==='productive'?'good':k==='neutral'?'neutral':'bad'})"></div>`:'').join("")||'<div style="flex:1;background:var(--panel2)"></div>'}</div>
      <div class="legend" style="flex-direction:column;gap:6px">${[["productive","good","Productive"],["neutral","neutral","Neutral"],["unproductive","bad","Unproductive"]].map(([k,v,l])=>`<span><i style="background:var(--${v})"></i>${l} · <b>${fmt(c[k])}</b></span>`).join("")}</div></div></div></div>
  </div>
  <div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(280px,1fr));margin-top:16px">
    <div class="card bars"><h3>Top apps</h3>${barList(o.top_apps)}</div>
    <div class="card bars"><h3>Top websites</h3>${barList(o.top_sites)}</div>
    <div class="card"><h3>People</h3>${o.people.length?`<table><tbody>${o.people.map(p=>`<tr class="click" onclick="openDevice(${p.device_id})"><td><div class="row" style="flex-wrap:nowrap"><div class="avatar" style="width:28px;height:28px;font-size:11px">${esc(initials(p.name))}</div>${esc(p.name)}</div></td><td class="sub" style="text-align:right">${fmt(p.active_seconds)}</td><td style="text-align:right;width:60px"><b style="color:${p.score>=70?'var(--good)':p.score>=40?'var(--warn)':'var(--bad)'}">${p.score}%</b></td></tr>`).join("")}</tbody></table>`:`<div class="empty">No activity yet today</div>`}</div>
  </div>`;
  hourChart(o.hourly);
}
function hourChart(h){
  const el=$("hourChart"); const W=Math.max(300,el.clientWidth),H=190,pl=40,pb=22,pt=10,mx=Math.max(3600/4,...h), bw=(W-pl)/24;
  const ticks=[0,mx/2,mx];
  let s=`<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}"><defs><linearGradient id="gbar" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#facc15"/><stop offset=".55" stop-color="#22c55e"/><stop offset="1" stop-color="#16a34a" stop-opacity=".8"/></linearGradient></defs>`;
  ticks.forEach(t=>{const y=pt+(H-pt-pb)*(1-t/mx); s+=`<line x1="${pl}" x2="${W}" y1="${y}" y2="${y}" stroke="var(--line)" stroke-width="1"/><text x="${pl-6}" y="${y+4}" font-size="10" text-anchor="end" fill="var(--mute)">${fmt(t)}</text>`;});
  h.forEach((v,i)=>{const bh=(H-pt-pb)*(v/mx), x=pl+i*bw+2, y=H-pb-bh;
    if(v>0) s+=`<path d="M${x},${H-pb} V${y+Math.min(4,bh)} q0,-4 4,-4 h${bw-12} q4,0 4,4 V${H-pb} Z" fill="url(#gbar)"/>`;
    s+=`<rect x="${pl+i*bw}" y="${pt}" width="${bw}" height="${H-pt-pb}" fill="transparent" data-i="${i}"/>`;
    if(i%(W<500?6:3)===0) s+=`<text x="${pl+i*bw+bw/2}" y="${H-6}" font-size="10" text-anchor="middle" fill="var(--mute)">${String(i).padStart(2,"0")}</text>`;});
  s+=`</svg><div class="tip" id="htip"></div>`;
  el.innerHTML=s;
  el.querySelectorAll("rect[data-i]").forEach(r=>{
    r.onmouseenter=e=>{const i=+r.dataset.i, b=el.getBoundingClientRect(), rb=r.getBoundingClientRect(); const t=$("htip");
      t.textContent=`${String(i).padStart(2,"0")}:00 – ${String(i+1).padStart(2,"0")}:00 · ${fmt(h[i])}`; t.style.left=(rb.left-b.left+rb.width/2)+"px"; t.style.top=(rb.top-b.top+ (rb.height*(1-h[i]/mx)))+"px"; t.style.opacity=1; r.setAttribute("fill","rgba(127,127,127,.08)");};
    r.onmouseleave=()=>{$("htip").style.opacity=0; r.setAttribute("fill","transparent");};
  });
}

/* ======================= devices ======================= */
async function loadTeams(){ teamsCache = await api("/api/teams"); return teamsCache; }
const teamName = id => (teamsCache.find(t=>t.id===id)||{}).name || "";
let devFilter = {q:"", team:"", status:""};
async function pDevices(){
  const [ds] = await Promise.all([api("/api/devices"), loadTeams()]); devicesCache = ds;
  if(page!=="devices") return;
  $("page").innerHTML = `<div class="card">
    <div class="row" style="margin-bottom:12px">
      <input class="inp" style="flex:1;min-width:180px" placeholder="Search name or employee…" value="${esc(devFilter.q)}" oninput="devFilter.q=this.value;drawDevices()">
      <select class="inp" style="width:auto" onchange="devFilter.team=this.value;drawDevices()"><option value="">All teams</option>${teamsCache.map(t=>`<option value="${t.id}" ${devFilter.team==t.id?'selected':''}>${esc(t.name)}</option>`).join("")}</select>
      <select class="inp" style="width:auto" onchange="devFilter.status=this.value;drawDevices()"><option value="">Any status</option><option value="on">Online</option><option value="off">Offline</option></select>
      ${can.admin()?`<button class="btn" onclick="go('settings')">+ Add device</button>`:''}
    </div><div id="devTable"></div></div>`;
  drawDevices();
}
function devStatus(d){ return !d.online?["off","Offline"]:d.idle_seconds>120?["idle","Idle "+fmt(d.idle_seconds)]:["on","Active"]; }
function drawDevices(){
  if(!$("devTable")) return;
  const q=devFilter.q.toLowerCase();
  const ds=devicesCache.filter(d=>(!q||(d.hostname+" "+d.employee_name).toLowerCase().includes(q))&&(!devFilter.team||d.team_id==devFilter.team)&&(!devFilter.status||(devFilter.status==="on")===d.online));
  $("devTable").innerHTML = ds.length ? `<table><thead><tr><th>Device</th><th>Status</th><th class="hide-m">Now using</th><th class="hide-m">Team</th><th class="hide-m">Last seen</th></tr></thead><tbody>
  ${ds.map(d=>{const [k,l]=devStatus(d); return `<tr class="click" onclick="openDevice(${d.id})">
    <td><div class="row" style="flex-wrap:nowrap"><div class="avatar" style="background:linear-gradient(135deg,var(--acc),var(--acc2))">${esc(initials(d.employee_name||d.hostname))}</div><div><div style="font-weight:600">${esc(d.employee_name||d.hostname)}</div><div class="sub">${esc(d.hostname)}${d.recording_enabled?' · <span style="color:var(--bad)">● REC</span>':''}</div></div></div></td>
    <td><span class="pill ${k}"><span class="d"></span>${l}</span></td>
    <td class="hide-m" style="max-width:280px"><div style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${d.online?esc(d.current_app):'<span class="sub">—</span>'}</div><div class="sub" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${d.online?esc(d.current_title):''}</div></td>
    <td class="hide-m">${teamName(d.team_id)?`<span class="pill">${esc(teamName(d.team_id))}</span>`:'<span class="sub">—</span>'}</td>
    <td class="hide-m sub">${ago(d.last_seen)}</td></tr>`;}).join("")}</tbody></table>`
  : `<div class="empty">${devicesCache.length?"No devices match your filters":"No devices yet. Go to <b>Settings → Add a device</b> to install the agent."}</div>`;
}

/* ---- device drawer ---- */
function closeLayer(){ stopTimers(); $("layer").innerHTML=""; }
function stopTimers(){ clearInterval(liveTimer); clearInterval(playTimer); liveTimer=playTimer=null; if(liveId){ api(`/api/devices/${liveId}/live`,{method:"DELETE"}).catch(()=>{}); liveId=null; } }
async function openDevice(id){
  if(!devicesCache.length || !devicesCache.find(d=>d.id===id)) devicesCache = await api("/api/devices");
  if(!teamsCache.length) await loadTeams();
  const d = devicesCache.find(x=>x.id===id); if(!d) return toast("Device not found",{level:"warning"});
  const [k,l]=devStatus(d);
  $("layer").innerHTML = `<div class="scrim" onclick="closeLayer()"></div><div class="drawer">
    <div class="row" style="flex-wrap:nowrap;margin-bottom:18px"><div class="avatar" style="width:44px;height:44px;font-size:15px;background:linear-gradient(135deg,var(--acc),var(--acc2))">${esc(initials(d.employee_name||d.hostname))}</div>
      <div style="flex:1;min-width:0"><div style="font-size:18px;font-weight:650">${esc(d.employee_name||d.hostname)}</div><div class="sub">${esc(d.hostname)} · ${esc(d.os)}${d.agent_version?` · agent ${esc(d.agent_version)}`:""}</div></div>
      <button class="icon-btn" onclick="closeLayer()">✕</button></div>
    <div class="row" style="margin-bottom:16px"><span class="pill ${k}"><span class="d"></span>${l}</span>${teamName(d.team_id)?`<span class="pill">${esc(teamName(d.team_id))}</span>`:''}${d.recording_enabled?'<span class="pill" style="color:var(--bad)">● Recording</span>':''}<span class="sub">Last seen ${ago(d.last_seen)}</span></div>
    ${d.online?`<div class="card" style="margin-bottom:14px;padding:14px"><div class="sub">Now using</div><div style="font-weight:600">${esc(d.current_app)}</div><div class="sub" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${esc(d.current_title)}</div></div>`:''}
    ${can.control()?`<div class="actions" style="margin-bottom:14px">
      <button class="btn" onclick="openLive(${d.id})" ${d.online?'':'disabled'}>● Live screen</button>
      <button class="btn ghost" onclick="openRec(${d.id})">Recordings</button>
      <button class="btn ghost" onclick="sendCmd(${d.id},'message')">Message</button>
      <button class="btn ghost" onclick="sendCmd(${d.id},'lock')">Lock</button>
      <button class="btn ghost" onclick="sendCmd(${d.id},'restart')">Restart</button>
      <button class="btn danger" onclick="sendCmd(${d.id},'shutdown')">Shut down</button></div>`:''}
    ${can.control()?`<div class="card" style="margin-bottom:14px"><h3>Recent commands</h3><div id="cmdHist" style="margin-top:8px"></div></div>`:''}
    <div class="card" style="margin-bottom:14px"><h3>Website &amp; app rules</h3><div class="sub">Warnings, blocks and exceptions for this person only</div><div id="restr" style="margin-top:8px"></div></div>
    <div class="card" style="margin-bottom:14px"><div class="row"><h3 style="flex:1">Activity</h3>
      <select class="inp" style="width:auto;padding:6px 10px" onchange="loadReport(${d.id},this.value)"><option value="1">Last 24 hours</option><option value="7">Last 7 days</option><option value="30">Last 30 days</option></select></div><div id="rep"></div></div>
    ${can.admin()?`<div class="card"><h3>Device settings</h3><div class="grid" style="gap:10px;margin-top:10px">
      <label class="sub">Employee name<input class="inp" id="dName" value="${esc(d.employee_name)}"></label>
      <label class="sub">Team<select class="inp" id="dTeam"><option value="">No team</option>${teamsCache.map(t=>`<option value="${t.id}" ${d.team_id===t.id?'selected':''}>${esc(t.name)}</option>`).join("")}</select></label>
      <div class="row"><button class="btn" onclick="saveDevice(${d.id})">Save</button><button class="btn danger" onclick="removeDevice(${d.id})">Remove device</button></div></div></div>`:''}
  </div>`;
  loadReport(id,1);
  loadRestr(id);
  if(can.control()) loadCommands(id);
}
const DURS=`<option value="30">30 min</option><option value="60" selected>1 hour</option><option value="240">4 hours</option><option value="today">Rest of today</option><option value="always">Always</option>`;
function durMinutes(v){ if(v==="always") return null; if(v==="today"){ const e=new Date(); e.setHours(23,59,0,0); return Math.max(1,Math.round((e-Date.now())/60000)); } return +v; }
const until = t => { const d=new Date(t+"Z"); return d.toDateString()===new Date().toDateString() ? d.toLocaleTimeString([],{hour:"2-digit",minute:"2-digit"}) : d.toLocaleString([],{day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"}); };
function restrStatus(r){
  if(r.status==="allowed") return ["ok", r.allow_forever?"Allowed always":"Allowed until "+until(r.allowed_until)];
  if(r.status==="blocked") return ["bad", r.mode==="warn"?`Blocked after ${r.limit} warning${r.limit>1?"s":""}`:"Blocked"];
  if(r.status==="warn") return r.strikes?["wrn",`Warned ${r.strikes} of ${r.limit}`]:["",`Warns first (${r.limit})`];
  return ["","Monitored"];
}
async function loadRestr(id){
  const rows=await api(`/api/devices/${id}/restrictions`).catch(()=>[]); const el=$("restr"); if(!el) return;
  if(!rows.length){ el.innerHTML=`<div class="sub">No rules yet${can.admin()?' — add them under Policies':''}.</div>`; return; }
  el.innerHTML=rows.map(r=>{ const [cls,label]=restrStatus(r);
    let act="";
    if(can.admin()){
      if(r.status==="blocked"&&r.mode==="warn") act+=`<button class="btn sm" onclick="restrAct(${id},${r.rule_id},'unblock')">Unblock</button>`;
      if(r.status==="warn"&&r.strikes) act+=`<button class="btn ghost sm" onclick="restrAct(${id},${r.rule_id},'unblock')">Reset warnings</button>`;
      if(r.status==="allowed") act+=`<button class="btn ghost sm" onclick="restrAct(${id},${r.rule_id},'revoke')">Remove exception</button>`;
      else act+=`<select class="inp" id="ad${r.rule_id}" style="width:auto;padding:5px 8px;font-size:13px">${DURS}</select><button class="btn ghost sm" onclick="restrAct(${id},${r.rule_id},'allow')">Allow</button>`;
    }
    return `<div class="rrow"><div style="flex:1;min-width:150px"><b>${esc(r.value)}</b><div class="sub">${esc(MODES[r.mode][0])}${r.last_violation_at?` · last opened ${ago(r.last_violation_at)}`:""}${r.allowed_by&&r.status==="allowed"?` · by ${esc(r.allowed_by)}`:""}</div></div>
      <span class="pill ${cls}"><span class="d"></span>${esc(label)}</span>${act?`<div class="row" style="gap:6px;width:100%;justify-content:flex-end">${act}</div>`:""}</div>`; }).join("");
}
async function restrAct(dev, rule, action){
  const body={action}; if(action==="allow") body.minutes=durMinutes($("ad"+rule).value);
  try{ await api(`/api/devices/${dev}/restrictions/${rule}`,{method:"POST",body:JSON.stringify(body)});
    toast({unblock:"Unblocked for this person",allow:"Allowed for this person",revoke:"Exception removed"}[action]+" · applies within 30 s"); loadRestr(dev); }
  catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); }
}
async function loadCommands(id){
  const rows = await api(`/api/devices/${id}/commands`).catch(()=>[]);
  const el=$("cmdHist"); if(!el) return;
  const badge={pending:"idle",sent:"idle",done:"on",expired:"off"};
  el.innerHTML = rows.length ? `<table><tbody>${rows.slice(0,6).map(c=>`<tr><td><b style="text-transform:capitalize">${esc(c.action)}</b><div class="sub">${esc(c.created_by)} · ${ago(c.created_at)}</div></td><td style="text-align:right"><span class="pill ${badge[c.status]||''}"><span class="d"></span>${esc(c.status)}</span></td></tr>`).join("")}</tbody></table>` : `<div class="sub">No commands sent yet</div>`;
}
async function loadReport(id,days){
  const r = await api(`/api/devices/${id}/report?days=${days}`);
  if(!$("rep")) return;
  const list = rows => { const mx=Math.max(1,...rows.map(x=>x.seconds)); return rows.length?rows.slice(0,8).map(x=>`<div class="r"><div class="n">${esc(x.name)}</div><div class="t">${fmt(x.seconds)}</div><div class="track"><div class="fill" style="width:${x.seconds/mx*100}%"></div></div></div>`).join(""):`<div class="sub" style="padding:8px 0">No data</div>`; };
  $("rep").innerHTML = `<div class="row" style="gap:24px;margin:10px 0 6px"><div><div class="sub">Active</div><b style="font-size:20px">${fmt(r.active_seconds)}</b></div><div><div class="sub">Idle</div><b style="font-size:20px">${fmt(r.idle_seconds)}</b></div></div>
    <div class="grid half" style="gap:18px"><div class="bars"><div class="sub" style="margin-top:8px">Apps</div>${list(r.apps)}</div><div class="bars"><div class="sub" style="margin-top:8px">Websites</div>${list(r.sites)}</div></div>`;
}
async function saveDevice(id){
  const t=$("dTeam").value; await api(`/api/devices/${id}`,{method:"PATCH",body:JSON.stringify({employee_name:$("dName").value,team_id:t?+t:null,clear_team:!t})});
  toast("Saved"); closeLayer(); if(page==="devices") render();
}
async function removeDevice(id){ if(!await confirmBox("Remove this device?","Its history and recordings will be deleted. The agent must be uninstalled separately.","Remove")) return;
  await api(`/api/devices/${id}`,{method:"DELETE"}); toast("Device removed"); closeLayer(); render(); }
async function sendCmd(id, action){
  let payload="";
  if(action==="message"){ payload = await promptBox("Send a message","It will pop up on the employee's screen."); if(!payload) return; }
  else if(!await confirmBox(`${action[0].toUpperCase()+action.slice(1)} this device?`, action==="lock"?"The user will need to sign in again.":"The user gets a 30-second warning first.", action[0].toUpperCase()+action.slice(1))) return;
  try{ await api(`/api/devices/${id}/commands`,{method:"POST",body:JSON.stringify({action,payload})}); toast("Sent · runs within ~30 seconds"); loadCommands(id); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); }
}

/* ---- dialogs ---- */
function dialog(html){ const w=document.createElement("div"); w.innerHTML=`<div class="scrim" style="z-index:25"></div><div class="modal small" style="z-index:26">${html}</div>`; document.body.appendChild(w); return w; }
function confirmBox(title,text,ok){ return new Promise(res=>{ const w=dialog(`<h3 style="margin:0 0 6px">${esc(title)}</h3><p class="sub">${esc(text)}</p><div class="row" style="justify-content:flex-end;margin-top:16px"><button class="btn ghost" data-a="0">Cancel</button><button class="btn ${/remove|shut|delete/i.test(ok)?'danger':''}" data-a="1">${esc(ok)}</button></div>`);
  w.querySelectorAll("[data-a]").forEach(b=>b.onclick=()=>{w.remove();res(b.dataset.a==="1");}); w.querySelector(".scrim").onclick=()=>{w.remove();res(false);}; }); }
function promptBox(title,text){ return new Promise(res=>{ const w=dialog(`<h3 style="margin:0 0 6px">${esc(title)}</h3><p class="sub">${esc(text)}</p><input class="inp" id="pIn"><div class="row" style="justify-content:flex-end;margin-top:16px"><button class="btn ghost" data-a="0">Cancel</button><button class="btn" data-a="1">Send</button></div>`);
  const i=w.querySelector("#pIn"); i.focus(); i.onkeydown=e=>{if(e.key==="Enter")w.querySelector('[data-a="1"]').click();};
  w.querySelectorAll("[data-a]").forEach(b=>b.onclick=()=>{const v=i.value.trim(); w.remove(); res(b.dataset.a==="1"?v:"");}); }); }

/* ---- live & recordings ---- */
let liveTimer=null, playTimer=null, liveId=null, lastUrl=null, shots=[];
async function imgBlob(path){ const r=await fetch(API+path,{headers:{Authorization:"Bearer "+token}}); if(!r.ok) return null;
  const u=URL.createObjectURL(await r.blob()); if(lastUrl) URL.revokeObjectURL(lastUrl); lastUrl=u; return u; }
function screenModal(title, body){ stopTimers(); $("layer").innerHTML = `<div class="scrim" onclick="closeLayer()"></div><div class="modal"><div class="row" style="margin-bottom:12px;flex-wrap:nowrap"><b style="flex:1">${title}</b><span id="mInfo" class="sub"></span><button class="icon-btn" onclick="closeLayer()">✕</button></div>${body}</div>`; }
function openLive(id){
  const d=devicesCache.find(x=>x.id===id);
  const online=devicesCache.filter(x=>x.online), i=online.findIndex(x=>x.id===id);
  const prev=online[(i-1+online.length)%online.length], next=online[(i+1)%online.length];
  const nav = online.length>1 ? `<button class="btn ghost sm" title="Previous (←)" onclick="switchLive(${prev.id})">◀</button><span class="sub">${i+1} / ${online.length}</span><button class="btn ghost sm" title="Next (→)" onclick="switchLive(${next.id})">▶</button>` : "";
  screenModal(`<span class="live-dot"></span>Live · ${esc(d.employee_name||d.hostname)}`, `<img class="screen" id="liveImg" alt="">
    <div class="row" style="margin-top:10px;justify-content:center">${nav}${can.control()?`<span style="width:16px"></span><button class="btn ghost sm" onclick="sendCmd(${id},'message')">Message</button><button class="btn ghost sm" onclick="sendCmd(${id},'lock')">Lock</button>`:''}</div>`);
  liveId=id;
  const m=document.querySelector("#layer .modal"); m.dataset.prev=prev?.id||""; m.dataset.next=next?.id||"";
  $("mInfo").textContent="Connecting… (up to 5s)"; let n=0;
  const tick=async()=>{ if(n++%5===0) api(`/api/devices/${id}/live`,{method:"POST"}).catch(()=>{});
    const u=await imgBlob(`/api/devices/${id}/live.jpg?t=${Date.now()}`); if(u&&$("liveImg")){ $("liveImg").src=u; $("mInfo").textContent=new Date().toLocaleTimeString(); } };
  tick(); liveTimer=setInterval(tick,1000);
}
function switchLive(id){ stopTimers(); openLive(id); }
document.addEventListener("keydown",e=>{ const m=document.querySelector("#layer .modal"); if(!m||!liveId||!m.dataset.next) return;
  if(e.key==="ArrowRight") switchLive(+m.dataset.next); else if(e.key==="ArrowLeft") switchLive(+m.dataset.prev); });
function openRec(id){
  const d=devicesCache.find(x=>x.id===id), now=new Date(), today=new Date(now-now.getTimezoneOffset()*60000).toISOString().slice(0,10);
  screenModal(`Recordings · ${esc(d.employee_name||d.hostname)}`, `
    <div class="row" style="margin-bottom:12px">
      ${can.admin()?`<label class="row" style="gap:6px"><input type="checkbox" id="recOn" ${d.recording_enabled?'checked':''}> Record screen</label>
      <select class="inp" id="recInt" style="width:auto">${[10,30,60,120,300].map(s=>`<option value="${s}" ${s==d.recording_interval?'selected':''}>every ${s<60?s+' sec':s/60+' min'}</option>`).join("")}</select>
      <button class="btn sm" onclick="saveRec(${id})">Save</button>`:''}
      <span style="flex:1"></span><input type="date" class="inp" id="recDate" value="${today}" style="width:auto" onchange="loadShots(${id})"></div>
    <img class="screen" id="recImg" alt="">
    <div class="row" style="margin-top:10px;flex-wrap:nowrap"><button class="btn sm" id="playBtn" onclick="togglePlay()">▶ Play</button>
      <input type="range" id="recSlider" min="0" max="0" value="0" style="flex:1;accent-color:var(--acc)" oninput="showShot()"><span id="recTime" class="sub" style="width:120px;text-align:right"></span></div>`);
  loadShots(id);
}
async function saveRec(id){ const r=await api(`/api/devices/${id}/recording`,{method:"PUT",body:JSON.stringify({enabled:$("recOn").checked,interval:+$("recInt").value})});
  const d=devicesCache.find(x=>x.id===id); d.recording_enabled=r.enabled; d.recording_interval=r.interval; toast(r.enabled?"Recording on":"Recording off"); }
async function loadShots(id){ if(!$("recDate")) return; shots=await api(`/api/devices/${id}/screenshots?date=${$("recDate").value}&tz_offset=${-new Date().getTimezoneOffset()}`);
  if(!$("recSlider")) return;
  $("recSlider").max=Math.max(0,shots.length-1); $("recSlider").value=Math.max(0,shots.length-1); $("mInfo").textContent=shots.length+" screenshots"; showShot(); }
async function showShot(){ if(!$("recSlider")) return; const s=shots[+$("recSlider").value];
  if(!s){ $("recImg").removeAttribute("src"); $("recTime").textContent="No recording"; return; }
  $("recTime").textContent=new Date(s.taken_at+"Z").toLocaleTimeString(); const u=await imgBlob(`/api/screenshots/${s.id}.jpg`); if(u&&$("recImg")) $("recImg").src=u; }
function togglePlay(){ if(playTimer){ clearInterval(playTimer); playTimer=null; $("playBtn").textContent="▶ Play"; return; }
  if(+$("recSlider").value>=shots.length-1) $("recSlider").value=0; $("playBtn").textContent="❚❚ Pause";
  playTimer=setInterval(()=>{const sl=$("recSlider"); if(!sl||+sl.value>=shots.length-1) return togglePlay(); sl.value=+sl.value+1; showShot();},700); }

/* ======================= live wall (all screens) ======================= */
let wallTimer=null, wallCols=+localStorage.getItem("og_wall_cols")||3, wallTeam="";
const wallUrls={};
function stopWall(){ clearInterval(wallTimer); wallTimer=null; Object.values(wallUrls).forEach(u=>URL.revokeObjectURL(u)); for(const k in wallUrls) delete wallUrls[k]; }
async function pWall(){
  stopWall(); await loadTeams(); devicesCache = await api("/api/devices");
  $("page").innerHTML = `<div class="row" style="margin-bottom:14px">
      <span class="pill on"><span class="d"></span><span id="wallCount">Starting…</span></span>
      <span class="sub">Small previews refresh every ~3s · click a screen to open it full size</span><span style="flex:1"></span>
      <select class="inp" style="width:auto" onchange="wallTeam=this.value;pWall()"><option value="">All teams</option>${teamsCache.map(t=>`<option value="${t.id}" ${wallTeam==t.id?'selected':''}>${esc(t.name)}</option>`).join("")}</select>
      <div class="row" style="gap:4px">${[1,2,3,4,6].map(n=>`<button class="btn sm ${n===wallCols?'':'ghost'}" onclick="wallCols=${n};localStorage.setItem('og_wall_cols',${n});pWall()">${n}×</button>`).join("")}</div>
    </div><div class="grid" id="wallGrid" style="grid-template-columns:repeat(${wallCols},minmax(0,1fr));gap:12px"></div>`;
  const tick = async (first) => {
    if(page!=="wall") return stopWall();
    let ids; try{ ids=(await api(`/api/live/wall${wallTeam?`?team_id=${wallTeam}`:''}`,{method:"POST"})).device_ids; }catch(e){ return; }
    const grid=$("wallGrid"); if(!grid) return;
    if(first || grid.dataset.ids!==ids.join(",")){
      grid.dataset.ids=ids.join(",");
      $("wallCount").textContent = `${ids.length} live`;
      grid.innerHTML = ids.length ? ids.map(id=>{const d=devicesCache.find(x=>x.id===id)||{hostname:"Device "+id};
        return `<div class="card wtile" style="padding:0;overflow:hidden;cursor:pointer" onclick="openLive(${id})">
          <div style="aspect-ratio:16/9;background:#000;display:grid;place-items:center;position:relative"><img id="w${id}" style="width:100%;height:100%;object-fit:contain;display:block" alt=""><span class="sub" id="wl${id}" style="position:absolute">Connecting…</span></div>
          <div class="row" style="padding:9px 12px;flex-wrap:nowrap"><span class="live-dot"></span><b style="flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(d.employee_name||d.hostname)}</b><span class="sub" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:45%">${esc(d.current_app||"")}</span></div></div>`;}).join("")
        : `<div class="card empty" style="grid-column:1/-1">No devices online right now</div>`;
    }
    await Promise.all(ids.map(async id=>{
      const r=await fetch(`${API}/api/devices/${id}/live.jpg?t=${Date.now()}`,{headers:{Authorization:"Bearer "+token}}).catch(()=>null);
      if(!r||!r.ok) return; const u=URL.createObjectURL(await r.blob()); const img=$("w"+id); if(!img) return URL.revokeObjectURL(u);
      if(wallUrls[id]) URL.revokeObjectURL(wallUrls[id]); wallUrls[id]=u; img.src=u; const l=$("wl"+id); if(l) l.remove();
    }));
  };
  await tick(true); wallTimer=setInterval(()=>tick(false),3000);
}

/* ======================= alerts / policies ======================= */
const LEVELS={critical:["bad","Critical"],warning:["wrn","Warning"],info:["","Info"]};
let alertFilter="all";
async function pAlerts(){
  const [as,reqs]=await Promise.all([api("/api/alerts?limit=200"),api("/api/access-requests").catch(()=>[])]);
  if(page!=="alerts") return;
  pendingList=reqs; if(as.length){ recentAlerts=[...as.slice(0,60)]; lastAlertId=Math.max(lastAlertId,as[0].id); } markRead();
  const shown=as.filter(a=>alertFilter==="all"||a.level===alertFilter);
  const req=r=>`<div class="rrow"><div style="flex:1;min-width:180px"><b>${esc(r.device)}</b> wants to open <b>${esc(r.target)}</b><div class="sub">${r.reason?`“${esc(r.reason)}” · `:""}${ago(r.created_at)}</div></div>
    ${can.admin()?`<div class="row" style="gap:6px"><select class="inp" id="dur${r.id}" style="width:auto;padding:6px 8px">${DURS}</select><button class="btn sm" onclick="decide(${r.id},true)">Approve</button><button class="btn danger sm" onclick="decide(${r.id},false)">Deny</button></div>`:`<span class="sub">Waiting for an admin</span>`}</div>`;
  $("page").innerHTML=`${reqs.length?`<div class="card" style="margin-bottom:16px;border-color:var(--warn)"><h3>Access requests · ${reqs.length}</h3><div class="sub">Approving opens it for that person only, for the time you choose.</div><div style="margin-top:8px">${reqs.map(req).join("")}</div></div>`:""}
  <div class="card"><div class="row" style="margin-bottom:10px"><h3 style="flex:1">Alerts</h3><div class="tabs">${[["all","All"],["critical","Critical"],["warning","Warnings"]].map(([k,l])=>`<button class="${alertFilter===k?"on":""}" onclick="alertFilter='${k}';render(true)">${l}</button>`).join("")}</div></div>
  ${shown.length?`<table><thead><tr><th>When</th><th>Device</th><th>Event</th></tr></thead><tbody>${shown.map(a=>{const [c,l]=LEVELS[a.level]||LEVELS.info; return `<tr><td class="sub" style="white-space:nowrap">${ago(a.created_at)}</td><td><b>${esc(a.device)}</b></td><td><span class="pill ${c}" style="margin-right:8px"><span class="d"></span>${l}</span>${esc(a.message)}</td></tr>`;}).join("")}</tbody></table>`:`<div class="empty">All clear — no alerts.</div>`}</div>`;
}
async function decide(id, approve){
  const minutes = approve ? durMinutes($("dur"+id).value) : null;
  try{ await api(`/api/access-requests/${id}`,{method:"POST",body:JSON.stringify({approve,minutes})}); pendingList=pendingList.filter(r=>r.id!==id); updateBadge();
    toast(approve?"Approved · the employee will be told":"Denied · the employee will be told",{level:approve?"success":"info"}); render(true); }
  catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); }
}

const MODES={warn:["Warn first, then block","wrn"],block:["Block immediately","bad"],alert:["Allow, but alert me","ok"]};
const PRESETS={"Social media":["facebook.com","instagram.com","tiktok.com","x.com","snapchat.com"],"Video & streaming":["youtube.com","netflix.com","twitch.tv"],"Gaming":["steam.exe","epicgameslauncher.exe","roblox.com"]};
async function pPolicies(){
  const rs=await api("/api/rules");
  if(!devicesCache.length) devicesCache=await api("/api/devices").catch(()=>[]);
  if(page!=="policies") return;
  const devName=id=>{ const d=devicesCache.find(x=>x.id===id); return d?(d.employee_name||d.hostname):"one device"; };
  const modeSel=(r)=>`<select class="inp" style="width:auto;padding:6px 10px" onchange="patchRule(${r.id},{mode:this.value})">${Object.entries(MODES).map(([k,[l]])=>`<option value="${k}" ${r.mode===k?"selected":""}>${l}</option>`).join("")}</select>`;
  const limSel=(r)=>r.mode==="warn"?`<select class="inp" style="width:auto;padding:6px 10px" onchange="patchRule(${r.id},{warn_limit:+this.value})">${[1,2,3,4,5].map(n=>`<option value="${n}" ${r.warn_limit===n?"selected":""}>${n} warning${n>1?"s":""}</option>`).join("")}</select>`:`<span class="sub">—</span>`;
  $("page").innerHTML=`<div class="card" style="margin-bottom:16px"><h3>Add a website or app rule</h3><div class="sub" style="margin-bottom:12px">Choose what happens when someone opens it.</div>
    <div class="row"><select class="inp" id="rKind" style="width:auto"><option value="site">Website</option><option value="app">App (.exe)</option></select>
    <input class="inp" id="rVal" style="flex:1;min-width:200px" placeholder="e.g. youtube.com or steam.exe" onkeydown="if(event.key==='Enter')addRule()">
    <select class="inp" id="rMode" style="width:auto" onchange="$('rLim').classList.toggle('hidden',this.value!=='warn')">${Object.entries(MODES).map(([k,[l]])=>`<option value="${k}">${l}</option>`).join("")}</select>
    <select class="inp" id="rLim" style="width:auto">${[1,2,3,4,5].map(n=>`<option value="${n}">${n} warning${n>1?"s":""} first</option>`).join("")}</select>
    <button class="btn" onclick="addRule()">Add rule</button></div>
    <div class="row" style="margin-top:12px"><span class="sub">Quick presets:</span>${Object.keys(PRESETS).map(p=>`<button class="btn ghost sm" onclick="addPreset('${p}')">+ ${p}</button>`).join("")}</div></div>
    <div class="card" style="margin-bottom:16px"><h3>How “warn first, then block” works</h3><div class="steps">
      <div><span class="pill wrn"><span class="d"></span>1st visit</span><p>The employee sees a warning pop-up. You get a <b>warning</b> alert.</p></div>
      <div><span class="pill bad"><span class="d"></span>Next visit</span><p>Opening it again (or staying on it) blocks it <b>on that computer only</b> and closes the tab. You get a <b>critical</b> alert.</p></div>
      <div><span class="pill ok"><span class="d"></span>Only you unblock</span><p>Only owners/admins can unblock it or allow it for a while — on the person’s device page, or by approving their access request in Alerts.</p></div></div></div>
    <div class="card"><h3>Rules · ${rs.length}</h3>${rs.length?`<table style="margin-top:8px"><thead><tr><th>Website / app</th><th>When opened</th><th>Warnings</th><th></th></tr></thead><tbody>${rs.map(r=>`<tr><td><b>${esc(r.value)}</b><div class="sub">${r.kind==="app"?"App":"Website"} · ${r.device_id?esc(devName(r.device_id))+" only":"All devices"}</div></td><td>${modeSel(r)}</td><td>${limSel(r)}</td><td style="text-align:right"><button class="icon-btn" title="Remove rule" onclick="delRule(${r.id})">✕</button></td></tr>`).join("")}</tbody></table>`:`<div class="empty">No rules yet.</div>`}</div>`;
}
const ruleBody=(kind,value)=>JSON.stringify({kind,value,mode:$("rMode").value,warn_limit:+$("rLim").value});
async function addRule(){ const v=$("rVal").value.trim(); if(!v) return; try{ await api("/api/rules",{method:"POST",body:ruleBody($("rKind").value,v)}); toast(MODES[$("rMode").value][0]+": "+v); render(); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); } }
async function addPreset(p){ const have=new Set((await api("/api/rules")).map(r=>r.value));
  for(const v of PRESETS[p]) if(!have.has(v)) await api("/api/rules",{method:"POST",body:ruleBody(v.endsWith(".exe")?"app":"site",v)});
  toast(p+" added"); render(); }
async function patchRule(id,body){ try{ await api("/api/rules/"+id,{method:"PATCH",body:JSON.stringify(body)}); toast("Rule updated · applies within 30 s"); render(true); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); } }
async function delRule(id){ if(!await confirmBox("Remove this rule?","It stops applying on every device, and warnings/exceptions for it are cleared.","Remove")) return; await api("/api/rules/"+id,{method:"DELETE"}); toast("Rule removed"); render(); }

/* ======================= live alert notifications ======================= */
let lastAlertId=0, readId=0, recentAlerts=[], pendingList=[], pollTimer=null, lastCount=0;
const unreadAlerts=()=>recentAlerts.filter(a=>a.id>readId&&a.level!=="info");
function markRead(){ if(!recentAlerts.length) return; readId=Math.max(readId,recentAlerts[0].id); localStorage.setItem("og_read_"+me.company.id,readId); updateBadge(); }
function updateBadge(){
  const n=unreadAlerts().length+pendingList.length;
  document.querySelectorAll('.nav[data-p="alerts"]').forEach(b=>{ let x=b.querySelector(".nb"); if(!n){ x&&x.remove(); return; } if(!x){ x=document.createElement("span"); x.className="nb"; b.appendChild(x); } x.textContent=n>99?"99+":n; });
  const c=$("bellCnt"), bell=$("bellBtn");
  if(c){ c.textContent=n>99?"99+":n; c.classList.toggle("hidden",!n); }
  if(bell&&n>lastCount){ bell.classList.remove("ringing"); void bell.offsetWidth; bell.classList.add("ringing"); }
  lastCount=n;
  if(navigator.setAppBadge) (n?navigator.setAppBadge(n):navigator.clearAppBadge()).catch(()=>{});
}
function notify(a){
  const crit=a.level==="critical";
  toast(a.message,{level:a.level==="critical"?"critical":"warning",title:a.device,ms:crit?9000:7000,onclick:()=>go("alerts")});
  if(!("Notification" in window) || Notification.permission!=="granted" || !document.hidden) return;
  const opts={body:a.message, tag:"og-alert-"+a.id, icon:"assets/icons/icon-192.png", badge:"assets/icons/icon-192.png", requireInteraction:crit};
  const title=`${crit?"⛔ ":""}${a.device} · OfficeGuard`;
  (navigator.serviceWorker ? navigator.serviceWorker.ready.then(r=>r.showNotification(title,opts)) : Promise.reject()).catch(()=>{ try{ new Notification(title,opts); }catch{} });
}
async function pollAlerts(){
  if(!token||!me) return;
  try{
    const first=!lastAlertId;
    const [news,reqs]=await Promise.all([api(`/api/alerts?after_id=${lastAlertId}&limit=50`),api("/api/access-requests").catch(()=>[])]);
    pendingList=reqs;
    if(news.length){
      recentAlerts=[...news,...recentAlerts].slice(0,60);
      lastAlertId=recentAlerts[0].id;
      if(!first) news.filter(a=>a.level!=="info").slice(0,3).reverse().forEach(notify);
      if(page==="alerts"&&!$("layer").innerHTML) render(true);
    }
    if(page==="alerts") markRead();
    updateBadge();
    if($("npanel")) drawNotifs();
  }catch{}
}
function startPolling(){ readId=+localStorage.getItem("og_read_"+me.company.id)||0; lastAlertId=0; recentAlerts=[]; lastCount=0;
  if(pollTimer) clearInterval(pollTimer); pollAlerts(); pollTimer=setInterval(()=>{ if(!document.hidden||window.Notification?.permission==="granted") pollAlerts(); },15000); }

/* ----- notification center (bell) ----- */
function toggleNotifs(){
  if($("npanel")) return closeNotifs();
  const w=document.createElement("div"); w.id="npanelWrap";
  w.innerHTML=`<div style="position:fixed;inset:0;z-index:44" onclick="closeNotifs()"></div><div class="npanel" id="npanel" role="dialog" aria-label="Notifications"></div>`;
  document.body.appendChild(w); drawNotifs(); setTimeout(markRead,1200);
}
function closeNotifs(){ const w=$("npanelWrap"); if(w) w.remove(); }
function drawNotifs(){
  const el=$("npanel"); if(!el) return;
  const un=new Set(unreadAlerts().map(a=>a.id));
  const ic={critical:"⛔",warning:"!",info:"i"};
  const perm=("Notification" in window)&&Notification.permission==="default";
  el.innerHTML=`<div class="hd"><b>Notifications</b>${un.size?`<button class="btn ghost sm" onclick="markRead();drawNotifs()">Mark all read</button>`:""}<button class="icon-btn" style="width:32px;height:32px" onclick="closeNotifs()" aria-label="Close">✕</button></div>
  <div class="ls">
    ${perm?`<div class="nitem" style="background:var(--accSoft)"><div class="ic">🔔</div><div style="flex:1"><div class="tt">Get pop-ups on this device</div><div class="bd">Be told the moment someone opens a blocked site or asks for access.</div><div class="acts"><button class="btn sm" onclick="enableNotifs()">Turn on</button></div></div></div>`:""}
    ${pendingList.length?`<div class="ngrp">Access requests · ${pendingList.length}</div>`+pendingList.map(r=>`<div class="nitem request unread"><div class="ic">✋</div><div style="flex:1;min-width:0"><div class="tt">${esc(r.device)} wants ${esc(r.target)}</div>${r.reason?`<div class="bd">“${esc(r.reason)}”</div>`:""}<div class="tm">${ago(r.created_at)}</div>
      ${can.admin()?`<div class="acts"><select class="inp" id="ndur${r.id}" style="width:auto;padding:5px 30px 5px 10px;font-size:12.5px">${DURS}</select><button class="btn sm" onclick="decideN(${r.id},true)">Approve</button><button class="btn danger sm" onclick="decideN(${r.id},false)">Deny</button></div>`:""}</div></div>`).join(""):""}
    <div class="ngrp">Recent</div>
    ${recentAlerts.length?recentAlerts.slice(0,30).map(a=>`<div class="nitem ${a.level}${un.has(a.id)?" unread":""}" onclick="closeNotifs();openDevice(${a.device_id})" style="cursor:pointer"><div class="ic">${ic[a.level]||"i"}</div><div style="flex:1;min-width:0;padding-right:14px"><div class="tt">${esc(a.device)}</div><div class="bd">${esc(a.message)}</div><div class="tm">${ago(a.created_at)}</div></div></div>`).join(""):`<div class="empty">You're all caught up ✨</div>`}
  </div>
  <div class="ft"><button class="btn ghost sm" onclick="closeNotifs();go('alerts')">Open all alerts</button></div>`;
}
async function decideN(id, approve){
  const minutes=approve?durMinutes($("ndur"+id).value):null;
  try{ await api(`/api/access-requests/${id}`,{method:"POST",body:JSON.stringify({approve,minutes})});
    pendingList=pendingList.filter(r=>r.id!==id); updateBadge(); drawNotifs();
    toast(approve?"Opened for that person · they'll be told":"Request denied · they'll be told",{level:approve?"success":"info"}); if(page==="alerts") render(true); }
  catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); }
}
document.addEventListener("keydown",e=>{ if(e.key==="Escape") closeNotifs(); });
async function enableNotifs(){
  if(!("Notification" in window)) return toast("On iPhone, add OfficeGuard to the Home Screen first, then open it from there.",{level:"warning",title:"Notifications not available here"});
  const p=await Notification.requestPermission();
  toast(p==="granted"?"You'll get a pop-up for new alerts and requests.":"Allow notifications for this site in your browser settings.",{level:p==="granted"?"success":"warning",title:p==="granted"?"Notifications on":"Notifications blocked"}); render(true);
}

/* ======================= teams / users / audit ======================= */
async function pTeams(){
  await loadTeams();
  $("page").innerHTML=`<div class="card"><div class="row" style="margin-bottom:12px"><input class="inp" id="tName" style="flex:1" placeholder="New team name, e.g. Sales" onkeydown="if(event.key==='Enter')addTeam()"><button class="btn" onclick="addTeam()">Create team</button></div>
  <p class="sub" style="margin-top:0">Managers and viewers assigned to a team only see that team's devices.</p>
  ${teamsCache.length?`<table><thead><tr><th>Team</th><th>Devices</th><th></th></tr></thead><tbody>${teamsCache.map(t=>`<tr><td><b>${esc(t.name)}</b></td><td>${t.devices}</td><td style="text-align:right"><button class="btn danger sm" onclick="delTeam(${t.id})">Delete</button></td></tr>`).join("")}</tbody></table>`:`<div class="empty">No teams yet</div>`}</div>`;
}
async function addTeam(){ const n=$("tName").value.trim(); if(!n) return; await api("/api/teams",{method:"POST",body:JSON.stringify({name:n})}); toast("Team created"); render(); }
async function delTeam(id){ if(!await confirmBox("Delete team?","Devices and people in it become unassigned.","Delete")) return; await api("/api/teams/"+id,{method:"DELETE"}); render(); }

const ROLE_INFO={owner:"Full access incl. owners",admin:"Full access to devices, policies & users",manager:"View & control their team's devices",viewer:"Read-only reports"};
async function pUsers(){
  const [us]=await Promise.all([api("/api/users"),loadTeams()]);
  const roleOpts=sel=>Object.keys(ROLE_INFO).filter(r=>r!=="owner"||me.role==="owner").map(r=>`<option value="${r}" ${r===sel?'selected':''}>${r[0].toUpperCase()+r.slice(1)}</option>`).join("");
  const teamOpts=sel=>`<option value="">All / no team</option>`+teamsCache.map(t=>`<option value="${t.id}" ${t.id===sel?'selected':''}>${esc(t.name)}</option>`).join("");
  $("page").innerHTML=`<div class="card" style="margin-bottom:16px"><h3>Invite a teammate</h3>
    <div class="row" style="margin-top:12px"><input class="inp" id="uName" placeholder="Full name" style="flex:1;min-width:150px"><input class="inp" id="uEmail" placeholder="Email" style="flex:1;min-width:180px">
    <select class="inp" id="uRole" style="width:auto">${roleOpts("viewer")}</select><select class="inp" id="uTeam" style="width:auto">${teamOpts(null)}</select><button class="btn" onclick="invite()">Invite</button></div>
    <div class="row" style="margin-top:12px;gap:16px">${Object.entries(ROLE_INFO).map(([r,t])=>`<span class="sub"><span class="role ${r}">${r}</span> ${t}</span>`).join("")}</div></div>
  <div class="card"><table><thead><tr><th>Person</th><th>Role</th><th class="hide-m">Team</th><th></th></tr></thead><tbody>
  ${us.map(x=>`<tr><td><div class="row" style="flex-wrap:nowrap"><div class="avatar">${esc(initials(x.name))}</div><div><b>${esc(x.name)}</b>${x.id===me.id?' <span class="sub">(you)</span>':''}<div class="sub">${esc(x.email)}</div></div></div></td>
    <td>${x.id===me.id||(x.role==="owner"&&me.role!=="owner")?`<span class="role ${x.role}">${x.role}</span>`:`<select class="inp" style="width:auto;padding:5px 8px" onchange="patchUser(${x.id},{role:this.value})">${roleOpts(x.role)}</select>`}</td>
    <td class="hide-m"><select class="inp" style="width:auto;padding:5px 8px" onchange="patchUser(${x.id},this.value?{team_id:+this.value}:{clear_team:true})">${teamOpts(x.team_id)}</select></td>
    <td style="text-align:right">${x.id!==me.id?`<button class="btn ghost sm" onclick="resetPw(${x.id},'${esc(x.name)}')">Reset password</button> <button class="btn danger sm" onclick="delUser(${x.id})">Remove</button>`:''}</td></tr>`).join("")}</tbody></table></div>`;
}
async function invite(){ try{ const t=$("uTeam").value; const r=await api("/api/users",{method:"POST",body:JSON.stringify({name:$("uName").value,email:$("uEmail").value,role:$("uRole").value,team_id:t?+t:null})});
  credsDialog(r.name, r.email, r.temp_password); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); } }
async function patchUser(id,body){ try{ await api(`/api/users/${id}`,{method:"PATCH",body:JSON.stringify(body)}); toast("Updated"); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); render(); } }
async function resetPw(id,name){ if(!await confirmBox(`Reset password for ${name}?`,"They will be signed out and must use the new temporary password.","Reset")) return;
  try{ const r=await api(`/api/users/${id}/reset-password`,{method:"POST"}); credsDialog(name, null, r.temp_password); }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); } }
function credsDialog(name,email,pw){
  const w=dialog(`<h3 style="margin:0 0 6px">Sign-in details for ${esc(name)}</h3><p class="sub">Shown only once. They will be asked to choose their own password at first sign-in.</p>
    <div class="card" style="padding:12px;font-family:ui-monospace,monospace;font-size:13px">${esc(location.origin)}<br>${email?esc(email)+'<br>':''}${esc(pw)}</div><div class="row" style="justify-content:flex-end;margin-top:14px"><button class="btn">Done</button></div>`);
  w.querySelector(".btn").onclick=()=>{w.remove();render();};
}
async function delUser(id){ if(!await confirmBox("Remove this user?","They will lose access immediately.","Remove")) return; await api("/api/users/"+id,{method:"DELETE"}); render(); }

async function pAudit(){
  const rows=await api("/api/audit");
  $("page").innerHTML=`<div class="card"><p class="sub" style="margin-top:0">Every sensitive action — live viewing, remote commands, policy and role changes — is recorded here.</p>${rows.length?`<table><thead><tr><th>When</th><th>Who</th><th>Action</th><th class="hide-m">Target</th></tr></thead><tbody>${rows.map(r=>`<tr><td class="sub" style="white-space:nowrap">${new Date(r.created_at+"Z").toLocaleString()}</td><td><b>${esc(r.user)}</b></td><td>${esc(r.action)}</td><td class="hide-m sub">${esc(r.target)}</td></tr>`).join("")}</tbody></table>`:`<div class="empty">No activity yet</div>`}</div>`;
}

/* ======================= settings ======================= */
async function pSettings(){
  me = await api("/api/me"); const c=me.company;
  const cfg=JSON.stringify({server:API,enroll_token:c.enroll_token,employee_name:"Employee Name",interval_seconds:5,sync_seconds:30},null,2);
  const inst=await api("/api/installer").catch(()=>({available:false}));
  $("page").innerHTML=`<div class="grid half">
  ${can.admin()?`<div class="card"><h3>Add a Windows device</h3>
    ${inst.available?`<a class="btn dl" id="dlBtn" href="${esc(inst.url)}" download="OfficeGuard-Setup.exe"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12M7 10l5 5 5-5M5 21h14"/></svg>Download installer<span class="sz">${(inst.size/1048576).toFixed(0)} MB · Windows</span></a>
      <div class="sub" style="margin-top:6px">Tip: open this page on the laptop itself and click the button, or share this link: <b>${esc(API)}/download/OfficeGuard-Setup.exe</b></div>`
     :`<div class="sub" style="margin:8px 0;padding:10px 12px;border:1px dashed var(--line);border-radius:12px">The <b>Download installer</b> button appears here once <b>OfficeGuard-Setup.exe</b> is on the server: copy it to your home folder on the Ubuntu server and run <code>sudo bash deploy/install_ubuntu.sh</code> again.</div>`}
    <ol style="padding-left:18px;color:var(--ink2);line-height:1.9;margin:10px 0">
      <li>Run <b>OfficeGuard-Setup.exe</b> on the laptop as administrator</li>
      <li>Enter the server address and enrollment token below</li>
      <li>Done — the laptop appears under Devices within a minute</li></ol>
    <label class="sub">Server address — type it exactly like this on the laptop<input class="inp" readonly id="srvAddr" value="${esc(API)}" onclick="this.select()"></label>
    ${/^(localhost|127\.|\[::1\])/.test(location.hostname)?`<div class="sub" style="margin-top:6px;color:var(--warn)">⚠ You opened the dashboard on the server itself (${esc(location.hostname)}). Laptops can't use this address — open the dashboard with the server's network address instead, e.g. <b>http://192.168.x.x:${esc(location.port||"80")}</b>, and use that.</div>`:""}
    <label class="sub" style="display:block;margin-top:8px">Enrollment token<input class="inp" readonly id="enrTok" value="${esc(c.enroll_token)}" onclick="this.select()"></label>
    <div class="row" style="margin-top:10px"><button class="btn ghost sm" onclick="navigator.clipboard.writeText($('srvAddr').value).then(()=>toast('Address copied'))">Copy address</button><button class="btn ghost sm" onclick="navigator.clipboard.writeText($('enrTok').value).then(()=>toast('Token copied'))">Copy token</button>
      <button class="btn ghost sm" onclick="rotateTok()">Generate new token</button></div>
    <p class="sub" style="margin-bottom:4px">Mass deployment (Group Policy / Intune), silent install:</p>
    <pre style="background:var(--panel2);border-radius:10px;padding:10px;overflow:auto;font-size:12px;white-space:pre-wrap;word-break:break-all">OfficeGuard-Setup.exe /VERYSILENT /SERVER=${esc(API)} /TOKEN=${esc(c.enroll_token)}</pre></div>
  <div class="card"><h3>Workspace</h3><div class="grid" style="gap:10px;margin-top:10px">
    <label class="sub">Company name<input class="inp" id="sName" value="${esc(c.name)}"></label>
    <label class="sub">Keep screen recordings for<select class="inp" id="sRet">${[1,3,7,14,30,60,90].map(d=>`<option value="${d}" ${d==c.retention_days?'selected':''}>${d} days</option>`).join("")}</select></label>
    <div><button class="btn" onclick="saveCompany()">Save</button></div>
    <div class="sub" style="margin-top:6px">Plan <b style="text-transform:capitalize">${c.plan}</b> · ${c.device_count} of ${c.max_devices} devices used</div>
    <div class="track" style="height:6px;background:var(--panel2);border-radius:4px;overflow:hidden"><div style="height:100%;width:${Math.min(100,c.device_count/c.max_devices*100)}%;background:var(--acc)"></div></div></div></div>`:''}
  <div class="card"><h3>Your account</h3><div class="sub">${esc(me.email)} · <span class="role ${me.role}">${me.role}</span></div>
    <div class="grid" style="gap:10px;margin-top:14px"><input class="inp" type="password" id="pwCur" placeholder="Current password"><input class="inp" type="password" id="pwNew" placeholder="New password (8+ chars, letters & numbers)">
    <div class="row"><button class="btn" onclick="changePw()">Change password</button><button class="btn ghost" onclick="toggleTheme()">Toggle dark / light</button><button class="btn ghost" onclick="logoutAll()">Sign out everywhere</button><button class="btn ghost" onclick="logout()">Log out</button></div></div></div>
  <div class="card"><h3>Alert notifications</h3><div class="sub" style="margin:6px 0 12px">Get a pop-up on this computer or phone when someone opens a blocked site or asks for access — while OfficeGuard is open (it can stay in the background).</div>
    ${!("Notification" in window)?`<div class="sub">Not supported in this browser. On iPhone, first add OfficeGuard to the Home Screen and open it from there.</div>`
      :Notification.permission==="granted"?`<span class="pill ok"><span class="d"></span>On for this device</span>`
      :Notification.permission==="denied"?`<span class="pill bad"><span class="d"></span>Blocked — allow notifications for this site in the browser settings</span>`
      :`<button class="btn" id="notifBtn" onclick="enableNotifs()">Turn on notifications</button>`}</div>
  </div>`;
}
async function rotateTok(){ if(!await confirmBox("Generate a new enrollment token?","New installs will need the new token. Laptops already installed keep working.","Generate")) return;
  const r=await api("/api/company/rotate-enroll-token",{method:"POST"}); $("enrTok").value=r.enroll_token; toast("New token generated"); }
async function logoutAll(){ if(!await confirmBox("Sign out everywhere?","All your sessions, including this one, will be signed out.","Sign out")) return;
  await api("/api/me/logout-all",{method:"POST"}); logout(); }
async function saveCompany(){ await api("/api/company",{method:"PATCH",body:JSON.stringify({name:$("sName").value,retention_days:+$("sRet").value})}); me=await api("/api/me"); buildNav(); toast("Saved"); }
async function changePw(){ try{ const r=await api("/api/me/password",{method:"POST",body:JSON.stringify({current:$("pwCur").value,new:$("pwNew").value})}); token=r.token; localStorage.setItem("og_token",token); toast("Password changed · other sessions signed out"); $("pwCur").value=$("pwNew").value=""; }catch(e){ toast(e.message,{level:"critical",title:"Couldn't do that"}); } }

/* ======================= command palette ======================= */
async function openCmdk(){
  if(!devicesCache.length) devicesCache=await api("/api/devices").catch(()=>[]);
  const w=document.createElement("div"); w.id="cmdk"; w.innerHTML=`<div class="scrim" style="z-index:29"></div><div class="cmdk"><input placeholder="Jump to a device or page…" id="ckIn"><div id="ckList" style="max-height:50vh;overflow:auto;padding:6px 0"></div></div>`;
  document.body.appendChild(w); const inp=w.querySelector("#ckIn"); let sel=0, items=[];
  const close=()=>w.remove(); w.querySelector(".scrim").onclick=close;
  const draw=()=>{ const q=inp.value.toLowerCase();
    items=[...PAGES.filter(p=>p.show()).map(p=>({label:p.label,sub:"Page",run:()=>go(p.id)})),
           ...devicesCache.map(d=>({label:d.employee_name||d.hostname,sub:d.hostname+(d.online?" · online":""),run:()=>openDevice(d.id)}))]
      .filter(i=>(i.label+" "+i.sub).toLowerCase().includes(q)).slice(0,12);
    sel=Math.min(sel,Math.max(0,items.length-1));
    w.querySelector("#ckList").innerHTML=items.map((i,k)=>`<div class="it ${k===sel?'sel':''}" data-k="${k}"><b>${esc(i.label)}</b><span class="sub">${esc(i.sub)}</span></div>`).join("")||`<div class="empty">No results</div>`;
    w.querySelectorAll(".it").forEach(e=>e.onclick=()=>{close();items[+e.dataset.k].run();}); };
  inp.oninput=()=>{sel=0;draw();}; inp.onkeydown=e=>{ if(e.key==="ArrowDown"){sel++;draw();e.preventDefault();} else if(e.key==="ArrowUp"){sel=Math.max(0,sel-1);draw();e.preventDefault();}
    else if(e.key==="Enter"&&items[sel]){close();items[sel].run();} else if(e.key==="Escape") close(); };
  draw(); inp.focus();
}
document.addEventListener("keydown",e=>{ if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==="k"&&token&&me){ e.preventDefault(); if(!$("cmdk")) openCmdk(); } else if(e.key==="Escape"&&!$("cmdk")) closeLayer(); });

/* ======================= boot ======================= */
async function start(){
  try{ me=await api("/api/me"); }catch{ $("authView").classList.remove("hidden"); return; }
  $("authView").classList.add("hidden"); $("appView").classList.remove("hidden");
  if(me.must_change_password) forcePasswordChange();
  const h=location.hash.slice(1); page = PAGES.find(p=>p.id===h&&p.show()) ? h : "overview";
  buildNav(); render(); startPolling();
}
setInterval(()=>{ if(token&&me&&!$("layer").innerHTML&&["overview","devices"].includes(page)&&!document.hidden){
  if(page==="devices") api("/api/devices").then(d=>{devicesCache=d;drawDevices();}).catch(()=>{}); else render(true); } },20000);
function forcePasswordChange(){
  const w=dialog(`<h3 style="margin:0 0 6px">Choose your own password</h3><p class="sub">You signed in with a temporary password. Please set a new one to continue.</p>
    <input class="inp" type="password" id="fpCur" placeholder="Temporary password" style="margin-bottom:8px"><input class="inp" type="password" id="fpNew" placeholder="New password (8+ chars, letters & numbers)">
    <p class="sub" id="fpErr" style="color:var(--bad)"></p><div class="row" style="justify-content:flex-end"><button class="btn ghost" id="fpOut">Sign out</button><button class="btn" id="fpOk">Save password</button></div>`);
  w.querySelector(".scrim").onclick=null;
  w.querySelector("#fpOut").onclick=()=>{w.remove();logout();};
  w.querySelector("#fpOk").onclick=async()=>{ try{ const r=await api("/api/me/password",{method:"POST",body:JSON.stringify({current:$("fpCur").value,new:$("fpNew").value})});
    token=r.token; localStorage.setItem("og_token",token); me.must_change_password=false; w.remove(); toast("Password saved"); }catch(e){ $("fpErr").textContent=e.message; } };
}
if("serviceWorker" in navigator) navigator.serviceWorker.register("sw.js").catch(()=>{});
function netBanner(){ let b=$("offline"); if(navigator.onLine){ if(b) b.remove(); return; }
  if(!b){ b=document.createElement("div"); b.id="offline"; b.className="toast"; b.style.background="var(--bad)"; b.style.color="#fff"; b.textContent="You are offline — showing last loaded data"; document.body.appendChild(b); } }
addEventListener("online",netBanner); addEventListener("offline",netBanner);
if(token) start(); else $("authView").classList.remove("hidden");
// login page: "Download the laptop app" link when the installer is on this server
fetch(API+"/api/installer").then(r=>r.json()).then(i=>{ if(i.available) $("authDl").classList.remove("hidden"); }).catch(()=>{});
