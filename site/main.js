{
const $ = id => document.getElementById(id), all = (s, r = document) => [...r.querySelectorAll(s)];
const calm = matchMedia('(prefers-reduced-motion:reduce)').matches;
const root = document.documentElement;

/* ---------- Wallpapers: each one is a cloth of another color ---------- */
const walls = [
  { name: 'Terracotta', accent: '#e7a08f', on: '#2a1511', deep: '#4d2a2e' },
  { name: 'Tide', accent: '#8fb7f2', on: '#0d1a30', deep: '#1c2f66' },
  { name: 'Moss', accent: '#b5cf8b', on: '#18210c', deep: '#2b4230' },
  { name: 'Orchid', accent: '#cfa2e8', on: '#23122e', deep: '#432a63' },
];
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
let wall = 0;
try { wall = Math.min(3, Math.max(0, localStorage.getItem('hv-wall') | 0)); } catch {}
const tint = { a: rgb(walls[wall].accent), d: rgb(walls[wall].deep) };
$('walls').innerHTML = walls.map((w, i) => `<button type="button" style="--c:${w.accent}" aria-label="${w.name} wallpaper" title="${w.name}" data-i="${i}"></button>`).join('');
const setWall = i => {
  wall = (i + walls.length) % walls.length;
  root.style.setProperty('--accent', walls[wall].accent);
  root.style.setProperty('--on', walls[wall].on);
  all('#walls button').forEach((b, k) => b.setAttribute('aria-pressed', k === wall));
  try { localStorage.setItem('hv-wall', wall); } catch {}
};
setWall(wall);
$('walls').onclick = e => { const b = e.target.closest('button'); if (b) setWall(+b.dataset.i); };

/* ---------- The veil: folds of cloth with light behind, dithered in a 4x4 Bayer matrix ----------
   Drawn at a third of the resolution, one pixel per dot, so it costs very little. */
const vertex = 'attribute vec2 p;void main(){gl_Position=vec4(p,0.,1.);}';
const fragment = `precision highp float;
uniform vec2 size,mouse;uniform float time,kind,glow;uniform vec3 accent,deep;
float bayer2(vec2 a){a=floor(a);return fract(a.x/2.+a.y*a.y*.75);}
float bayer(vec2 a){return bayer2(.5*a)*.25+bayer2(a);}
void main(){
  vec2 uv=gl_FragCoord.xy/size;float wide=size.x/size.y;
  vec2 p=vec2(uv.x*wide,uv.y);
  p=mat2(.985,.174,-.174,.985)*p;                       /* hangs at the tilt of the mark */
  float t=time*.16;
  float drift=sin(p.y*2.3+t*1.3+p.x*.6)*.4+sin(p.y*1.1-t+p.x*1.3)*.75;
  float x=p.x*2.3+p.y*.55+drift;
  float fold=.5+.5*sin(x*2.2+sin(x*.9+t)*1.5);
  float fine=.5+.5*sin(x*6.1+p.y*1.1-t*1.7+fold*2.);
  float cloth=pow(fold,1.7)*.78+pow(fine,3.)*.2*fold;
  float sweep=.5+.5*sin(p.x*1.15+p.y*.75-t*2.1);        /* the light walking behind it */
  float v=cloth*(.68+.5*sweep)+.05*sweep;
  vec2 m=(uv-mouse)*vec2(wide,1.);
  v+=glow*.34*exp(-dot(m,m)*9.)*(.35+fold);
  if(kind<.5){                                           /* hero: dark where the words are */
    float side=wide>1.?smoothstep(.12,.8,uv.x*.72+uv.y*.42):smoothstep(.42,1.,uv.y);
    v*=.13+.98*side;
  }else if(kind<1.5)v=v*.8+.08;
  v=clamp(v,0.,1.);
  float steps=11.;
  float q=floor(v*steps+bayer(gl_FragCoord.xy))/steps;
  vec3 base=vec3(.071,.075,.086),c;
  if(kind>1.5){gl_FragColor=vec4(vec3(1.),1.)*q*.55;return;}
  c=mix(base,deep,smoothstep(0.,.38,q));
  c=mix(c,accent,smoothstep(.3,.86,q));
  c=mix(c,vec3(1.,.985,.96),smoothstep(.84,1.05,q)*.6);
  gl_FragColor=vec4(c,1.);
}`;
const veils = [];
for (const c of all('[data-veil]')) {
  const kind = { hero: 0, desk: 1, install: 2 }[c.dataset.veil];
  const gl = c.getContext('webgl', { alpha: kind === 2, antialias: false, powerPreference: 'low-power' });
  if (!gl) { c.style.background = kind === 2 ? 'none' : 'linear-gradient(100deg,#121316 30%,var(--accent))'; continue; }
  const program = gl.createProgram();
  for (const [type, code] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
    const s = gl.createShader(type); gl.shaderSource(s, code); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(s));
    gl.attachShader(program, s);
  }
  gl.linkProgram(program); gl.useProgram(program);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.bindAttribLocation(program, 0, 'p');
  gl.vertexAttribPointer(gl.getAttribLocation(program, 'p'), 2, gl.FLOAT, false, 0, 0);
  const u = n => gl.getUniformLocation(program, n);
  const v = { c, gl, kind, seen: false, u: Object.fromEntries(['size', 'mouse', 'time', 'kind', 'glow', 'accent', 'deep'].map(n => [n, u(n)])), x: .7, y: .6, tx: .7, ty: .6, glow: 0, to: 0 };
  veils.push(v);
  c.parentElement.addEventListener('pointermove', e => { const r = c.getBoundingClientRect(); v.tx = (e.clientX - r.left) / r.width; v.ty = 1 - (e.clientY - r.top) / r.height; v.to = 1; }, { passive: true });
  c.parentElement.addEventListener('pointerleave', () => v.to = 0);
}
const drawVeil = (v, now) => {
  const { c, gl, u } = v, w = Math.ceil(c.clientWidth / 3), h = Math.ceil(c.clientHeight / 3);
  if (!w || !h) return;
  if (c.width !== w || c.height !== h) { c.width = w; c.height = h; gl.viewport(0, 0, w, h); }
  v.x += (v.tx - v.x) * .07; v.y += (v.ty - v.y) * .07; v.glow += (v.to - v.glow) * .05;
  gl.uniform2f(u.size, w, h); gl.uniform2f(u.mouse, v.x, v.y);
  gl.uniform1f(u.time, now / 1000 + 14); gl.uniform1f(u.kind, v.kind); gl.uniform1f(u.glow, v.glow);
  gl.uniform3fv(u.accent, tint.a); gl.uniform3fv(u.deep, tint.d);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
};
let last = 0;
const weave = now => {
  requestAnimationFrame(weave);
  if (now - last < 30) return; last = now;
  const a = rgb(walls[wall].accent), d = rgb(walls[wall].deep), k = calm ? 1 : .07;
  for (let i = 0; i < 3; i++) { tint.a[i] += (a[i] - tint.a[i]) * k; tint.d[i] += (d[i] - tint.d[i]) * k; }
  for (const v of veils) if (v.seen) drawVeil(v, calm ? 0 : now);
};
const near = new IntersectionObserver(es => es.forEach(e => veils.find(v => v.c === e.target).seen = e.isIntersecting));
veils.forEach(v => near.observe(v.c));
requestAnimationFrame(weave);

/* ---------- Glass: a dithered gradient behind the content of each panel ---------- */
const bayer4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
const panes = all('.glass').map(box => { const c = document.createElement('canvas'); c.className = 'dots'; c.setAttribute('aria-hidden', 'true'); box.prepend(c); return { box, c }; });
const paint = ({ box, c }) => {
  if (!box.offsetWidth) return;
  const px = +$('size').value, force = $('dither').value / 100;
  const w = c.width = Math.ceil(box.offsetWidth / px), h = c.height = Math.ceil(box.offsetHeight / px), g = c.getContext('2d'), d = g.createImageData(w, h);
  if (force) for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const t = .5 + .5 * Math.cos((x / w * .9 + y / h * 1.1) * Math.PI * 1.25);
    if (t * .62 > (bayer4[(y & 3) * 4 + (x & 3)] + .5) / 16) { const k = (y * w + x) * 4; d.data[k] = d.data[k + 1] = d.data[k + 2] = 255; d.data[k + 3] = force * 30; }
  }
  g.putImageData(d, 0, 0);
};
const knobs = { solid: v => v + '%', dither: v => +v ? v + '%' : 'Off', size: v => v + ' px' };
const applyGlass = () => {
  for (const k in knobs) { const e = $(k); $(k + 'Out').textContent = knobs[k](e.value); e.style.setProperty('--v', (e.value - e.min) / (e.max - e.min) * 100 + '%'); }
  root.style.setProperty('--solid', $('solid').value / 100); panes.forEach(paint);
};
$('set').oninput = applyGlass;
$('set').onsubmit = e => e.preventDefault();
$('set').onreset = () => setTimeout(applyGlass);
const boxes = new ResizeObserver(es => es.forEach(e => paint(panes.find(p => p.box === e.target))));
applyGlass(); panes.forEach(p => boxes.observe(p.box));

/* ---------- The terminal types for itself ---------- */
const term = $('term'), prompt = (dir, git) => [`<s>╭─</s> <b>you</b> <i>${dir}</i>${git ? ' <s>main</s>' : ''}`, '<s>╰─</s> <i>$</i> '];
const scripts = [
  ['~', 0, 'ls', ['Documents  Pictures  projects']],
  ['~', 0, 'cd projects/veil', []],
  ['projects/veil', 1, 'git status --short', ['<i>M</i> src/light.rs']],
  ['projects/veil', 1, 'hyprveil doctor', ['<s>checking the desktop...</s>']],
];
let typing = 0, line = 0;
const row = html => { const d = document.createElement('div'); d.innerHTML = html; term.append(d); while (term.children.length > 24) term.children[1].remove(); return d; };
const pause = ms => new Promise(r => setTimeout(r, ms));
const type = async () => {
  if (typing) return; typing = 1;
  term.querySelector('.cur')?.remove();
  const [dir, git, text, out] = scripts[line++ % scripts.length], [a, b] = prompt(dir, git);
  const open = [...term.children].at(-1);
  if (open?.dataset.open) { open.previousElementSibling.innerHTML = a; open.remove(); } else row(a);
  const d = row(b + '<span></span><span class="cur"></span>'), s = d.querySelector('span');
  if (calm) s.textContent = text; else for (const ch of text) { s.textContent += ch; await pause(46 + Math.random() * 60); }
  await pause(calm ? 0 : 260); d.querySelector('.cur').remove(); out.forEach(row); row('&nbsp;');
  const [c, e] = prompt(scripts[line % scripts.length][0], scripts[line % scripts.length][1]);
  row(c); row(e + '<span class="cur"></span>').dataset.open = 1; typing = 0;
};
row(prompt('~')[0]); row(prompt('~')[1] + '<span class="cur"></span>').dataset.open = 1;

/* ---------- Dock and launcher ---------- */
const icon = {
  term: '<rect x="3" y="5" width="26" height="22" rx="5" fill="#2c2d33"/><path d="m9 12 5 4-5 4" fill="none" stroke="var(--accent)" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M17 20.5h6" stroke="#f3f1ed" stroke-width="2.6" stroke-linecap="round"/>',
  launch: '<circle cx="14" cy="14" r="8.5" fill="none" stroke="#f3f1ed" stroke-width="3"/><path d="m21 21 6.5 6.5" stroke="var(--accent)" stroke-width="4" stroke-linecap="round"/>',
  glass: '<g stroke-width="3" stroke-linecap="round"><path d="M5 10h22M5 22h22" stroke="#77746f"/></g><circle cx="20" cy="10" r="4.6" fill="#f3f1ed"/><circle cx="11" cy="22" r="4.6" fill="var(--accent)"/>',
  paper: '<rect x="3" y="5" width="26" height="22" rx="5" fill="var(--accent)"/><circle cx="21.500" cy="12" r="3" fill="#fff"/><path d="M3 23c5-9 9-8 13-3 4 4 8 2 13-3v5a5 5 0 0 1-5 5H8a5 5 0 0 1-5-4Z" fill="var(--on)"/>',
  lock: '<path d="M10 15v-4a6 6 0 0 1 12 0v4" fill="none" stroke="#f3f1ed" stroke-width="3"/><rect x="6" y="14" width="20" height="14" rx="4" fill="#d9d5ce"/><circle cx="16" cy="21" r="2.4" fill="#2c2d33"/>',
};
const show = id => { const w = $(id); w.classList.toggle('off'); dots(); };
const tell = () => { const t = new Date().toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); $('clock').textContent = t; $('big').textContent = t; };
tell(); setInterval(tell, 5000);
const openLaunch = () => { $('launch').hidden = false; $('find').value = ''; search(); $('find').focus({ preventScroll: true }); };
const closeLaunch = back => { $('launch').hidden = true; if (back) dock.querySelector('[data-id=launch]').focus({ preventScroll: true }); };
const lockUp = () => { $('lock').hidden = false; $('lock').classList.remove('bye'); $('lock').focus({ preventScroll: true }); };
$('lock').onclick = () => { $('lock').classList.add('bye'); setTimeout(() => $('lock').hidden = true, calm ? 0 : 520); };
const apps = {
  term: ['Terminal', () => { if (term.classList.contains('off')) show('term'); type(); }],
  launch: ['Launcher', () => $('launch').hidden ? openLaunch() : closeLaunch()],
  glass: ['Glass settings', () => show('set')],
  paper: ['Next wallpaper', () => setWall(wall + 1)],
  lock: ['Lock the screen', lockUp],
};
const dock = $('dock');
dock.insertAdjacentHTML('beforeend', Object.entries(apps).map(([id, [name]]) => `<button type="button" data-id="${id}" aria-label="${name}" title="${name}"><svg viewBox="0 0 32 32" aria-hidden="true">${icon[id]}</svg></button>`).join(''));
const dots = () => { dock.querySelector('[data-id=term]').classList.toggle('on', !term.classList.contains('off')); dock.querySelector('[data-id=glass]').classList.toggle('on', !$('set').classList.contains('off')); };
dots();
/* Pull an icon sideways to move it; the others make room. */
let held = null;
dock.addEventListener('pointerdown', e => { const b = e.target.closest('button'); if (b && !e.button) held = { b, x: e.clientX, moved: false }; });
dock.addEventListener('pointermove', e => {
  if (!held) return;
  const { b } = held; let dx = e.clientX - held.x;
  if (!held.moved) { if (Math.abs(dx) < 8) return; held.moved = true; b.setPointerCapture(e.pointerId); b.classList.add('held'); }
  for (const [side, way] of [['nextElementSibling', 1], ['previousElementSibling', -1]]) {
    const n = b[side]; if (!n?.dataset.id) continue;
    const step = Math.abs(n.offsetLeft - b.offsetLeft);
    if (dx * way > step * .55) {
      way > 0 ? n.after(b) : n.before(b);
      held.x += step * way; dx -= step * way;
      if (!calm) n.animate([{ transform: `translateX(${step * way}px)` }, { transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.22,.8,.2,1)' });
      break;
    }
  }
  b.style.translate = dx + 'px 0';
});
const drop = () => { if (!held) return; const { b, moved } = held; held = null; if (moved) { b.classList.remove('held'); b.style.translate = ''; b.dataset.moved = 1; setTimeout(() => delete b.dataset.moved, 60); } };
dock.addEventListener('lostpointercapture', drop); addEventListener('pointerup', drop); addEventListener('pointercancel', drop);
dock.addEventListener('click', e => { const b = e.target.closest('button'); if (b && !b.dataset.moved) apps[b.dataset.id][1](); });

const actions = [['Terminal', 'App', apps.term[1]], ['Glass settings', 'App', () => { if ($('set').classList.contains('off')) show('set'); }], ...walls.map((w, i) => [w.name + ' wallpaper', 'Action', () => setWall(i)]), ['Lock the screen', 'Action', lockUp], ['Install Hyprveil', 'Page', () => $('install').scrollIntoView()]];
let hits = [], sel = 0;
const mark = () => all('#found li').forEach((l, k) => l.setAttribute('aria-selected', k === sel));
const search = () => { const q = $('find').value.trim().toLowerCase(); hits = actions.filter(a => a[0].toLowerCase().includes(q)).slice(0, 5); sel = 0; $('found').innerHTML = hits.map((a, i) => `<li role="option" data-i="${i}">${a[0]}<span>${a[1]}</span></li>`).join('') || '<li>Nothing found</li>'; mark(); };
const run = i => { if (!hits[i]) return; closeLaunch(); hits[i][2](); };
$('find').oninput = search;
$('find').onkeydown = e => {
  if (e.key === 'Escape') closeLaunch(true);
  else if (e.key === 'Enter') { e.preventDefault(); run(sel); }
  else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); sel = (sel + (e.key === 'ArrowDown' ? 1 : -1) + hits.length) % (hits.length || 1); mark(); }
};
$('found').onclick = e => { const l = e.target.closest('[data-i]'); if (l) run(+l.dataset.i); };
$('found').onpointermove = e => { const l = e.target.closest('[data-i]'); if (l && +l.dataset.i !== sel) { sel = +l.dataset.i; mark(); } };
$('desk').addEventListener('pointerdown', e => { if (!$('launch').hidden && !e.target.closest('.launch,.dock')) closeLaunch(); });

/* ---------- Real screens: one dissolves into the next in the same dots ---------- */
const shots = [
  ['settings', 'Settings', 'Ten pages, from network and monitors to power, with search.', 'Super+I'],
  ['launcher', 'Launcher', 'Apps, open windows and actions in one search.', 'Super+Space'],
  ['panel', 'Panel', 'Connections, sound, system load and music in the corner.', 'Super+N'],
  ['notifications', 'Notifications', 'The full history. Mark one as read, or clear them all.', ''],
  ['wallpapers', 'Wallpapers', 'See it on the desktop and the lock screen before you apply it.', ''],
  ['shortcuts', 'Shortcuts', 'Search by key, or by what it does.', 'Super+/'],
  ['power', 'Power', 'One key for each action, and it asks before shutting down.', 'Super+Esc'],
];
const canvas = $('shot'), pen = canvas.getContext('2d'), cell = 10, mw = 120, mh = 75;
const mask = Object.assign(document.createElement('canvas'), { width: mw, height: mh }), layer = Object.assign(document.createElement('canvas'), { width: 1200, height: 750 });
const pics = shots.map(([id]) => { const i = new Image; i.src = `img/${id}.webp`; return i; });
$('tabs').innerHTML = shots.map(([id, n], i) => `<button type="button" role="tab" id="tab-${id}" aria-controls="panel" aria-selected="${!i}" tabindex="${i ? -1 : 0}">${n}</button>`).join('');
const tabs = all('#tabs button'); let at = -1, turn = 0;
const dissolve = async i => {
  const mine = ++turn; try { await pics[i].decode(); } catch {} if (mine !== turn) return;
  if (at < 0 || calm) { pen.drawImage(pics[i], 0, 0, 1200, 750); return; }
  const g = mask.getContext('2d'), k = layer.getContext('2d'), from = document.createElement('canvas'); from.width = 1200; from.height = 750; from.getContext('2d').drawImage(canvas, 0, 0);
  const t0 = performance.now();
  const step = now => {
    if (mine !== turn) return; const p = Math.min(1, (now - t0) / 750), e = p * p * (3 - 2 * p), d = g.createImageData(mw, mh);
    for (let y = 0; y < mh; y++) for (let x = 0; x < mw; x++) { const lead = e * 2.1 - (x / mw * .75 + y / mh * .35); if (lead > (bayer4[(y & 3) * 4 + (x & 3)] + .5) / 16) d.data[(y * mw + x) * 4 + 3] = 255; }
    g.putImageData(d, 0, 0);
    k.globalCompositeOperation = 'copy'; k.imageSmoothingEnabled = false; k.drawImage(mask, 0, 0, mw * cell, mh * cell);
    k.globalCompositeOperation = 'source-in'; k.imageSmoothingEnabled = true; k.drawImage(pics[i], 0, 0, 1200, 750);
    pen.drawImage(from, 0, 0); if (p < 1) { pen.drawImage(layer, 0, 0); requestAnimationFrame(step); } else pen.drawImage(pics[i], 0, 0, 1200, 750);
  };
  requestAnimationFrame(step);
};
const pick = i => {
  i = (i + shots.length) % shots.length; if (i === at) return;
  dissolve(i); at = i; const [id, n, t, k] = shots[i];
  tabs.forEach((b, j) => { b.setAttribute('aria-selected', j === i); b.tabIndex = j === i ? 0 : -1; });
  const b = tabs[i], p = $('tabs'); if (p.scrollWidth > p.clientWidth) p.scrollTo({ left: b.offsetLeft - p.offsetLeft - (p.clientWidth - b.offsetWidth) / 2, behavior: calm ? 'auto' : 'smooth' });
  $('panel').setAttribute('aria-labelledby', 'tab-' + id); canvas.setAttribute('aria-label', `Hyprveil ${n.toLowerCase()} screen`);
  $('say').textContent = t; $('keys').innerHTML = k ? k.split('+').map(x => `<kbd>${x}</kbd>`).join(' ') : '';
};
tabs.forEach((b, i) => b.onclick = () => pick(i));
$('tabs').onkeydown = e => { const d = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (d) { e.preventDefault(); pick(at + d); tabs[at].focus({ preventScroll: true }); } };
let sx = 0; canvas.addEventListener('touchstart', e => sx = e.touches[0].clientX, { passive: true });
canvas.addEventListener('touchend', e => { const dx = e.changedTouches[0].clientX - sx; if (Math.abs(dx) > 50) pick(at + (dx < 0 ? 1 : -1)); }, { passive: true });
pick(0);

/* ---------- The boot animation, with the very pictures the system uses ---------- */
const strip = (src, n, cols, w, h, ms) => { const i = new Image; i.src = `boot/${src}.webp`; return { i, n, cols, w, h, ms }; };
const enter = strip('enter', 27, 9, 300, 292, 900), loop = strip('loop', 120, 12, 300, 292, 4000), leave = strip('leave', 48, 8, 324, 319, 800);
const ok = s => s.i.complete && s.i.naturalWidth > 0;
/* The pictures hold only the light, over black: added to the ground, they leave no edge. */
const put = (c, s, k, a) => { if (!ok(s)) return; const g = c.getContext('2d'); g.globalCompositeOperation = 'lighter'; g.globalAlpha = a; g.drawImage(s.i, k % s.cols * s.w, (k / s.cols | 0) * s.h, s.w, s.h, 300 - s.w, 292 - s.h, s.w * 2, s.h * 2); };
const play = (c, ground, hold, done) => {
  c.width = 600; c.height = 584; const t0 = performance.now(); let begin = 0, out = 0, asked = false;
  const frame = t => {
    const g = c.getContext('2d'); g.globalCompositeOperation = 'source-over'; g.globalAlpha = 1; g.fillStyle = ground; g.fillRect(0, 0, 600, 584);
    if (!ok(enter)) { if (asked || t - t0 > 2500) { done(); return; } requestAnimationFrame(frame); return; } /* slow line: don't keep the page waiting */
    begin ||= t; const e = t - begin;
    if (e < enter.ms) put(c, enter, Math.min(26, e / enter.ms * 27 | 0), 1);
    else {
      if (!out && (asked || e - enter.ms >= hold) && (ok(leave) || e > 6000)) { out = t; done(); }
      const q = out ? t - out : 0; if (q >= leave.ms) return;
      if (q < 220) put(c, ok(loop) ? loop : enter, ok(loop) ? (e - enter.ms) % loop.ms / loop.ms * 120 | 0 : 26, 1 - q / 220);
      if (out) put(c, leave, q / leave.ms * 48 | 0, Math.min(1, q / 220));
    }
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame); return () => asked = true;
};
const load = $('load');
if (calm) load.remove(); else {
  root.classList.add('wait');
  const skip = play(load.firstElementChild, '#121316', 1300, () => { setTimeout(() => { load.classList.add('go-on'); root.classList.add('ready'); root.classList.remove('wait'); }, 340); setTimeout(() => load.remove(), 1500); });
  load.onclick = skip;
  for (const e of ['wheel', 'touchmove', 'keydown']) addEventListener(e, skip, { once: true, passive: true });
}
const screen = $('screen'), small = screen.querySelector('canvas'); let busy = false;
const replay = () => {
  if (busy) return; if (calm) { screen.classList.add('open'); small.style.opacity = 0; return; }
  busy = true; screen.classList.remove('open'); small.style.opacity = 1;
  play(small, '#151619', 4000, () => { setTimeout(() => { screen.classList.add('open'); small.style.opacity = 0; }, 420); setTimeout(() => busy = false, 1500); });
};
$('again').onclick = replay;
const once = (el, fn) => { const o = new IntersectionObserver(e => { if (e[0].isIntersecting) { o.disconnect(); fn(); } }, { threshold: .45 }); o.observe(el); };
once(screen, replay); once(term, async () => { await type(); await pause(900); await type(); });

/* ---------- Install: the commands follow the choices ---------- */
const parts = () => [
  ['Get Hyprveil and install the desktop', 'git clone -b atelie-desktop https://github.com/tiagogp/hyprveil\ncd hyprveil\n./install.sh'],
  ['Set up monitors, keyboard and apps', './hyprveil setup'],
  $('o-boot').checked && ['Boot animation', 'sudo dnf install plymouth plymouth-plugin-script dracut grubby fontconfig dejavu-sans-fonts dejavu-sans-mono-fonts\nsudo ./hyprveil boot --install'],
  $('o-login').checked && ['Login screen', 'sudo dnf install greetd greetd-selinux\nsudo ./hyprveil login --install'],
  $('o-apps').checked && ['Apps and graphics driver', './hyprveil apps'],
].filter(Boolean);
let had = new Set;
const write = () => {
  const now = parts(); $('cmds').innerHTML = now.map(([t, c]) => `<div class="${had.size && !had.has(t) ? 'in' : ''}"><s># ${t}</s>\n${c}</div>`).join('\n');
  had = new Set(now.map(p => p[0]));
};
write(); $('opts').onchange = write;

all('[data-copy]').forEach(b => { const label = b.textContent; b.onclick = async () => {
  const el = document.querySelector(b.dataset.copy);
  const text = el.id === 'cmds' ? parts().map(([t, c]) => `# ${t}\n${c}`).join('\n\n') + '\n' : el.textContent;
  try { await navigator.clipboard.writeText(text); b.textContent = 'Copied'; }
  catch { const r = document.createRange(); r.selectNodeContents(el); getSelection().removeAllRanges(); getSelection().addRange(r); b.textContent = 'Selected'; }
  setTimeout(() => b.textContent = label, 1800);
}; });
}
