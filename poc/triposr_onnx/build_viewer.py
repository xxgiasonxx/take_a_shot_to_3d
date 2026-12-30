import argparse
import base64
import gzip
import json
from pathlib import Path

TEMPLATE = r"""<!doctype html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>TripoSR FP16 ONNX — 3D 成果檢視</title>
<style>
  :root { color-scheme: dark; --bg:#080a0e; --panel:#131822; --line:#263042; --ink:#eef2f8; --muted:#93a1b8; --accent:#f2b65b; }
  * { box-sizing: border-box; }
  html, body { margin:0; height:100%; background:var(--bg); color:var(--ink); font-family: ui-sans-serif, system-ui, -apple-system, "Segoe UI", "Noto Sans TC", sans-serif; }
  body { display:flex; flex-direction:column; min-height:100vh; }
  header { display:flex; align-items:center; justify-content:space-between; gap:16px; padding:14px 20px; border-bottom:1px solid var(--line); background:rgba(11,14,20,.9); }
  .title { font-size:15px; font-weight:650; letter-spacing:.02em; }
  .title span { color:var(--accent); }
  .sub { color:var(--muted); font-size:12px; margin-top:3px; }
  main { flex:1; display:grid; grid-template-columns: minmax(0,1fr) 300px; min-height:0; }
  #stage { position:relative; min-height:420px; background:radial-gradient(ellipse at 50% 38%, #1c2534 0%, #11151d 50%, #080a0e 100%); }
  canvas { width:100%; height:100%; display:block; touch-action:none; cursor:grab; }
  canvas:active { cursor:grabbing; }
  .hint { position:absolute; left:16px; bottom:14px; font-size:12px; color:#9fb0c8; background:rgba(8,10,14,.65); border:1px solid var(--line); padding:6px 10px; border-radius:999px; backdrop-filter:blur(6px); }
  aside { border-left:1px solid var(--line); background:var(--panel); padding:16px; overflow:auto; display:flex; flex-direction:column; gap:14px; }
  .models { display:flex; flex-direction:column; gap:8px; }
  button { font:inherit; color:var(--ink); background:#1a2231; border:1px solid #2b374b; border-radius:10px; padding:9px 11px; cursor:pointer; text-align:left; }
  button:hover { border-color:#465672; }
  button.active { border-color:var(--accent); background:#2a2216; }
  .model-name { font-size:13px; font-weight:600; }
  .model-sub { font-size:11px; color:var(--muted); margin-top:2px; }
  .row { display:flex; gap:8px; }
  .row button { flex:1; text-align:center; }
  .card { border:1px solid var(--line); border-radius:12px; padding:12px; background:#0f141d; }
  .card h2 { margin:0 0 8px; font-size:12px; color:var(--muted); font-weight:600; letter-spacing:.04em; }
  .stat { display:flex; justify-content:space-between; gap:12px; padding:4px 0; font-size:12px; border-bottom:1px solid #1c2533; }
  .stat:last-child { border-bottom:0; }
  .stat b { font-weight:600; }
  .pill { display:inline-block; font-size:11px; padding:2px 8px; border-radius:999px; border:1px solid #36533d; color:#a7e5b4; background:#122218; }
  .note { color:var(--muted); font-size:11px; line-height:1.55; }
  footer { border-top:1px solid var(--line); padding:9px 20px; font-size:11px; color:var(--muted); background:#0a0d12; }
  @media (max-width: 760px) { main { grid-template-columns:1fr; grid-template-rows: 58vh auto; } aside { border-left:0; border-top:1px solid var(--line); } }
</style>
</head>
<body>
<header>
  <div>
    <div class="title">Take a Shot to 3D <span>· TripoSR FP16 ONNX</span> — 成果檢視</div>
    <div class="sub">122³? 不是 — 128³ / 256³ density grid · marching cubes · vertex color GLB</div>
  </div>
  <div class="sub">離線自包含頁面</div>
</header>
<main>
  <div id="stage">
    <canvas id="gl"></canvas>
    <div class="hint">拖曳旋轉 · 滾輪縮放 · 雙擊重置</div>
  </div>
  <aside>
    <div class="card">
      <h2>模型</h2>
      <div class="models" id="models"></div>
    </div>
    <div class="row">
      <button id="auto">自動旋轉：開</button>
      <button id="reset">重置視角</button>
    </div>
    <div class="card">
      <h2 id="model-title">—</h2>
      <div class="stat"><span>頂點</span><b id="stat-verts">—</b></div>
      <div class="stat"><span>三角面</span><b id="stat-faces">—</b></div>
      <div class="stat"><span>GLB 大小</span><b id="stat-size">—</b></div>
      <div class="stat"><span>狀態</span><span class="pill">watertight</span></div>
    </div>
    <div class="card">
      <h2>備註</h2>
      <div class="note" id="stat-note">—</div>
    </div>
  </aside>
</main>
<footer>桌機 POC 產出（ONNX Runtime CPU, Linux）；手機端實機驗證待做。模型與演算法對齊 TripoSR 官方 extract_mesh。</footer>
<script>
const MODEL_DATA = __MODELS_JSON__;
const canvas = document.getElementById('gl');
const gl = canvas.getContext('webgl', { antialias: true, alpha: true, preserveDrawingBuffer: true });
if (!gl) { document.getElementById('stage').innerHTML = '<div style="padding:24px;color:#f99">此瀏覽器不支援 WebGL</div>'; throw new Error('no webgl'); }
const uintExt = gl.getExtension('OES_element_index_uint');
if (!uintExt) {
  canvas.remove();
  document.getElementById('stage').insertAdjacentHTML('beforeend', '<div style="padding:24px;color:#f99">此瀏覽器缺少 OES_element_index_uint，無法顯示 Uint32 索引網格</div>');
  throw new Error('no uint indices extension');
}

function mat4Perspective(fovy, aspect, near, far) {
  const f = 1 / Math.tan(fovy / 2), nf = 1 / (near - far);
  return new Float32Array([f / aspect,0,0,0, 0,f,0,0, 0,0,(far + near) * nf,-1, 0,0,2 * far * near * nf,0]);
}
function mat4LookAt(eye, target, up) {
  let zx = eye[0] - target[0], zy = eye[1] - target[1], zz = eye[2] - target[2];
  let l = Math.hypot(zx, zy, zz) || 1; zx /= l; zy /= l; zz /= l;
  let xx = up[1] * zz - up[2] * zy, xy = up[2] * zx - up[0] * zz, xz = up[0] * zy - up[1] * zx;
  l = Math.hypot(xx, xy, xz) || 1; xx /= l; xy /= l; xz /= l;
  const yx = zy * xz - zz * xy, yy = zz * xx - zx * xz, yz = zx * xy - zy * xx;
  return new Float32Array([xx,yx,zx,0, xy,yy,zy,0, xz,yz,zz,0, -(xx * eye[0] + xy * eye[1] + xz * eye[2]), -(yx * eye[0] + yy * eye[1] + yz * eye[2]), -(zx * eye[0] + zy * eye[1] + zz * eye[2]), 1]);
}
function mat4Mul(a, b) {
  const o = new Float32Array(16);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
    o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
  }
  return o;
}
function b64Bytes(b64) {
  const bin = atob(b64), out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
async function gunzipBytes(bytes) {
  if (typeof DecompressionStream === 'undefined') throw new Error('此瀏覽器不支援 DecompressionStream');
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}
function readAccessor(doc, bin, index) {
  const a = doc.accessors[index], bv = doc.bufferViews[a.bufferView];
  const types = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
  const comps = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[a.type];
  const Ctor = types[a.componentType];
  const count = a.count * comps;
  const offset = (bv.byteOffset || 0) + (a.byteOffset || 0);
  const stride = bv.byteStride || Ctor.BYTES_PER_ELEMENT * comps;
  const data = new Ctor(count);
  if (stride === Ctor.BYTES_PER_ELEMENT * comps) {
    const copy = bin.slice(offset, offset + count * Ctor.BYTES_PER_ELEMENT);
    data.set(new Ctor(copy.buffer, 0, count));
  } else {
    for (let i = 0; i < a.count; i++) {
      const copy = bin.slice(offset + i * stride, offset + i * stride + Ctor.BYTES_PER_ELEMENT * comps);
      data.set(new Ctor(copy.buffer, 0, comps), i * comps);
    }
  }
  return { data, comps, normalized: !!a.normalized, componentType: a.componentType, count: a.count };
}
function parseGLB(bytes) {
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (dv.getUint32(0, true) !== 0x46546c67) throw new Error('not glb');
  let off = 12, doc = null, bin = null;
  while (off < dv.byteLength) {
    const len = dv.getUint32(off, true), typ = dv.getUint32(off + 4, true); off += 8;
    const chunk = bytes.subarray(off, off + len); off += len;
    if (typ === 0x4e4f534a) doc = JSON.parse(new TextDecoder().decode(chunk));
    else if (typ === 0x004e4942) bin = chunk;
  }
  const prim = doc.meshes[0].primitives[0];
  const posAcc = readAccessor(doc, bin, prim.attributes.POSITION);
  const colAcc = readAccessor(doc, bin, prim.attributes.COLOR_0);
  const idxAcc = readAccessor(doc, bin, prim.indices);
  const n = posAcc.count;
  const positions = new Float32Array(n * 3);
  positions.set(posAcc.data.subarray(0, n * 3));
  const colors = new Float32Array(n * 3);
  const colDiv = colAcc.componentType === 5126 ? 1 : (colAcc.componentType === 5121 ? 255 : 65535);
  for (let i = 0; i < n; i++) {
    colors[i * 3] = colAcc.data[i * colAcc.comps] / colDiv;
    colors[i * 3 + 1] = colAcc.data[i * colAcc.comps + 1] / colDiv;
    colors[i * 3 + 2] = colAcc.data[i * colAcc.comps + 2] / colDiv;
  }
  const indices = new Uint32Array(idxAcc.count);
  for (let i = 0; i < idxAcc.count; i++) indices[i] = idxAcc.data[i];
  let minX = Infinity, minY = Infinity, minZ = Infinity, maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;
  for (let i = 0; i < n; i++) {
    const x = positions[i * 3], y = positions[i * 3 + 1], z = positions[i * 3 + 2];
    if (x < minX) minX = x; if (x > maxX) maxX = x;
    if (y < minY) minY = y; if (y > maxY) maxY = y;
    if (z < minZ) minZ = z; if (z > maxZ) maxZ = z;
  }
  const cx = (minX + maxX) / 2, cy = (minY + maxY) / 2, cz = (minZ + maxZ) / 2;
  const extent = Math.max(maxX - minX, maxY - minY, maxZ - minZ) || 1;
  const scale = 1.45 / extent;
  for (let i = 0; i < n; i++) {
    positions[i * 3] = (positions[i * 3] - cx) * scale;
    positions[i * 3 + 1] = (positions[i * 3 + 1] - cy) * scale;
    positions[i * 3 + 2] = (positions[i * 3 + 2] - cz) * scale;
  }
  const normals = new Float32Array(n * 3);
  for (let i = 0; i < indices.length; i += 3) {
    const ia = indices[i] * 3, ib = indices[i + 1] * 3, ic = indices[i + 2] * 3;
    const ax = positions[ia], ay = positions[ia + 1], az = positions[ia + 2];
    const e1x = positions[ib] - ax, e1y = positions[ib + 1] - ay, e1z = positions[ib + 2] - az;
    const e2x = positions[ic] - ax, e2y = positions[ic + 1] - ay, e2z = positions[ic + 2] - az;
    const nx = e1y * e2z - e1z * e2y, ny = e1z * e2x - e1x * e2z, nz = e1x * e2y - e1y * e2x;
    normals[ia] += nx; normals[ia + 1] += ny; normals[ia + 2] += nz;
    normals[ib] += nx; normals[ib + 1] += ny; normals[ib + 2] += nz;
    normals[ic] += nx; normals[ic + 1] += ny; normals[ic + 2] += nz;
  }
  for (let i = 0; i < n; i++) {
    const x = normals[i * 3], y = normals[i * 3 + 1], z = normals[i * 3 + 2];
    const l = Math.hypot(x, y, z) || 1;
    normals[i * 3] = x / l; normals[i * 3 + 1] = y / l; normals[i * 3 + 2] = z / l;
  }
  let floorY = Infinity;
  for (let i = 0; i < n; i++) floorY = Math.min(floorY, positions[i * 3 + 1]);
  return { positions, normals, colors, indices, vertexCount: n, faceCount: indices.length / 3, floorY, byteLength: bytes.length };
}

const meshVS = `attribute vec3 aPosition; attribute vec3 aNormal; attribute vec3 aColor;
uniform mat4 uMVP; varying vec3 vNormal; varying vec3 vColor; varying vec3 vWorld;
void main(){ vec4 wp = vec4(aPosition, 1.0); vWorld = wp.xyz; vNormal = aNormal; vColor = aColor; gl_Position = uMVP * wp; }`;
const meshFS = `precision mediump float; varying vec3 vNormal; varying vec3 vColor; varying vec3 vWorld;
uniform vec3 uEye;
void main(){
  vec3 n = normalize(vNormal); if (!gl_FrontFacing) n = -n;
  vec3 v = normalize(uEye - vWorld);
  vec3 key = normalize(vec3(0.55, 0.85, 0.7));
  vec3 fill = normalize(vec3(-0.65, 0.25, 0.35));
  float diff = 0.52 + 0.58 * max(dot(n, key), 0.0) + 0.22 * max(dot(n, fill), 0.0);
  float rim = pow(1.0 - max(dot(n, v), 0.0), 2.2) * 0.22;
  vec3 base = pow(max(vColor, vec3(0.0)), vec3(0.78));
  vec3 col = base * diff + vec3(0.72, 0.82, 1.0) * rim;
  gl_FragColor = vec4(min(col, vec3(1.0)), 1.0);
}`;
const gridVS = `attribute vec3 aPosition; uniform mat4 uMVP; void main(){ gl_Position = uMVP * vec4(aPosition, 1.0); }`;
const gridFS = `precision mediump float; void main(){ gl_FragColor = vec4(0.42, 0.54, 0.72, 0.30); }`;

function makeProgram(vs, fs) {
  function sh(type, src) { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; }
  const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, vs)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, fs)); gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p)); return p;
}
const meshProg = makeProgram(meshVS, meshFS), gridProg = makeProgram(gridVS, gridFS);
const mvpLoc = gl.getUniformLocation(meshProg, 'uMVP'), eyeLoc = gl.getUniformLocation(meshProg, 'uEye');
const gMvpLoc = gl.getUniformLocation(gridProg, 'uMVP');
let gridBuffer = null;
const state = { key: null, mesh: null, yaw: 0.65, pitch: 0.18, distance: 3.4, auto: true, dragging: false, lastX: 0, lastY: 0, lastT: 0 };
const meshBuffers = {};

function buildGrid() {
  const y = state.mesh ? state.mesh.floorY - 0.015 : -0.8;
  const lines = [];
  for (let i = -8; i <= 8; i++) {
    const c = i * 0.25;
    if (Math.abs(c) > 1.95) continue;
    lines.push(-1.95, y, c, 1.95, y, c, c, y, -1.95, c, y, 1.95);
  }
  gridBuffer = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, gridBuffer); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(lines), gl.STATIC_DRAW);
}

function uploadMesh(mesh) {
  if (!meshBuffers.bufPos) {
    meshBuffers.bufPos = gl.createBuffer(); meshBuffers.bufNor = gl.createBuffer(); meshBuffers.bufCol = gl.createBuffer(); meshBuffers.bufIdx = gl.createBuffer();
  }
  gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufPos); gl.bufferData(gl.ARRAY_BUFFER, mesh.positions, gl.STATIC_DRAW);
  gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufNor); gl.bufferData(gl.ARRAY_BUFFER, mesh.normals, gl.STATIC_DRAW);
  gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufCol); gl.bufferData(gl.ARRAY_BUFFER, mesh.colors, gl.STATIC_DRAW);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, meshBuffers.bufIdx); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, mesh.indices, gl.STATIC_DRAW);
  buildGrid();
}

let loadSeq = 0;
async function selectModel(key) {
  if (!MODEL_DATA[key]) return;
  const seq = ++loadSeq;
  const meta = MODEL_DATA[key];
  state.key = key;
  state.mesh = null;
  document.querySelectorAll('[data-model]').forEach(el => el.classList.toggle('active', el.dataset.model === key));
  document.getElementById('model-title').textContent = meta.title;
  document.getElementById('stat-verts').textContent = '載入中…';
  document.getElementById('stat-faces').textContent = '—';
  document.getElementById('stat-size').textContent = '—';
  document.getElementById('stat-note').textContent = meta.note;
  if (!meshBuffers.cache) meshBuffers.cache = {};
  let mesh = meshBuffers.cache[key];
  if (!mesh) {
    try {
      const raw = await gunzipBytes(b64Bytes(meta.glb));
      mesh = parseGLB(raw);
    } catch (err) {
      if (seq === loadSeq) {
        document.getElementById('stat-verts').textContent = '載入失敗';
        document.getElementById('stat-note').textContent = String(err);
      }
      return;
    }
    meshBuffers.cache[key] = mesh;
  }
  if (seq !== loadSeq) return;
  state.mesh = mesh;
  state.yaw = meta.yaw || 0.65; state.pitch = 0.18; state.distance = 3.4;
  uploadMesh(state.mesh);
  document.getElementById('stat-verts').textContent = state.mesh.vertexCount.toLocaleString();
  document.getElementById('stat-faces').textContent = state.mesh.faceCount.toLocaleString();
  document.getElementById('stat-size').textContent = state.mesh.byteLength >= 1000000 ? (state.mesh.byteLength / 1000000).toFixed(2) + ' MB' : Math.round(state.mesh.byteLength / 1000) + ' KB';
}

function setupUI() {
  const wrap = document.getElementById('models');
  Object.keys(MODEL_DATA).forEach(key => {
    const meta = MODEL_DATA[key];
    const b = document.createElement('button');
    b.dataset.model = key;
    b.innerHTML = '<div class="model-name">' + meta.title + '</div><div class="model-sub">' + meta.subtitle + '</div>';
    b.addEventListener('click', () => selectModel(key));
    wrap.appendChild(b);
  });
  document.getElementById('auto').addEventListener('click', () => {
    state.auto = !state.auto;
    document.getElementById('auto').textContent = '自動旋轉：' + (state.auto ? '開' : '關');
  });
  document.getElementById('reset').addEventListener('click', () => {
    state.yaw = state.mesh && MODEL_DATA[state.key].yaw || 0.65; state.pitch = 0.18; state.distance = 3.4;
  });
  canvas.addEventListener('pointerdown', e => { state.dragging = true; state.lastX = e.clientX; state.lastY = e.clientY; canvas.setPointerCapture(e.pointerId); });
  canvas.addEventListener('pointermove', e => {
    if (!state.dragging) return;
    state.yaw -= (e.clientX - state.lastX) * 0.008;
    state.pitch = Math.max(-1.35, Math.min(1.35, state.pitch + (e.clientY - state.lastY) * 0.008));
    state.lastX = e.clientX; state.lastY = e.clientY;
  });
  const stop = () => { state.dragging = false; };
  canvas.addEventListener('pointerup', stop); canvas.addEventListener('pointercancel', stop);
  canvas.addEventListener('wheel', e => { e.preventDefault(); state.distance = Math.max(1.8, Math.min(8, state.distance * (1 + Math.sign(e.deltaY) * 0.08))); }, { passive: false });
  canvas.addEventListener('dblclick', () => { state.yaw = MODEL_DATA[state.key].yaw || 0.65; state.pitch = 0.18; state.distance = 3.4; });
}

function resize() {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const w = Math.max(1, Math.floor(canvas.clientWidth * dpr)), h = Math.max(1, Math.floor(canvas.clientHeight * dpr));
  if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
}

function frame(now) {
  const dt = Math.min(0.05, (now - (state.lastT || now)) / 1000); state.lastT = now;
  if (state.auto && !state.dragging) state.yaw += dt * 0.32;
  resize();
  const w = canvas.width, h = canvas.height;
  gl.viewport(0, 0, w, h);
  gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.enable(gl.DEPTH_TEST); gl.disable(gl.CULL_FACE);
  const aspect = w / Math.max(1, h);
  const cp = Math.cos(state.pitch), eye = [Math.sin(state.yaw) * cp * state.distance, Math.sin(state.pitch) * state.distance, Math.cos(state.yaw) * cp * state.distance];
  const proj = mat4Perspective(32 * Math.PI / 180, aspect, 0.05, 30);
  const view = mat4LookAt(eye, [0, 0.0, 0], [0, 1, 0]);
  const mvp = mat4Mul(proj, view);

  if (gridBuffer) {
    gl.useProgram(gridProg); gl.uniformMatrix4fv(gMvpLoc, false, mvp);
    gl.bindBuffer(gl.ARRAY_BUFFER, gridBuffer);
    const loc = gl.getAttribLocation(gridProg, 'aPosition');
    gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 3, gl.FLOAT, false, 0, 0);
    gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false);
    gl.drawArrays(gl.LINES, 0, 8 * 2 * 4);
    gl.depthMask(true); gl.disable(gl.BLEND);
  }
  if (state.mesh) {
    gl.useProgram(meshProg);
    gl.uniformMatrix4fv(mvpLoc, false, mvp); gl.uniform3fv(eyeLoc, eye);
    const aPos = gl.getAttribLocation(meshProg, 'aPosition'), aNor = gl.getAttribLocation(meshProg, 'aNormal'), aCol = gl.getAttribLocation(meshProg, 'aColor');
    gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufPos); gl.enableVertexAttribArray(aPos); gl.vertexAttribPointer(aPos, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufNor); gl.enableVertexAttribArray(aNor); gl.vertexAttribPointer(aNor, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, meshBuffers.bufCol); gl.enableVertexAttribArray(aCol); gl.vertexAttribPointer(aCol, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, meshBuffers.bufIdx);
    gl.drawElements(gl.TRIANGLES, state.mesh.indices.length, gl.UNSIGNED_INT, 0);
  }
  requestAnimationFrame(frame);
}

setupUI();
const q = new URLSearchParams(location.search);
const initial = q.get('model') || Object.keys(MODEL_DATA)[0];
selectModel(MODEL_DATA[initial] ? initial : Object.keys(MODEL_DATA)[0]);
if (q.has('yaw')) state.yaw = parseFloat(q.get('yaw'));
if (q.has('pitch')) state.pitch = parseFloat(q.get('pitch'));
if (q.has('zoom')) state.distance = parseFloat(q.get('zoom'));
if (q.get('auto') === '0') { state.auto = false; document.getElementById('auto').textContent = '自動旋轉：關'; }
requestAnimationFrame(frame);
</script>
</body>
</html>
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--samples", default="poc/triposr_onnx/samples")
    parser.add_argument("--out", default="poc/triposr_onnx/viewer.html")
    parser.add_argument("--models", default="beach_dog_256,beach_dog,avocado")
    args = parser.parse_args()
    samples = Path(args.samples)
    specs = {
        "beach_dog": {
            "file": "beach_dog_mesh_fp16.glb",
            "title": "沙灘狗 · 128³",
            "subtitle": "FP16 ONNX · 11,428 verts · 458 KB",
            "note": "128³ grid、radius 0.87、threshold 25；與 FP32 相比佔用 IoU 0.99923、mesh 頂點差 6 個。",
            "yaw": 0.65,
        },
        "beach_dog_256": {
            "file": "beach_dog_mesh_fp16_res256.glb",
            "title": "沙灘狗 · 256³",
            "subtitle": "FP16 ONNX · 47,005 verts · 1.88 MB",
            "note": "高解析度版本：47,005 頂點／94,010 面，watertight；桌機 ONNX Runtime CPU 全流程實測 42.9–61.5 秒、峰值 4.6 GB。",
            "yaw": 0.65,
        },
        "avocado": {
            "file": "avocado_mesh_fp16.glb",
            "title": "牛油果 · 128³",
            "subtitle": "FP16 ONNX · 9,994 verts · 401 KB",
            "note": "第二個測試物件（官方 pair_avocado 的灰底輸入）；9,994 頂點／19,984 面，watertight。",
            "yaw": 0.65,
        },
    }
    model_data = {}
    for key in args.models.split(","):
        spec = specs[key]
        data = (samples / spec["file"]).read_bytes()
        model_data[key] = {
            "title": spec["title"],
            "subtitle": spec["subtitle"],
            "note": spec["note"],
            "yaw": spec["yaw"],
            "glb": base64.b64encode(gzip.compress(data, compresslevel=6, mtime=0)).decode("ascii"),
        }
    html = TEMPLATE.replace("__MODELS_JSON__", json.dumps(model_data, ensure_ascii=False))
    html = html.replace("122³? 不是 — 128³ / 256³ density grid · marching cubes · vertex color GLB", "density grid · marching cubes · vertex color GLB")
    out = Path(args.out)
    out.write_text(html, encoding="utf-8")
    print(f"wrote {out} ({len(html):,} chars, {out.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
