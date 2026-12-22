-- Laboratorio de vistas 2D: dibuja una escena procedural con los ejes de cada perfil.
local VP = require("src.engine.view_profiles")
local Screenshot = require("src.util.screenshot")
local Lab = {}
Lab.__index = Lab
local VW, VH, W, H = 820, 600, 1280, 720
local COS = math.sqrt(3) / 2
local K = {
  bg = {0.05, 0.074, 0.115}, panel = {0.072, 0.097, 0.14}, edge = {0.19, 0.26, 0.35},
  ink = {0.93, 0.95, 0.98}, muted = {0.62, 0.69, 0.78}, water = {0.105, 0.315, 0.44}, waterLight = {0.30, 0.64, 0.76}, tileA = {0.155, 0.225, 0.31},
  tileB = {0.195, 0.272, 0.365}, line = {0.105, 0.155, 0.215}, accent = {1.0, 0.70, 0.33},
  cyan = {0.35, 0.82, 0.90}, coral = {1.0, 0.45, 0.43}, leaf = {0.38, 0.76, 0.45},
  leafDark = {0.215, 0.50, 0.335}, wood = {0.62, 0.44, 0.29}, woodDark = {0.40, 0.27, 0.18},
  stone = {0.55, 0.62, 0.72}, stoneDark = {0.37, 0.44, 0.54}, violet = {0.62, 0.52, 0.95}, cream = {0.84, 0.79, 0.69},
}
local function col(c, a) love.graphics.setColor(c[1], c[2], c[3], a or 1) end
local function mix(a, b, t) return {a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t} end
local function shade(c, f) return {c[1] * f, c[2] * f, c[3] * f} end
local function proj(p, ox, oy, z)
  local a = p.axes
  return function(x, y, h)
    return ox + (a.x[1] * x + a.y[1] * y + a.z[1] * (h or 0)) * z,
           oy + (a.x[2] * x + a.y[2] * y + a.z[2] * (h or 0)) * z
  end
end
local function quad(pr, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
  local t = {}
  local function add(x, y, z) local u, v = pr(x, y, z); t[#t + 1] = u; t[#t + 1] = v end
  add(x1, y1, z1); add(x2, y2, z2); add(x3, y3, z3); add(x4, y4, z4)
  return t
end
local function poly(g, pts, mode) g.polygon(mode or "fill", pts) end
local seg
local function loop(t, verts, speed, off)
  local n = #verts
  local ph = ((t * speed + (off or 0)) % 1) * n
  local i = math.floor(ph) % n + 1
  local j = i % n + 1
  local f = ph - math.floor(ph)
  return verts[i][1] + (verts[j][1] - verts[i][1]) * f, verts[i][2] + (verts[j][2] - verts[i][2]) * f
end
-- Trayectoria del personaje según el esquema de movimiento activo.
local function path(move, t, cx, cy, rx, ry)
  if move == "4way" then
    return loop(t, {{cx - rx, cy + ry}, {cx + rx, cy + ry}, {cx + rx, cy - ry}, {cx - rx, cy - ry}}, 0.24, 0.55)
  elseif move == "8way" then
    local v = {}
    for i = 0, 7 do local a = i * math.pi / 4; v[#v + 1] = {cx + rx * math.cos(a), cy + ry * math.sin(a)} end
    return loop(t, v, 0.16, 0.2)
  elseif move == "diagonal45" then
    local r = math.min(rx, ry)
    return loop(t, {{cx, cy - r}, {cx + r, cy}, {cx, cy + r}, {cx - r, cy}}, 0.22, 0.3)
  elseif move == "platformer" then
    return cx + rx * math.sin(t * 1.1), cy + ry * 0.25
  elseif move == "beatEmUp" then
    return cx + rx * math.sin(t * 0.95), cy + ry * 0.55 * math.sin(t * 0.95 + 0.8)
  elseif move == "free" then
    return cx + rx * math.cos(t * 1.25), cy + ry * math.sin(t * 1.25)
  end
  return cx + rx * 0.85 * math.cos(t * 0.95 + 0.3), cy + ry * 0.75 * math.sin(t * 0.95 + 0.3)
end

local function backdrop(g, glow)
  for i = 0, 23 do
    local f = i / 23
    local c = mix(K.bg, {0.078, 0.104, 0.145}, f)
    g.setColor(c[1], c[2], c[3], 1); g.rectangle("fill", 0, i * 26, VW, 27)
  end
  if glow then
    col(glow, 0.07); g.circle("fill", 640, 120, 270); col(glow, 0.09); g.circle("fill", 640, 120, 120)
  end
end

local function explorer(g, cx, cy, s, facing)
  g.push(); g.translate(cx, cy); g.scale((facing or 1) * s, s)
  col(K.ink, 0.95); g.rectangle("fill", -10, -15, 7, 15, 3, 3); g.rectangle("fill", 3, -15, 7, 15, 3, 3)
  col(shade(K.accent, 0.62)); g.rectangle("fill", -17, -33, 8, 16, 4, 4)
  col(K.accent); g.rectangle("fill", -12, -36, 24, 23, 8, 8)
  col(K.cyan); g.rectangle("fill", -12, -38, 25, 5, 2, 2)
  col({0.98, 0.86, 0.73}); g.circle("fill", 1, -47, 11)
  col({0.2, 0.16, 0.15}); g.circle("fill", 6, -47, 2)
  col(K.coral); g.rectangle("fill", -11, -60, 23, 9, 4, 4); g.rectangle("fill", -11, -54, 28, 4, 2, 2)
  g.pop()
end

local function tree(g, u, v, z, s, sway)
  s = s or 1
  local w, h, r = 0.2 * z * s, 1.0 * z * s, 0.62 * z * s
  col(K.woodDark); g.rectangle("fill", u - w / 2, v - h, w, h, w / 2, w / 2)
  local cx, cy = u + (sway or 0), v - h - 0.42 * z * s
  col(K.leafDark); g.circle("fill", cx, cy + r * 0.12, r)
  col(K.leaf); g.circle("fill", cx - r * 0.16, cy - r * 0.14, r * 0.76)
  col(mix(K.leaf, {1, 1, 1}, 0.28)); g.circle("fill", cx - r * 0.3, cy - r * 0.3, r * 0.32)
end

local function orb(g, u, v, r, c, t)
  local rr = r * (1 + 0.08 * math.sin(t * 3))
  col(c, 0.12); g.circle("fill", u, v, rr * 2.4)
  col(c, 0.95); g.polygon("fill", u, v - rr, u + rr * 0.72, v, u, v + rr, u - rr * 0.72, v)
  col({1, 1, 1}, 0.55); g.polygon("fill", u, v - rr * 0.62, u + rr * 0.3, v - rr * 0.12, u, v - rr * 0.05, u - rr * 0.3, v - rr * 0.12)
end

-- Caja axonométrica/cenital: tapa + caras visibles según el perfil.
local function boxFaces(g, pr, p, x0, y0, x1, y1, z0, z1, cTop, cSide)
  local id = p.id
  if id == "topdown" or id == "aerial" then
    col(shade(cSide, 0.72)); poly(g, quad(pr, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1))
    col(cTop); poly(g, quad(pr, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1))
    col(mix(cTop, {1, 1, 1}, 0.4), 0.85); g.setLineWidth(1.5)
    g.polygon("line", quad(pr, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1)); g.setLineWidth(1)
  elseif id == "oblique" then
    col(shade(cSide, 0.7)); poly(g, quad(pr, x1, y0, z0, x1, y1, z0, x1, y1, z1, x1, y0, z1))
    col(cTop); poly(g, quad(pr, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1))
    col(cSide); poly(g, quad(pr, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1))
    col(shade(cSide, 0.45), 0.8); g.setLineWidth(1); g.polygon("line", quad(pr, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1))
  else
    col(shade(cSide, 0.68)); poly(g, quad(pr, x1, y0, z0, x1, y1, z0, x1, y1, z1, x1, y0, z1))
    col(shade(cSide, 0.86)); poly(g, quad(pr, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1))
    col(cTop); poly(g, quad(pr, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1))
    col(shade(cSide, 0.45), 0.4); g.setLineWidth(1.2); seg(g, pr, x1, y1, z0, x1, y1, z1)
    col(mix(cTop, {1, 1, 1}, 0.45), 0.8); g.setLineWidth(1.4)
    g.polygon("line", quad(pr, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1)); g.setLineWidth(1)
  end
end

local function shadowQuad(g, pr, x0, y0, x1, y1, dx, dy, a)
  col({0, 0, 0}, a or 0.25)
  poly(g, quad(pr, x0 + dx, y0 + dy, 0, x1 + dx, y0 + dy, 0, x1 + dx, y1 + dy, 0, x0 + dx, y1 + dy, 0))
end

local function glowPoly(g, pts, c, a, glow)
  if glow then
    local cx, cy, n = 0, 0, #pts / 2
    for i = 1, #pts, 2 do cx = cx + pts[i]; cy = cy + pts[i + 1] end
    cx, cy = cx / n, cy / n
    local ex = {}
    for i = 1, #pts, 2 do
      ex[#ex + 1] = cx + (pts[i] - cx) * 1.8; ex[#ex + 1] = cy + (pts[i + 1] - cy) * 1.8
    end
    col(c, glow); poly(g, ex)
  end
  col(c, a or 1); poly(g, pts)
end

local function accented(g, pts, c, a, glow) glowPoly(g, pts, c, a, glow) end
local function windowQuad(pr, x0, y0, x1, y1, z0, z1, y)
  return quad(pr, x0, y, z0, x1, y, z0, x1, y, z1, x0, y, z1)
end
seg = function(g, pr, ax, ay, az, bx, by, bz) local u1, v1 = pr(ax, ay, az); local u2, v2 = pr(bx, by, bz); g.line(u1, v1, u2, v2) end

local function drawTop(g, p, t, move)
  local z, pr = 62, proj(p, 410, 300, 62)
  backdrop(g, K.cyan)
  for cy = -4, 3 do for cx = -6, 5 do
    col(((cx + cy) % 2 == 0) and K.tileA or K.tileB)
    poly(g, quad(pr, cx, cy, 0, cx + 1, cy, 0, cx + 1, cy + 1, 0, cx, cy + 1, 0))
  end end
  col(K.line, 0.6); g.setLineWidth(1)
  for cx = -6, 6 do seg(g, pr, cx, -4, 0, cx, 4, 0) end
  for cy = -4, 4 do seg(g, pr, -6, cy, 0, 6, cy, 0) end
  local x0, y0 = pr(-6, -4, 0); local x1, y1 = pr(6, 4, 0)
  col(K.edge, 0.9); g.setLineWidth(2); g.rectangle("line", x0, y0, x1 - x0, y1 - y0, 8, 8)
  local cx, cy = pr(0, 0, 0)
  col(K.accent, 0.28); g.circle("line", cx, cy, 1.75 * z)
  col(K.cyan, 0.25); g.circle("line", cx, cy, 1.05 * z)
  for _, o in ipairs({{-3.9, -2.5}, {3.8, -2.3}, {4.1, 2.4}}) do
    local u, v = pr(o[1], o[2], 0); local s = 1.05 * z
    col({0, 0, 0}, 0.32); g.rectangle("fill", u - s / 2 + 5, v - s / 2 + 6, s, s, 8, 8)
    col(K.woodDark); g.rectangle("fill", u - s / 2, v - s / 2, s, s, 8, 8)
    col(K.wood); g.rectangle("fill", u - s / 2 + 3, v - s / 2 + 3, s - 6, s - 6, 6, 6)
    col(K.woodDark, 0.8); g.setLineWidth(2)
    g.line(u - s / 2 + 8, v - s / 2 + 8, u + s / 2 - 8, v + s / 2 - 8)
    g.line(u + s / 2 - 8, v - s / 2 + 8, u - s / 2 + 8, v + s / 2 - 8); g.setLineWidth(1)
  end
  for _, o in ipairs({{-4.4, 2.5, 0.9}, {4.6, 0.2, 0.85}}) do
    local u, v = pr(o[1], o[2], 0); local r = o[3] * 0.75 * z
    col({0, 0, 0}, 0.3); g.ellipse("fill", u + 6, v + 8, r, r * 0.92)
    col(K.leafDark); g.circle("fill", u, v, r); col(K.leaf); g.circle("fill", u - r * 0.14, v - r * 0.12, r * 0.72)
    col(mix(K.leaf, {1, 1, 1}, 0.25)); g.circle("fill", u - r * 0.3, v - r * 0.28, r * 0.32)
  end
  local px, py = path(move, t, 0.3, 0.25, 1.85, 1.3)
  local fx = path(move, t + 0.04, 0.3, 0.25, 1.85, 1.3)
  local u, v = pr(px, py, 0)
  col({0, 0, 0}, 0.35); g.ellipse("fill", u + 4, v + 6, 17, 12)
  local pulse = 0.5 + 0.5 * math.sin(t * 5)
  col(K.accent, 0.35 + 0.25 * pulse); g.setLineWidth(2); g.circle("line", u, v, 20 + pulse * 5)
  explorer(g, u, v + 6, 0.85, fx >= px and 1 or -1)
  for _, o in ipairs({{1.6, -2.4}, {-1.9, 1.9}}) do local ou, ov = pr(o[1], o[2], 0); orb(g, ou, ov, 11, K.cyan, t + o[1]) end
end

local function drawSide(g, p, t, move)
  local z, ground = 62, 466
  local pr = proj(p, 410, ground, z)
  for i = 1, 30 do
    local f = (i - 1) / 29
    local c = f < 0.6 and mix({0.055, 0.085, 0.17}, {0.13, 0.17, 0.30}, f / 0.6) or mix({0.13, 0.17, 0.30}, {0.36, 0.27, 0.38}, (f - 0.6) / 0.4)
    g.setColor(c[1], c[2], c[3], 1); g.rectangle("fill", 0, (i - 1) * 20, VW, 21)
  end
  col({1, 0.72, 0.42}, 0.07); g.circle("fill", 628, 150, 120)
  col({1, 0.78, 0.48}, 0.12); g.circle("fill", 628, 150, 72)
  col({1, 0.86, 0.62}, 0.95); g.circle("fill", 628, 150, 36)
  local scroll = t * 26
  local function cloud(bx, y, s, a)
    local x = ((bx - scroll * 0.15) % (VW + 260)) - 130
    col({0.72, 0.78, 0.92}, a)
    g.ellipse("fill", x, y, 46 * s, 14 * s); g.ellipse("fill", x - 22 * s, y - 8 * s, 26 * s, 15 * s)
    g.ellipse("fill", x + 12 * s, y - 12 * s, 30 * s, 18 * s); g.ellipse("fill", x + 40 * s, y - 4 * s, 22 * s, 11 * s)
  end
  cloud(120, 112, 1.0, 0.5); cloud(430, 78, 0.7, 0.38); cloud(760, 152, 0.85, 0.42)
  local function ridge(base, amp, freq, phase, c)
    local pts = {0, VH}
    for x = 0, VW, 20 do
      local y = base - amp * (0.55 + 0.45 * math.sin((x + phase) * freq)) - amp * 0.25 * math.sin((x + phase) * freq * 2.3 + 1.7)
      pts[#pts + 1] = x; pts[#pts + 1] = y
    end
    pts[#pts + 1] = VW; pts[#pts + 1] = VH; col(c); poly(g, pts)
  end
  ridge(356, 108, 0.0085, 80 + t * 10, {0.17, 0.21, 0.38})
  ridge(406, 84, 0.012, 420 + t * 18, {0.12, 0.19, 0.31})
  ridge(440, 44, 0.02, 200 + t * 30, {0.075, 0.20, 0.24})
  col({0.075, 0.11, 0.10}); g.rectangle("fill", 0, ground, VW, VH - ground)
  col({0.20, 0.50, 0.35}); g.rectangle("fill", 0, ground, VW, 10)
  col({0.38, 0.72, 0.48}, 0.8); g.rectangle("fill", 0, ground, VW, 2)
  col({0, 0, 0}, 0.18)
  for i = 0, 15 do g.rectangle("fill", 30 + i * 53 + (i % 3) * 7, ground + 26 + (i % 4) * 14, 16, 4, 2, 2) end
  for _, pl in ipairs({{-3.4, -1.4, 1.35, 1.55}, {1.5, 3.5, 2.15, 2.35}, {-5.6, -4.5, 0.55, 0.75}, {4.2, 5.6, 0.85, 1.05}}) do
    local u1, vt = pr(pl[1], 0, pl[4]); local u2, vb = pr(pl[2], 0, pl[3])
    col(K.stoneDark); g.rectangle("fill", u1, vt, u2 - u1, vb - vt + 12, 4, 4)
    col({0.27, 0.62, 0.42}); g.rectangle("fill", u1, vt, u2 - u1, 7, 4, 4)
    col({0.45, 0.80, 0.55}, 0.7); g.rectangle("fill", u1 + 3, vt + 1, u2 - u1 - 6, 2)
  end
  for i, c in ipairs({{-0.2, 2.45}, {0.7, 2.9}, {2.35, 3.05}}) do
    local u, v = pr(c[1], 0, c[2]); local rx = 4 + 6 * math.abs(math.cos(t * 3 + i * 0.9))
    col(K.accent, 0.13); g.circle("fill", u, v, 21)
    col(K.accent); g.ellipse("fill", u, v, rx, 12); col({1, 0.9, 0.62}); g.ellipse("fill", u - rx * 0.2, v - 3, rx * 0.35, 5)
  end
  local cyc = t % 2.2
  local jz = 0
  if cyc < 1.4 then local f = cyc / 1.4; jz = 1.7 * 4 * f * (1 - f) end
  local px = -0.4 + 0.7 * math.sin(t * 0.9)
  local u, v = pr(px, 0, jz); local gu, gv = pr(px, 0, 0)
  col({0, 0, 0}, 0.32); g.ellipse("fill", gu, gv + 5, 20 / (1 + jz * 0.5), 6 / (1 + jz * 0.5))
  explorer(g, u, v + 3, 0.9, math.cos(t * 0.9) >= 0 and 1 or -1)
  col({0.03, 0.05, 0.07}, 0.95)
  poly(g, {0, VH, 0, 556, 26, 566, 42, 540, 60, 584, 84, 548, 110, VH})
  poly(g, {VW, VH, VW, 552, 792, 560, 774, 536, 752, 580, 728, 544, 704, VH})
end

local function drawTown(g, p, t, move, aerial)
  local z, pr = 70, proj(p, 410, 352, 70)
  backdrop(g, aerial and K.accent or K.cyan)
  col(K.water, 0.9); poly(g, quad(pr, -5.6, -4.4, -0.02, 5.6, -4.4, -0.02, 5.6, -3.05, -0.02, -5.6, -3.05, -0.02))
  col(K.waterLight, 0.35); g.setLineWidth(2)
  for i = 0, 6 do
    local yy = -4.2 + (i % 3) * 0.38; local xx = -4.8 + i * 1.5 + 0.25 * math.sin(t + i)
    seg(g, pr, xx, yy, 0, xx + 0.55, yy, 0)
  end
  g.setLineWidth(1)
  for cy = -3, 3 do for cx = -5, 4 do
    col(((cx + cy) % 2 == 0) and K.tileA or K.tileB)
    poly(g, quad(pr, cx, cy, 0, cx + 1, cy, 0, cx + 1, cy + 1, 0, cx, cy + 1, 0))
  end end
  col(K.edge, 0.7); g.setLineWidth(1.5); g.polygon("line", quad(pr, -5, -3, 0, 5, -3, 0, 5, 4, 0, -5, 4, 0))
  col({0.07, 0.09, 0.12}); poly(g, quad(pr, -5, 4, -0.55, 5, 4, -0.55, 5, 4, 0, -5, 4, 0))
  col({0.12, 0.15, 0.20}); poly(g, quad(pr, 5, -3, -0.55, 5, 4, -0.55, 5, 4, 0, 5, -3, 0))
  col(K.woodDark); poly(g, quad(pr, -0.7, -4.35, 0, 0.7, -4.35, 0, 0.7, -3.0, 0, -0.7, -3.0, 0))
  col(K.wood); poly(g, quad(pr, -0.62, -4.3, 0.02, 0.62, -4.3, 0.02, 0.62, -3.05, 0.02, -0.62, -3.05, 0.02))
  local cxp, cyp = pr(0.1, 0.55, 0)
  col(K.cyan, 0.24); g.ellipse("line", cxp, cyp, 1.35 * z, 1.35 * z * 0.62)
  local flying = aerial or move == "aerial"
  local items = {
    { k = "b", x0 = -4.6, y0 = -2.7, x1 = -2.8, y1 = -1.0, h = 2.0, top = {0.84, 0.46, 0.32}, side = K.cream, a = -1.0 },
    { k = "b", x0 = 1.8, y0 = -2.8, x1 = 4.3, y1 = -0.9, h = 2.7, top = {0.42, 0.36, 0.68}, side = {0.52, 0.58, 0.68}, a = -0.9 },
    { k = "b", x0 = -4.6, y0 = 0.8, x1 = -3.4, y1 = 1.9, h = 1.4, top = {0.20, 0.55, 0.58}, side = K.cream, a = 1.9 },
    { k = "c", x0 = 3.1, y0 = 1.4, x1 = 3.9, y1 = 2.2, h = 0.85, a = 2.2 },
    { k = "t", x = 4.5, y = 0.25, s = 0.9, a = 0.25 }, { k = "t", x = -4.5, y = 0.0, s = 0.85, a = 0.0 },
    { k = "t", x = 0.2, y = -2.35, s = 0.8, a = -2.35 },
    { k = "o", x = 2.2, y = 1.0, z = 1.25, c = K.cyan, a = 1.0 }, { k = "o", x = -1.8, y = 0.2, z = 1.25, c = K.accent, a = 0.2 },
  }
  local ax, ay, aa, bx, by, ba
  if flying then
    ax, ay = path(move, t, 0.1, 0.55, 2.0, 1.25)
    aa = (aerial and 2.35 or 1.9) + 0.22 * math.sin(t * 2.4)
    bx, by = path(move, t - 0.3, 0.1, 0.55, 2.0, 1.25)
    ba = aa + 0.75 + 0.12 * math.sin(t * 2.0 + 1)
    for _, s in ipairs({{ ax + 0.2, ay + 0.14, 0.32, 0.55 }, { bx + 0.2, by + 0.14, 0.22, 0.4 }}) do
      local u, v = pr(s[1], s[2], 0)
      col({0, 0, 0}, s[3]); g.ellipse("fill", u, v + 2, s[4] * z, s[4] * z * 0.62)
      col(K.cyan, 0.3); g.ellipse("line", u, v + 2, s[4] * z * 1.35, s[4] * z * 0.62 * 1.35)
    end
  else
    local px, py = path(move, t, 0.1, 0.55, 2.0, 1.25)
    items[#items + 1] = { k = "h", x = px, y = py, a = py }
  end
  for i, it in ipairs(items) do it._i = i end
  table.sort(items, function(a, b) return a.a == b.a and a._i < b._i or a.a < b.a end)
  for _, it in ipairs(items) do
    if it.k == "b" then
      shadowQuad(g, pr, it.x0, it.y0, it.x1, it.y1, 0.32, 0.24, 0.26)
      boxFaces(g, pr, p, it.x0, it.y0, it.x1, it.y1, 0, it.h, it.top, it.side)
      col(shade(it.side, 0.55)); poly(g, quad(pr, it.x0, it.y1, 0, it.x1, it.y1, 0, it.x1, it.y1, 0.2, it.x0, it.y1, 0.2))
      local bays = math.max(1, math.floor((it.x1 - it.x0) / 0.62))
      local rows = it.h >= 2.4 and {1.0, 1.82} or {math.min(1.05, it.h * 0.55)}
      for b = 0, bays - 1 do
        local bx0 = it.x0 + (b + 0.5) * (it.x1 - it.x0) / bays
        if b == 0 and it.h >= 1.3 then
          col(K.woodDark); poly(g, windowQuad(pr, bx0 - 0.17, 0, bx0 + 0.17, 0, 0.04, 0.82, it.y1))
          local du, dv = pr(bx0 + 0.08, it.y1, 0.44); col(K.accent); g.circle("fill", du, dv, 1.6)
        else
          for _, zc in ipairs(rows) do
            glowPoly(g, windowQuad(pr, bx0 - 0.12, 0, bx0 + 0.12, 0, zc - 0.19, zc + 0.19, it.y1), {1, 0.80, 0.50}, 0.92, 0.14)
          end
        end
      end
      local rx0, ry0 = it.x0 + 0.22, it.y0 + 0.22
      boxFaces(g, pr, p, rx0, ry0, rx0 + 0.42, ry0 + 0.36, it.h, it.h + 0.26, mix(it.top, {1, 1, 1}, 0.2), it.side)
    elseif it.k == "c" then
      shadowQuad(g, pr, it.x0, it.y0, it.x1, it.y1, 0.28, 0.2, 0.28)
      boxFaces(g, pr, p, it.x0, it.y0, it.x1, it.y1, 0, it.h, mix(K.wood, {1, 1, 1}, 0.22), K.wood)
      col(K.woodDark); seg(g, pr, it.x0, it.y1, 0.1, it.x1, it.y1, it.h - 0.1); seg(g, pr, it.x1, it.y1, 0.1, it.x0, it.y1, it.h - 0.1)
    elseif it.k == "t" then
      local u0, v0 = pr(it.x + 0.25, it.y + 0.18, 0)
      col({0, 0, 0}, 0.28); g.ellipse("fill", u0, v0, 0.56 * it.s * z, 0.56 * it.s * z * 0.62)
      local u, v = pr(it.x, it.y, 0); tree(g, u, v + 3, z, it.s, math.sin(t * 1.7 + it.x) * 2)
    elseif it.k == "o" then
      local u0, v0 = pr(it.x + 0.2, it.y + 0.14, 0); col({0, 0, 0}, 0.22); g.ellipse("fill", u0, v0, 9, 5.5)
      local u, v = pr(it.x, it.y, it.z + 0.12 * math.sin(t * 2.2 + it.x)); orb(g, u, v, 13, it.c, t + it.x)
    elseif it.k == "h" then
      local hop = 0
      if move == "platformer" or move == "beatEmUp" then hop = 0.5 * math.abs(math.sin(t * 3.2)) end
      local u, v = pr(it.x, it.y, hop); local gu, gv = pr(it.x, it.y, 0)
      local fx = path(move, t + 0.04, 0.1, 0.55, 2.0, 1.25)
      col({0, 0, 0}, 0.34); g.ellipse("fill", gu, gv + 4, 17 / (1 + hop * 0.5), 9 / (1 + hop * 0.5))
      col(K.accent, 0.4); g.setLineWidth(2); g.ellipse("line", gu, gv + 4, 22, 11); g.setLineWidth(1)
      explorer(g, u, v + 5, 0.92, (fx - it.x) >= 0 and 1 or -1)
    end
  end
  if flying then
    local fxm = path(move, t + 0.04, 0.1, 0.55, 2.0, 1.25)
    local fxb = path(move, t - 0.26, 0.1, 0.55, 2.0, 1.25)
    for _, c in ipairs({{ ax, ay, aa, fxm, K.coral, 1.0 }, { bx, by, ba, fxb, K.cyan, 0.72 }}) do
      local u, v = pr(c[1], c[2], c[3]); local gu, gv = pr(c[1] + 0.2, c[2] + 0.14, 0)
      col(K.cyan, 0.32); g.setLineWidth(1.5); g.line(gu, gv + 2, u, v + 2)
      g.push(); g.translate(u, v); g.scale(((c[4] - c[1]) >= 0 and 1 or -1) * c[6], c[6])
      col(shade(c[5], 0.8)); g.polygon("fill", -8, -4, 12, -4, 2, -32, -18, -32); g.polygon("fill", -8, 4, 12, 4, 2, 32, -18, 32)
      col(shade(c[5], 0.65)); g.polygon("fill", -30, -3, -21, -3, -27, -15, -35, -15); g.polygon("fill", -30, 3, -21, 3, -27, 15, -35, 15)
      col(c[5]); g.ellipse("fill", 0, 0, 34, 10)
      col(mix(c[5], {1, 1, 1}, 0.35)); g.ellipse("fill", 26, 0, 10, 7)
      col(K.cyan, 0.95); g.ellipse("fill", 8, 0, 10, 6)
      col({1, 1, 1}, 0.35); g.ellipse("line", 35, 0, 4, 16)
      g.pop()
    end
    g.setLineWidth(1)
  end
end

local CFG = {
  isometric = {
    z = 54, ox = 410, oy = 360, half = 4, d = 0.55, glow = {0.35, 0.62, 0.95},
    tileA = {0.155, 0.225, 0.31}, tileB = {0.19, 0.272, 0.365},
    slabL = {0.14, 0.18, 0.24}, slabR = {0.10, 0.13, 0.18},
    path = {cx = 0.2, cy = 0.3, rx = 1.9, ry = 1.9},
    items = {
      { k = "b", x0 = -3.3, y0 = -3.2, x1 = -1.5, y1 = -1.4, h = 2.0, top = {0.84, 0.46, 0.32}, side = K.cream },
      { k = "b", x0 = 0.8, y0 = -3.1, x1 = 2.2, y1 = -1.7, h = 2.9, top = {0.50, 0.42, 0.78}, side = {0.60, 0.65, 0.74}, antenna = true },
      { k = "b", x0 = -3.4, y0 = 1.2, x1 = -2.0, y1 = 2.6, h = 1.6, top = {0.20, 0.55, 0.58}, side = K.cream },
      { k = "c", x0 = 2.5, y0 = 0.5, x1 = 3.3, y1 = 1.3, h = 0.9 },
      { k = "t", x = 3.4, y = 2.9, s = 0.95 }, { k = "t", x = -3.4, y = 3.1, s = 0.9 },
      { k = "o", x = 0.2, y = 0.3, z = 1.55, c = K.cyan }, { k = "o", x = 3.4, y = -2.0, z = 1.2, c = K.accent },
    },
  },
  dimetric45 = {
    z = 45, ox = 410, oy = 322, half = 4, d = 0.38, glow = {0.95, 0.62, 0.36},
    tileA = {0.20, 0.23, 0.28}, tileB = {0.245, 0.275, 0.33},
    slabL = {0.19, 0.17, 0.17}, slabR = {0.135, 0.12, 0.125},
    path = {cx = 0.2, cy = 0.3, rx = 2.1, ry = 2.1},
    items = {
      { k = "b", x0 = -3.6, y0 = -3.6, x1 = -2.0, y1 = -2.0, h = 1.35, top = {0.86, 0.48, 0.33}, side = {0.86, 0.80, 0.68} },
      { k = "b", x0 = 1.7, y0 = -3.6, x1 = 3.5, y1 = -1.8, h = 1.6, top = {0.30, 0.56, 0.62}, side = {0.84, 0.79, 0.69} },
      { k = "b", x0 = -0.5, y0 = -0.5, x1 = 0.5, y1 = 0.5, h = 2.55, top = {0.96, 0.70, 0.34}, side = {0.62, 0.68, 0.76}, decor = false, hatch = false, lantern = true },
      { k = "c", x0 = -3.5, y0 = 1.4, x1 = -2.6, y1 = 2.3, h = 0.8 },
      { k = "t", x = 2.9, y = 2.1, s = 0.95 }, { k = "t", x = -3.4, y = 0.0, s = 0.9 },
      { k = "o", x = 1.6, y = -1.4, z = 1.4, c = K.cyan }, { k = "o", x = -1.9, y = 1.9, z = 1.2, c = K.accent },
    },
  },
  oblique = {
    z = 48, ox = 410, oy = 482, half = 5, floorMax = 4, d = 0.3, glow = {0.95, 0.62, 0.42},
    tileA = {0.155, 0.215, 0.29}, tileB = {0.195, 0.26, 0.345},
    slabL = {0.10, 0.13, 0.18}, slabR = {0.07, 0.09, 0.13}, facade = true,
    path = {cx = 0.3, cy = 1.0, rx = 1.8, ry = 0.45},
    items = {
      { k = "b", x0 = 3.0, y0 = -3.9, x1 = 4.0, y1 = -2.9, h = 2.75, top = {0.55, 0.42, 0.72}, side = {0.64, 0.61, 0.56}, clock = true, hatch = false },
      { k = "c", x0 = -4.4, y0 = -3.0, x1 = -3.4, y1 = -2.0, h = 1.05 },
      { k = "b", x0 = 1.4, y0 = -0.8, x1 = 3.0, y1 = 0.1, h = 0.75, top = {0.86, 0.56, 0.33}, side = K.wood, decor = false, hatch = false },
      { k = "b", x0 = -4.0, y0 = -0.7, x1 = -3.75, y1 = -0.45, h = 2.2, top = {0.95, 0.8, 0.5}, side = K.stone, decor = false, hatch = false, lantern = true },
      { k = "t", x = 3.6, y = 1.4, s = 0.85 },
      { k = "s", x = -1.9, y = 1.25 }, { k = "o", x = 2.3, y = 1.6, z = 1.55, c = K.cyan },
    },
  },
}

local function drawAxial(g, p, t, move, cfg)
  local z, pr = cfg.z, proj(p, cfg.ox, cfg.oy, cfg.z)
  backdrop(g, cfg.glow)
  local h = cfg.half
  local e = cfg.floorMax or h
  col(cfg.slabL); poly(g, quad(pr, e, -h, -cfg.d, e, e, -cfg.d, e, e, 0, e, -h, 0))
  col(cfg.slabR); poly(g, quad(pr, -h, e, -cfg.d, e, e, -cfg.d, e, e, 0, -h, e, 0))
  if cfg.facade then
    -- Fachada plana al fondo (y = -h) con arcos de medio punto: curvas sin deformar en caballera.
    local fx0, fy, fh = -h, -h, 3.2
    col({0.11, 0.15, 0.22}); poly(g, quad(pr, fx0, fy, 0, -fx0, fy, 0, -fx0, fy, fh, fx0, fy, fh))
    col({0.17, 0.23, 0.32}); poly(g, quad(pr, fx0, fy, fh - 0.28, -fx0, fy, fh - 0.28, -fx0, fy, fh, fx0, fy, fh))
    for i = 0, 8 do
      col({0.18, 0.24, 0.33}, 0.5); seg(g, pr, fx0 + i * 1.25, fy, 0, fx0 + i * 1.25, fy, fh - 0.28)
    end
    for i = 0, 4 do
      local ax = fx0 + 1.6 + i * 1.8
      local au, av = pr(ax, fy, 0.22) -- base del arco
      local _, asv = pr(ax, fy, 1.45) -- arranque del semicírculo
      local r = 0.55 * z
      col({0.24, 0.30, 0.40}); g.rectangle("fill", au - r - 6, asv, (r + 6) * 2, av - asv); g.circle("fill", au, asv, r + 6)
      col({1, 0.68, 0.38}, 0.2); g.rectangle("fill", au - r - 12, asv, (r + 12) * 2, av - asv + 4); g.circle("fill", au, asv, r + 12)
      col({1, 0.72, 0.42}, 0.88); g.rectangle("fill", au - r, asv, r * 2, av - asv); g.circle("fill", au, asv, r)
      col({1, 0.86, 0.62}, 0.35); g.rectangle("fill", au - r * 0.45, asv - r * 0.8, r * 0.5, av - asv + r * 0.8, r * 0.25, r * 0.25)
      local lu, lv = pr(ax, fy, fh - 0.42)
      col(K.accent, 0.18); g.circle("fill", lu, lv, 13); col(K.accent); g.circle("fill", lu, lv, 4.5)
    end
  end
  for cy = -h, e - 1 do for cx = -h, e - 1 do
    col(((cx + cy) % 2 == 0) and cfg.tileA or cfg.tileB)
    poly(g, quad(pr, cx, cy, 0, cx + 1, cy, 0, cx + 1, cy + 1, 0, cx, cy + 1, 0))
  end end
  col(K.line, 0.45); g.setLineWidth(1)
  for i = -h, e do seg(g, pr, i, -h, 0, i, e, 0); seg(g, pr, -h, i, 0, e, i, 0) end
  col(K.edge, 0.6); g.setLineWidth(1.5); g.polygon("line", quad(pr, -h, -h, 0, e, -h, 0, e, e, 0, -h, e, 0)); g.setLineWidth(1)
  local items = {}
  for _, it in ipairs(cfg.items) do items[#items + 1] = it end
  local P = cfg.path
  local px, py = path(move, t, P.cx, P.cy, P.rx, P.ry)
  local fx = path(move, t + 0.04, P.cx, P.cy, P.rx, P.ry)
  items[#items + 1] = { k = "h", x = px, y = py, dp = p.id == "oblique" and py or (px + py) }
  local function depth(it)
    if it.dp then return it.dp end
    if it.k == "b" or it.k == "c" then
      if p.id == "oblique" then return it.y1 end
      return (it.x0 + it.x1 + it.y0 + it.y1) / 2
    end
    return it.x + it.y
  end
  for i, it in ipairs(items) do it._i = i; it._d = depth(it) end
  table.sort(items, function(a, b) return a._d == b._d and a._i < b._i or a._d < b._d end)
  local prop = p.id ~= "topdown" and p.id ~= "aerial"
  for _, it in ipairs(items) do
    if it.k == "b" then
      shadowQuad(g, pr, it.x0, it.y0, it.x1, it.y1, 0.34, 0.26, 0.24)
      boxFaces(g, pr, p, it.x0, it.y0, it.x1, it.y1, 0, it.h, it.top, it.side or K.cream)
      if it.decor ~= false then
        local bays = math.max(1, math.floor((it.x1 - it.x0) / 0.62))
        local rows = it.h >= 2.3 and {0.95, 1.75} or {math.min(1.05, it.h * 0.56)}
        for b = 0, bays - 1 do
          local xx = it.x0 + (b + 0.5) * (it.x1 - it.x0) / bays
          for _, zc in ipairs(rows) do
            glowPoly(g, windowQuad(pr, xx - 0.12, 0, xx + 0.12, 0, zc - 0.19, zc + 0.19, it.y1), {1, 0.80, 0.50}, 0.92, 0.12)
          end
        end
        if p.id ~= "oblique" then
          local bays2 = math.max(1, math.floor((it.y1 - it.y0) / 0.62))
          for b = 0, bays2 - 1 do
            local yy = it.y0 + (b + 0.5) * (it.y1 - it.y0) / bays2
            for _, zc in ipairs(rows) do
              glowPoly(g, quad(pr, it.x1, yy - 0.12, zc - 0.19, it.x1, yy + 0.12, zc - 0.19, it.x1, yy + 0.12, zc + 0.19, it.x1, yy - 0.12, zc + 0.19), {1, 0.80, 0.50}, 0.85, 0.10)
            end
          end
        end
        boxFaces(g, pr, p, it.x0 + 0.2, it.y0 + 0.2, it.x0 + 0.58, it.y0 + 0.52, it.h, it.h + 0.24, mix(it.top, {1, 1, 1}, 0.2), it.side or K.cream)
      end
      if it.clock then
        local cu, cv = pr((it.x0 + it.x1) / 2, it.y1, it.h - 0.62); local r = 0.34 * z
        col(shade(it.side, 0.35)); g.circle("fill", cu, cv, r + 3)
        col({0.96, 0.92, 0.82}); g.circle("fill", cu, cv, r)
        col({0.16, 0.18, 0.24}); g.setLineWidth(2); g.line(cu, cv, cu, cv - r * 0.62); g.line(cu, cv, cu + r * 0.45, cv + r * 0.18); g.setLineWidth(1)
      end
      if it.antenna then
        local cu, cv = pr((it.x0 + it.x1) / 2, (it.y0 + it.y1) / 2, it.h)
        col(K.stone); g.setLineWidth(2); g.line(cu, cv, cu, cv - 26)
        local pu = 0.5 + 0.5 * math.sin(t * 4)
        col(K.coral, 0.2 + 0.2 * pu); g.circle("fill", cu, cv - 28, 8 + pu * 3); col(K.coral); g.circle("fill", cu, cv - 28, 3.5); g.setLineWidth(1)
      end
      if it.lantern then
        local lu, lv = pr((it.x0 + it.x1) / 2, (it.y0 + it.y1) / 2, it.h + 0.42 + 0.08 * math.sin(t * 2))
        orb(g, lu, lv, 12, K.accent, t)
      end
    elseif it.k == "c" then
      shadowQuad(g, pr, it.x0, it.y0, it.x1, it.y1, 0.28, 0.2, 0.28)
      boxFaces(g, pr, p, it.x0, it.y0, it.x1, it.y1, 0, it.h, mix(K.wood, {1, 1, 1}, 0.22), K.wood)
      col(K.woodDark, 0.85); seg(g, pr, it.x0, it.y1, 0.1, it.x1, it.y1, it.h - 0.1); seg(g, pr, it.x1, it.y1, 0.1, it.x0, it.y1, it.h - 0.1)
    elseif it.k == "t" then
      local u0, v0 = pr(it.x + 0.25, it.y + 0.18, 0); local rr = 0.56 * it.s * z * (p.id == "oblique" and 0.55 or 1)
      col({0, 0, 0}, 0.28); g.ellipse("fill", u0, v0, rr, rr * (p.id == "oblique" and 0.4 or 0.5))
      local u, v = pr(it.x, it.y, 0); tree(g, u, v + 3, z, it.s, math.sin(t * 1.7 + it.x) * 2)
    elseif it.k == "o" then
      local u0, v0 = pr(it.x + 0.2, it.y + 0.14, 0); col({0, 0, 0}, 0.22); g.ellipse("fill", u0, v0, 9, 4.5)
      local u, v = pr(it.x, it.y, it.z + 0.12 * math.sin(t * 2.2 + it.x)); orb(g, u, v, 13, it.c, t + it.x)
    elseif it.k == "s" then
      local bob = 3 * math.sin(t * 2.6 + 0.5)
      local u, v = pr(it.x, it.y, 0); local rr = 21
      col({0, 0, 0}, 0.28); g.ellipse("fill", u, v + 2, 24, 8)
      col(shade(K.leaf, 0.72)); g.ellipse("fill", u, v - rr * 0.35 + bob, rr * 1.18, rr * 0.86)
      col(K.leaf); g.ellipse("fill", u - 2, v - rr * 0.52 + bob, rr * 0.95, rr * 0.68)
      col(mix(K.leaf, {1, 1, 1}, 0.4)); g.ellipse("fill", u - rr * 0.36, v - rr * 0.82 + bob, rr * 0.25, rr * 0.16)
      col({0.08, 0.12, 0.1}); g.circle("fill", u - 7, v - rr * 0.34 + bob, 2.4); g.circle("fill", u + 7, v - rr * 0.34 + bob, 2.4)
    elseif it.k == "h" then
      local u, v = pr(it.x, it.y, 0)
      col({0, 0, 0}, 0.32); g.ellipse("fill", u + 3, v + 4, 0.42 * z, 0.22 * z)
      col(K.accent, 0.42); g.setLineWidth(2); g.ellipse("line", u, v + 3, 0.5 * z, 0.26 * z); g.setLineWidth(1)
      explorer(g, u, v + 4, cfg.heroScale or 0.9, (fx - it.x) >= 0 and 1 or -1)
    end
  end
end

local function wrapLines(font, text, width)
  local _, lines = font:getWrap(text, width)
  return lines
end

local function drawLines(g, lines, x, y, lh)
  for i, line in ipairs(lines) do g.print(line, x, y + (i - 1) * lh) end
end

local function drawWrapped(g, font, text, x, y, width, lh)
  local lines = wrapLines(font, text, width)
  drawLines(g, lines, x, y, lh)
  return y + #lines * lh
end

local function arrow(g, x1, y1, x2, y2, c)
  col(c); g.setLineWidth(2.2); g.line(x1, y1, x2, y2)
  local a = math.atan2(y2 - y1, x2 - x1)
  g.polygon("fill", x2, y2, x2 + math.cos(a + 2.6) * 6, y2 + math.sin(a + 2.6) * 6, x2 + math.cos(a - 2.6) * 6, y2 + math.sin(a - 2.6) * 6)
  g.setLineWidth(1)
end

local function section(g, font, title, x, y)
  g.setFont(font); col({0.45, 0.72, 0.82}); g.print(title, x, y)
  return y + 18
end

local function featureLabel(p)
  if p.id == "isometric" then return "3 ejes iguales · 120°" end
  if p.id == "dimetric45" then return "Dimétrica · Z x1,15" end
  if p.id == "oblique" then return "Cara frontal 1:1" end
  if p.id == "top" then return "Plano de suelo 1:1" end
  if p.id == "side" then return "Corte lateral + parallax" end
  if p.id == "aerial" then return "Caso especial de Top-Down" end
  return "Suelo Y x0,62 · pivote"
end

function Lab:profile() return VP.profiles[VP.order[self.index]] end

function Lab:select(i)
  local n = #VP.order
  self.index = ((i - 1) % n) + 1
  local p = self:profile()
  if not p.movementSet[self.movement] then self.movement = p.defaultMovement end
  self.time = self.freeze
end

function Lab:cycleMovement(dir)
  local p = self:profile()
  local list = p.movements
  local at = 1
  for i, id in ipairs(list) do if id == self.movement then at = i end end
  self.movement = list[((at - 1 + dir) % #list) + 1]
  self.time = self.freeze
end

function Lab:keypressed(key)
  if key == "escape" then love.event.quit()
  elseif key == "right" or key == "d" or key == "tab" then self:select(self.index + 1)
  elseif key == "left" or key == "a" then self:select(self.index - 1)
  elseif key:match("^[1-7]$") then self:select(tonumber(key))
  elseif key == "up" or key == "w" then self:cycleMovement(-1)
  elseif key == "down" or key == "s" or key == "m" then self:cycleMovement(1)
  elseif key == "f1" or key == "h" then self.showHud = not self.showHud
  elseif key == "space" or key == "p" then self.paused = not self.paused
  elseif key == "r" then
    self.time, self.paused = self.freeze, false
    self.movement = self:profile().defaultMovement
  elseif key == "f12" and not self.opts.screenshot then
    Screenshot.capture("view_lab_" .. self:profile().id .. ".png")
  end
end

function Lab:drawGizmo(g, p, x, y, w, h)
  col({0.04, 0.06, 0.095}); g.rectangle("fill", x, y, w, h, 10, 10)
  col(K.edge, 0.85); g.setLineWidth(1); g.rectangle("line", x, y, w, h, 10, 10)
  local ox, oy, s = x + w * 0.48, y + h * 0.62, 26
  local axes = { { p.axes.x, K.accent, "X" }, { p.axes.y, K.cyan, "Y" }, { p.axes.z, K.violet, "Z" } }
  for _, a in ipairs(axes) do
    local vec, c, name = a[1], a[2], a[3]
    local len = math.sqrt(vec[1] * vec[1] + vec[2] * vec[2])
    if len > 1e-6 then
      local dx, dy = vec[1] * s, vec[2] * s
      arrow(g, ox, oy, ox + dx, oy + dy, c)
      g.setFont(self.fonts.chip); col(c)
      local tx, ty = ox + dx + (dx >= 0 and 5 or -13), oy + dy + (dy > 0 and -4 or (dy < 0 and -16 or -6))
      if len < 0.1 then tx, ty = ox + (dx >= 0 and 5 or -13), oy - 14 end
      g.print(name, math.max(x + 4, math.min(x + w - 14, tx)), math.max(y + 3, math.min(y + h - 16, ty)))
    end
  end
  col(K.ink, 0.8); g.circle("fill", ox, oy, 2.2)
end

function Lab:drawGuide(g, move, x, y)
  local w, h = 88, 88
  col({0.025, 0.04, 0.065}, 0.86); g.rectangle("fill", x, y, w, h, 12, 12)
  col(K.edge, 0.85); g.setLineWidth(1); g.rectangle("line", x, y, w, h, 12, 12)
  local cx, cy = x + w / 2, y + h / 2
  local A = K.accent
  if move == "4way" or move == "beatEmUp" then
    arrow(g, cx, cy, cx + 24, cy, A); arrow(g, cx, cy, cx - 24, cy, A)
    arrow(g, cx, cy, cx, cy - 24, move == "beatEmUp" and K.cyan or A); arrow(g, cx, cy, cx, cy + 24, K.cyan)
  elseif move == "8way" then
    for i = 0, 7 do
      local a = i * math.pi / 4
      local r = (i % 2 == 0) and 25 or 19
      arrow(g, cx, cy, cx + math.cos(a) * r, cy + math.sin(a) * r, (i % 2 == 0) and A or K.cyan)
    end
  elseif move == "diagonal45" then
    for i = 0, 3 do
      local a = math.pi / 4 + i * math.pi / 2
      arrow(g, cx, cy, cx + math.cos(a) * 22, cy + math.sin(a) * 22, A)
    end
  elseif move == "free" then
    col(K.cyan, 0.9); g.setLineWidth(2); g.circle("line", cx, cy, 22); g.setLineWidth(1)
    for i = 0, 7 do
      local a = i * math.pi / 4
      col(K.accent); g.circle("fill", cx + math.cos(a) * 22, cy + math.sin(a) * 22, 2.6)
    end
    col(K.accent); g.circle("fill", cx, cy, 3.5)
  elseif move == "platformer" then
    arrow(g, cx, cy + 8, cx + 26, cy + 8, A); arrow(g, cx, cy + 8, cx - 26, cy + 8, A)
    col(K.cyan, 0.9); g.setLineWidth(2); g.arc("line", "open", cx, cy + 8, 18, math.pi * 1.18, math.pi * 1.82); g.setLineWidth(1)
    arrow(g, cx, cy + 8, cx + 6, cy - 16, K.cyan)
  elseif move == "aerial" then
    col(K.cyan, 0.9); g.setLineWidth(2); g.circle("line", cx, cy, 21); g.setLineWidth(1)
    arrow(g, cx, cy, cx + 25, cy, A); arrow(g, cx, cy, cx - 25, cy, A)
    arrow(g, cx, cy, cx, cy - 25, K.cyan); arrow(g, cx, cy, cx, cy + 25, K.cyan)
  end
  g.setFont(self.fonts.chip); col(K.muted)
  local m = VP.movements[move]
  g.printf(m.short, x + 4, y + h - 17, w - 8, "center")
end

function Lab.new(opts)
  opts = opts or {}
  if opts.size then love.window.setMode(opts.size[1], opts.size[2], { resizable = true }) end
  local id = VP.resolve(opts.profile) or "topdown"
  local idx = 1
  for i, pid in ipairs(VP.order) do if pid == id then idx = i end end
  local prof = VP.profiles[id]
  local movement = opts.profileMovement
  if movement and not prof.movementSet[movement] then movement = nil end
  local freeze = (opts.simTime and opts.simTime > 0) and opts.simTime or 1.05
  local self = setmetatable({
    opts = opts, index = idx, movement = movement or prof.defaultMovement, time = freeze, freeze = freeze,
    frames = 0, paused = false, showHud = opts.hud ~= false, scene = love.graphics.newCanvas(VW, VH),
  }, Lab)
  self.fonts = {
    title = love.graphics.newFont(19), name = love.graphics.newFont(27), section = love.graphics.newFont(11),
    body = love.graphics.newFont(13), small = love.graphics.newFont(12), chip = love.graphics.newFont(11),
  }
  if not opts.screenshot then love.window.setTitle("EVOL Engine - Laboratorio de vistas 2D") end
  return self
end

function Lab:update(dt)
  if not self.opts.screenshot and not self.paused then self.time = self.time + math.min(dt, 0.05) end
end

function Lab:resize() end

function Lab:drawScene(g)
  local p, t, m = self:profile(), self.time, self.movement
  if p.id == "top" then drawTop(g, p, t, m)
  elseif p.id == "side" then drawSide(g, p, t, m)
  elseif p.id == "topdown" then drawTown(g, p, t, m, false)
  elseif p.id == "aerial" then drawTown(g, p, t, m, true)
  else drawAxial(g, p, t, m, CFG[p.id]) end
end

function Lab:drawOverlay(g, p)
  self:drawGuide(g, self.movement, 40, 96)
  local label = featureLabel(p)
  local fw = self.fonts.small:getWidth(label) + 20
  col({0.025, 0.04, 0.065}, 0.86); g.rectangle("fill", 24 + VW - 14 - fw, 92, fw, 26, 13, 13)
  col(K.cyan, 0.55); g.setLineWidth(1); g.rectangle("line", 24 + VW - 14 - fw, 92, fw, 26, 13, 13)
  g.setFont(self.fonts.small); col(K.cyan); g.print(label, 24 + VW - 14 - fw + 10, 97)
end

function Lab:drawPanel(g, p)
  local x, y, w, h = 860, 80, 396, 600
  col(K.panel); g.rectangle("fill", x, y, w, h, 14, 14)
  col(K.edge, 0.9); g.setLineWidth(1.2); g.rectangle("line", x, y, w, h, 14, 14); g.setLineWidth(1)
  local px, py, pw = x + 20, y + 18, w - 40
  local fam = string.upper(VP.families[p.family].name)
  g.setFont(self.fonts.section)
  local fw = self.fonts.section:getWidth(fam) + 18
  col(K.accent, 0.14); g.rectangle("fill", px, py, fw, 20, 10, 10)
  col(K.accent); g.print(fam, px + 9, py + 4)
  g.setFont(self.fonts.name); col(K.ink); g.print(p.name, px, py + 25)
  g.setFont(self.fonts.body); col(K.muted)
  local ty = drawWrapped(g, self.fonts.body, p.tagline, px, py + 62, pw, 17) + 4
  col(K.edge, 0.7); g.setLineWidth(1); g.line(px, ty, px + pw, ty); ty = ty + 10
  ty = section(g, self.fonts.section, "PROYECCIÓN", px, ty)
  local top = ty
  self:drawGizmo(g, p, x + w - 20 - 102, top - 2, 102, 74)
  col(K.ink); ty = drawWrapped(g, self.fonts.body, p.projection, px, top, pw - 112, 17)
  ty = math.max(ty, top + 76) + 4
  ty = section(g, self.fonts.section, "MOVIMIENTOS COMPATIBLES", px, ty)
  local cx, pillH = px, 21
  for _, mid in ipairs(p.movements) do
    local text = VP.movements[mid].short
    local tw = self.fonts.chip:getWidth(text) + 16
    if cx + tw > px + pw then cx = px; ty = ty + pillH + 5 end
    local active = mid == self.movement
    if active then col(K.accent) else col(K.edge, 0.45) end
    g.rectangle("fill", cx, ty, tw, pillH, 10, 10)
    g.setFont(self.fonts.chip)
    if active then col({0.06, 0.07, 0.10}) else col(K.ink, 0.88) end
    g.print(text, cx + 8, ty + 4)
    cx = cx + tw + 5
  end
  ty = ty + pillH + 6
  local m = VP.movements[self.movement]
  g.setFont(self.fonts.small); col(K.accent)
  ty = drawWrapped(g, self.fonts.small, "Activo: " .. m.name .. " — " .. m.description, px, ty, pw, 16) + 6
  ty = section(g, self.fonts.section, "CARACTERÍSTICAS DEL PERFIL", px, ty)
  local feats = p.features
  for i, fid in ipairs(VP.featureOrder) do
    local cc, rr = (i - 1) % 2, math.floor((i - 1) / 2)
    local fx, fy = px + cc * (pw / 2), ty + rr * 19
    if feats[fid] then col(K.accent); g.circle("fill", fx + 4, fy + 7, 3) else col(K.edge, 0.95); g.circle("fill", fx + 4, fy + 7, 2.4) end
    g.setFont(self.fonts.small); if feats[fid] then col(K.ink) else col(K.muted) end
    g.print(VP.featureNames[fid], fx + 13, fy)
  end
  ty = ty + 4 * 19 + 6
  ty = section(g, self.fonts.section, "CLAVES DEL PERFIL", px, ty)
  local limit = y + h - 14
  for _, note in ipairs(p.notes) do
    local lines = wrapLines(self.fonts.small, note, pw - 14)
    if ty + #lines * 16 > limit then break end
    col(K.accent); g.circle("fill", px + 4, ty + 7, 2.5)
    g.setFont(self.fonts.small); col(K.muted); drawLines(g, lines, px + 14, ty, 16)
    ty = ty + #lines * 16 + 5
  end
end

function Lab:draw()
  local g = love.graphics
  local w, h = g.getDimensions()
  local scale = math.min(w / W, h / H)
  local ox, oy = (w - W * scale) / 2, (h - H * scale) / 2
  local p = self:profile()
  g.push("all")
  g.setCanvas(self.scene); g.origin(); g.clear(K.bg[1], K.bg[2], K.bg[3], 1)
  local ok, err = xpcall(function() self:drawScene(g) end, debug.traceback)
  if not ok then
    print("SCENE_ERROR " .. tostring(err)); io.stdout:flush()
    love.event.quit(1); g.pop(); return
  end
  g.setCanvas(); g.pop()
  g.clear(0.025, 0.036, 0.058)
  g.push(); g.translate(ox, oy); g.scale(scale)
  col({0.03, 0.045, 0.07}); g.rectangle("fill", 0, 0, W, H)
  col({0.35, 0.62, 0.95}, 0.05); g.circle("fill", 1100, 40, 420)
  col({0.95, 0.62, 0.36}, 0.045); g.circle("fill", 80, 680, 340)
  g.setFont(self.fonts.title); col(K.ink); g.print("EVOL Engine  ·  Laboratorio de vistas 2D", 24, 15)
  g.setFont(self.fonts.small); col(K.muted)
  g.print(string.format("Perfil %d/%d  ·  %s  ·  %s", self.index, #VP.order, p.name, VP.families[p.family].name), 24, 43)
  local m = VP.movements[self.movement]
  g.setFont(self.fonts.body); col(K.accent)
  g.printf(string.format("Movimiento: %s (%s)", m.short, m.name), 0, 21, W - 24, "right")
  col(K.panel); g.rectangle("fill", 18, 74, VW + 12, VH + 12, 12, 12)
  col(K.edge, 0.9); g.setLineWidth(1.5); g.rectangle("line", 18, 74, VW + 12, VH + 12, 12, 12); g.setLineWidth(1)
  col({1, 1, 1}, 1); g.draw(self.scene, 24, 80)
  if self.showHud then self:drawOverlay(g, p) end
  self:drawPanel(g, p)
  g.setFont(self.fonts.small); col(K.muted)
  g.print("Izq/Der  perfil   ·   Arriba/Abajo  movimiento   ·   H  HUD   ·   Espacio  pausa   ·   R  reiniciar   ·   F12  captura   ·   Esc  salir", 24, 695)
  g.pop()
  self.frames = self.frames + 1
  if self.opts.screenshot and self.frames == self.opts.frames then
    Screenshot.capture(self.opts.screenshot, function(ok) love.event.quit(ok and 0 or 1) end)
  end
end

function Lab:release()
  if self.scene and not self._released then self.scene:release(); self._released = true end
end

return Lab
