-- piel_muro.lua ================================================
-- PIEL DEL MURO — 10 recetas, RNG propio, tiles en escala de grises
-- para teñir con love.graphics.setColor(). Sin dependencias.
--
-- API:
--   piel_muro.generar(semilla, T, opts) --> {tiles={}, receta=n, semilla=s}
--   piel_muro.tiles(semilla, T, opts)   --> {} de Image (atajo)
--   piel_muro.nombre(receta)            --> string
--   opts = { receta = n (fuerza), fase = n (para la ruleta) }
-- ==============================================================
local piel_muro = {}

-- ================= DIALES =================
local MURAL_TILES        = 4      -- nº de tiles distintos por piel
local MURAL_NEGRO        = 0.45   -- 0..1: más = más agujeros negros
local MURAL_BASE_MIN     = 0.06   -- gris mínimo del fondo (recetas 1-5)
local MURAL_BASE_MAX     = 0.24   -- gris máximo del fondo (recetas 1-5)
local MURAL_EROSION      = true   -- piedras al borde + agujeros
local MURAL_CORPUSCULOS  = true   -- motas sueltas al final
local UMB_PIEL_VET = 31    -- fase desde la que pueden salir veteranas (7-10)
local PIEL_VET_PROB = 0.6    -- prob. de veterana cuando toca
local PIEL_RECETA_AZAR   = true   -- false: siempre PIEL_RECETA_FIJA
local PIEL_RECETA_FIJA   = 1
-- ==========================================

MURAL_TILES = math.max(1, MURAL_TILES)
MURAL_NEGRO = math.max(0, math.min(1, MURAL_NEGRO))

local N_RECETAS = 10
piel_muro.N_RECETAS = N_RECETAS

local NOMBRES = {
  "PIEDRAS", "CUADRADOS", "PUNTOS", "CIRCULOS", "MIXTO",
  "CORPUSCULOS", "ARANAS", "NERVIOS", "CUADRADOS VET", "NEURONAS",
}
function piel_muro.nombre(r) return NOMBRES[r] or "?" end

-- ================= RNG LOCAL =================
local rng_state = 1
local function rng_seed(n) rng_state = (math.floor(n) % 2147483646) + 1 end
local function rng()
  rng_state = (rng_state * 16807) % 2147483647
  return (rng_state - 1) / 2147483646
end
local function rng_int(a, b)
  if b < a then return a end
  return a + math.floor(rng() * (b - a + 1))
end
local function rng_range(a, b) return a + rng() * (b - a) end
local function clamp01(v)
  if v < 0 then return 0 elseif v > 1 then return 1 end
  return v
end

-- ================= PIXELES =================
local function px_set(data, T, x, y, g, a)
  if x < 0 or y < 0 or x >= T or y >= T then return end
  g = clamp01(g)
  data:setPixel(x, y, g, g, g, a or 1)
end

local function px_rect(data, T, x, y, w, h, g, a)
  if w <= 0 or h <= 0 then return end
  for yy = y, y + h - 1 do
    for xx = x, x + w - 1 do px_set(data, T, xx, yy, g, a) end
  end
end

local function px_circle_fill(data, T, cx, cy, r, g, a)
  if r <= 0 then px_set(data, T, cx, cy, g, a) return end
  for y = cy - r, cy + r do
    for x = cx - r, cx + r do
      local dx, dy = x - cx, y - cy
      if dx*dx + dy*dy <= r*r then px_set(data, T, x, y, g, a) end
    end
  end
end

local function px_circle_edge(data, T, cx, cy, r, g, a)
  if r <= 0 then px_set(data, T, cx, cy, g, a) return end
  local outer, inner = r*r, (r-1)*(r-1)
  for y = cy - r, cy + r do
    for x = cx - r, cx + r do
      local dx, dy = x - cx, y - cy
      local d2 = dx*dx + dy*dy
      if d2 <= outer and d2 >= inner then px_set(data, T, x, y, g, a) end
    end
  end
end

local function px_line(data, T, x0, y0, x1, y1, g, a)
  x0, y0 = math.floor(x0), math.floor(y0)
  x1, y1 = math.floor(x1), math.floor(y1)
  local dx, dy = math.abs(x1-x0), -math.abs(y1-y0)
  local sx = (x0 < x1) and 1 or -1
  local sy = (y0 < y1) and 1 or -1
  local err, guard = dx + dy, 0
  while true do
    px_set(data, T, x0, y0, g, a)
    if x0 == x1 and y0 == y1 then break end
    guard = guard + 1
    if guard > 500 then break end
    local e2 = 2 * err
    if e2 >= dy then err = err + dy; x0 = x0 + sx end
    if e2 <= dx then err = err + dx; y0 = y0 + sy end
  end
end

local FRACS_BORDE = {0.1, 0.3, 0.5, 0.7, 0.9}
local function punto_borde(T)
  local lado = rng_int(1, 4)
  local p = math.floor(FRACS_BORDE[rng_int(1, #FRACS_BORDE)] * (T-1))
  if lado == 1 then return p, 0 end
  if lado == 2 then return p, T-1 end
  if lado == 3 then return 0, p end
  return T-1, p
end

-- ================= RECETAS 1-6 (clásicas) =================
local function receta_piedras(data, T, cfg)
  for _ = 1, cfg.manchas do
    local g = clamp01(cfg.media + rng_range(-0.05, 0.25))
    local w, h = rng_int(3, 6), rng_int(2, 4)
    local x = rng_int(0, math.max(0, T-w))
    local y = rng_int(0, math.max(0, T-h))
    px_rect(data, T, x, y, w, h, g, 1)
    px_rect(data, T, x, y, math.max(1, w-1), 1, clamp01(g+0.18), 1)
    px_rect(data, T, x, y+h-1, w, 1, clamp01(g-0.16), 1)
  end
  for _ = 1, cfg.puntos_claros do
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), cfg.luz, 1)
  end
  for _ = 1, cfg.puntos_oscuros do
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), cfg.sombra, 1)
  end
end

local function receta_cuadrados(data, T, cfg)
  for yy = 0, T-1, cfg.paso do
    for xx = 0, T-1, cfg.paso do
      local maxw = math.min(cfg.paso, T-xx)
      local maxh = math.min(cfg.paso, T-yy)
      local w = rng_int(cfg.min_size, math.max(cfg.min_size, math.min(maxw, cfg.max_size)))
      local h = rng_int(cfg.min_size, math.max(cfg.min_size, math.min(maxh, cfg.max_size)))
      local g = clamp01(cfg.media + rng_range(-0.12, 0.22))
      px_rect(data, T, xx, yy, w, h, g, 1)
      if rng() < 0.65 then px_rect(data, T, xx, yy, w, 1, clamp01(g+0.16), 1) end
      if rng() < 0.65 then px_rect(data, T, xx, yy+h-1, w, 1, clamp01(g-0.14), 1) end
    end
  end
  for _ = 1, cfg.puntos do
    local g = (rng() < 0.5) and cfg.sombra or cfg.luz
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local function receta_puntos(data, T, cfg)
  for _ = 1, cfg.gordos do
    local g = clamp01(cfg.media + rng_range(-0.05, 0.45))
    local s = rng_int(2, 3)
    local x = rng_int(0, math.max(0, T-s))
    local y = rng_int(0, math.max(0, T-s))
    px_rect(data, T, x, y, s, s, g, 1)
    if rng() < 0.5 then px_set(data, T, x, y, clamp01(g+0.2), 1) end
  end
  for _ = 1, cfg.medianos do
    local g = clamp01(cfg.media + rng_range(-0.1, 0.3))
    local s = (rng() < 0.5) and 1 or 2
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)), s, s, g, 1)
  end
  for _ = 1, cfg.finos do
    local g = (rng() < 0.55) and cfg.sombra or cfg.luz
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local function receta_circulos(data, T, cfg)
  for _ = 1, cfg.circulos do
    local r = rng_int(2, cfg.max_radio)
    local cx, cy = rng_int(0,T-1), rng_int(0,T-1)
    local g = clamp01(cfg.media + rng_range(-0.05, 0.35))
    if rng() < 0.5 then
      px_circle_fill(data, T, cx, cy, r, g, 1)
      px_circle_edge(data, T, cx, cy, r, clamp01(g-0.18), 1)
      px_set(data, T, cx-math.floor(r/2), cy-math.floor(r/2), clamp01(g+0.22), 1)
    else
      px_circle_edge(data, T, cx, cy, r, g, 1)
      px_set(data, T, cx, cy, clamp01(g+0.12), 1)
    end
  end
  for _ = 1, cfg.puntos do
    local g = (rng() < 0.5) and cfg.sombra or cfg.luz
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local function receta_mixto(data, T, cfg)
  for _ = 1, cfg.manchas do
    local g = clamp01(cfg.media + rng_range(-0.08, 0.25))
    local w, h = rng_int(3, 5), rng_int(2, 4)
    local x = rng_int(0, math.max(0, T-w))
    local y = rng_int(0, math.max(0, T-h))
    px_rect(data, T, x, y, w, h, g, 1)
    px_rect(data, T, x, y, math.max(1, w-1), 1, clamp01(g+0.14), 1)
  end
  for _ = 1, cfg.cuadrados do
    local g = clamp01(cfg.media + rng_range(-0.12, 0.25))
    local s = rng_int(2, 4)
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)), s, s, g, 1)
  end
  for _ = 1, cfg.circulos do
    local r = rng_int(1, cfg.max_radio)
    local cx, cy = rng_int(0,T-1), rng_int(0,T-1)
    local g = clamp01(cfg.media + rng_range(-0.05, 0.3))
    if rng() < 0.5 then px_circle_fill(data, T, cx, cy, r, g, 1)
    else px_circle_edge(data, T, cx, cy, r, g, 1) end
  end
  for _ = 1, cfg.gordos do
    local g = clamp01(cfg.media + rng_range(-0.05, 0.4))
    local s = rng_int(1, 2)
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)), s, s, g, 1)
  end
end

local function receta_corpusculos(data, T, cfg)
  for _ = 1, cfg.piedras do
    local r = rng_int(2, cfg.max_radio)
    local cx, cy = rng_int(0,T-1), rng_int(0,T-1)
    local g = clamp01(cfg.media + rng_range(-0.05, 0.35))
    px_circle_fill(data, T, cx, cy, r, g, 1)
    px_circle_edge(data, T, cx, cy, r, clamp01(g-0.25), 1)
    px_set(data, T, cx-math.floor(r/2), cy-math.floor(r/2), clamp01(g+0.2), 1)
  end
  for _ = 1, cfg.piedras_borde do
    local side = rng_int(1, 4)
    local r = rng_int(1, math.max(2, cfg.max_radio-1))
    local g = clamp01(cfg.media + rng_range(-0.05, 0.3))
    local cx, cy
    if side == 1 then cx, cy = rng_int(0,T-1), rng_int(-2,1)
    elseif side == 2 then cx, cy = rng_int(0,T-1), rng_int(T-2,T+1)
    elseif side == 3 then cx, cy = rng_int(-2,1), rng_int(0,T-1)
    else cx, cy = rng_int(T-2,T+1), rng_int(0,T-1) end
    px_circle_fill(data, T, cx, cy, r, g, 1)
    px_circle_edge(data, T, cx, cy, r, clamp01(g-0.22), 1)
  end
  for _ = 1, cfg.puntos do
    local g = (rng() < 0.5) and cfg.sombra or cfg.luz
    local s = (rng() < 0.7) and 1 or 2
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)), s, s, g, 1)
  end
end

-- ================= RECETAS 7-10 (veteranas) =================
local function dibujar_arana(data, T, cx, cy)
  local g = 0.7 + rng() * 0.25
  local r = rng_int(1, 2)
  local np = rng_int(6, 8)
  for i = 1, np do
    local ang = ((i-1)/np) * 2 * math.pi + rng_range(-0.25, 0.25)
    local x1, y1
    if rng() < 0.4 then
      x1, y1 = punto_borde(T)
    else
      local largo = rng_range(3, 6.5)
      x1 = cx + math.cos(ang) * largo
      y1 = cy + math.sin(ang) * largo
    end
    local gl = 0.4 + rng() * 0.25
    px_line(data, T, cx, cy, x1, y1, gl, 1)
    px_set(data, T, math.floor((cx+x1)/2), math.floor((cy+y1)/2), clamp01(gl+0.15), 1)
  end
  px_circle_fill(data, T, cx, cy, r, g, 1)
  px_set(data, T, cx, cy-1, 1, 1)
end

local function receta_aranas(data, T, cfg)
  local centros = {}
  for _ = 1, cfg.aranas do
    local cx = rng_int(3, math.max(3, T-4))
    local cy = rng_int(3, math.max(3, T-4))
    centros[#centros+1] = {x=cx, y=cy}
    dibujar_arana(data, T, cx, cy)
  end
  if cfg.marana and #centros >= 2 then
    for i = 1, #centros-1 do
      if rng() < 0.8 then
        local a, b = centros[i], centros[i+1]
        px_line(data, T, a.x, a.y, b.x, b.y, 0.28 + rng()*0.12, 1)
      end
    end
  end
  for _ = 1, rng_int(6, 12) do
    local g = (rng() < 0.5) and cfg.sombra or cfg.media
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local function receta_nervios(data, T, cfg)
  for _ = 1, cfg.nervios do
    local x0, y0 = punto_borde(T)
    local x1, y1
    local g = 0.5 + rng() * 0.35
    if rng() < 0.55 then
      local intentos = 0
      repeat
        x1, y1 = punto_borde(T)
        intentos = intentos + 1
      until (math.abs(x1-x0) + math.abs(y1-y0) >= 4) or intentos >= 8
      px_line(data, T, x0, y0, x1, y1, g, 1)
      if rng() < 0.4 then px_line(data, T, x0+1, y0, x1+1, y1, g*0.6, 1) end
    else
      x1 = rng_int(3, math.max(3, T-4))
      y1 = rng_int(3, math.max(3, T-4))
      px_line(data, T, x0, y0, x1, y1, g, 1)
      px_set(data, T, x1, y1, clamp01(g+0.25), 1)
    end
    if rng() < 0.6 then
      local t1 = rng_range(0.3, 0.7)
      px_rect(data, T, math.floor(x0+(x1-x0)*t1), math.floor(y0+(y1-y0)*t1),
              2, 2, clamp01(g+0.2), 1)
    end
  end
  for _ = 1, rng_int(5, 10) do
    local g = (rng() < 0.4) and cfg.luz or cfg.sombra
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local function rect_hueco(data, T, x, y, w, h, g)
  px_rect(data, T, x, y, w, 1, g, 1)
  px_rect(data, T, x, y+h-1, w, 1, g, 1)
  px_rect(data, T, x, y, 1, h, g, 1)
  px_rect(data, T, x+w-1, y, 1, h, g, 1)
end

local function receta_cuadrados_vet(data, T, cfg)
  for _ = 1, cfg.cuadrados do
    local w = rng_int(3, math.min(10, math.max(3, T-4)))
    local h = rng_int(3, math.min(10, math.max(3, T-4)))
    local x = rng_int(1, math.max(1, T-w-1))
    local y = rng_int(1, math.max(1, T-h-1))
    local g = 0.45 + rng() * 0.4
    if rng() < 0.6 then
      rect_hueco(data, T, x, y, w, h, g)
      px_set(data, T, x+1, y+1, clamp01(g+0.2), 1)
    else
      px_rect(data, T, x, y, w, h, g*0.55, 1)
      rect_hueco(data, T, x, y, w, h, clamp01(g+0.1))
    end
    if rng() < 0.5 then px_set(data, T, x, y, 1, 1) end
  end
  for _ = 1, rng_int(2, 5) do
    local s = rng_int(1, 2)
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)),
            s, s, 0.3 + rng()*0.4, 1)
  end
end

local function receta_neuronas(data, T, cfg)
  for _ = 1, cfg.neuronas do
    local cx = rng_int(2, math.max(2, T-3))
    local cy = rng_int(2, math.max(2, T-3))
    local r = rng_int(2, 3)
    local g = 0.6 + rng() * 0.3
    local nd = rng_int(4, 7)
    for _ = 1, nd do
      local x1, y1
      if rng() < 0.45 then
        x1, y1 = punto_borde(T)
      else
        local ang = rng_range(0, 2*math.pi)
        local largo = rng_range(3, 7)
        x1 = cx + math.cos(ang) * largo
        y1 = cy + math.sin(ang) * largo
      end
      px_line(data, T, cx, cy, x1, y1, 0.35 + rng()*0.2, 1)
    end
    px_circle_edge(data, T, cx, cy, r+1, g*0.55, 1)
    px_circle_fill(data, T, cx, cy, r, g, 1)
    px_set(data, T, cx-1, cy-1, clamp01(g+0.25), 1)
  end
  for _ = 1, cfg.anillos do
    local r = rng_int(1, 3)
    local cx, cy = rng_int(0,T-1), rng_int(0,T-1)
    local g = 0.3 + rng() * 0.35
    if rng() < 0.5 then px_circle_edge(data, T, cx, cy, r, g, 1)
    else px_circle_fill(data, T, cx, cy, r, g, 1) end
  end
  for _ = 1, rng_int(5, 10) do
    local g = (rng() < 0.4) and cfg.luz or cfg.sombra
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

local RECETAS = {
  receta_piedras, receta_cuadrados, receta_puntos, receta_circulos,
  receta_mixto, receta_corpusculos, receta_aranas, receta_nervios,
  receta_cuadrados_vet, receta_neuronas,
}

-- ================= POST-PROCESO =================
local function piedras_al_borde(data, T, cfg)
  local n = cfg.piedras_borde or 0
  for _ = 1, n do
    local side = rng_int(1, 4)
    local r = rng_int(1, 3)
    local g = clamp01(cfg.media + rng_range(-0.08, 0.28))
    local cx, cy
    if side == 1 then cx, cy = rng_int(0,T-1), rng_int(-1,2)
    elseif side == 2 then cx, cy = rng_int(0,T-1), rng_int(T-3,T)
    elseif side == 3 then cx, cy = rng_int(-1,2), rng_int(0,T-1)
    else cx, cy = rng_int(T-3,T), rng_int(0,T-1) end
    px_circle_fill(data, T, cx, cy, r, g, 1)
    px_circle_edge(data, T, cx, cy, r, clamp01(g-0.2), 1)
  end
end

local function agujerear(data, T, cfg)
  local n = cfg.agujeros or 0
  for _ = 1, n do
    local s = (rng() < 0.75) and 1 or 2
    px_rect(data, T, rng_int(0, math.max(0,T-s)), rng_int(0, math.max(0,T-s)), s, s, 0, 1)
  end
end

local function junta_tile(data, T, cfg)
  local g = clamp01(cfg.base * 0.35)
  for i = 0, T-1 do
    px_set(data, T, i, 0, g, 1)
    px_set(data, T, 0, i, g, 1)
  end
end

local function esquinas_tile(data, T, cfg)
  local g = clamp01(cfg.luz * 0.5)
  px_set(data, T, 1, 1, g, 1);     px_set(data, T, T-2, 1, g, 1)
  px_set(data, T, 1, T-2, g, 1);   px_set(data, T, T-2, T-2, g, 1)
end

local function motas(data, T, cfg)
  for _ = 1, rng_int(3, 8) do
    local g = (rng() < 0.5) and cfg.sombra or cfg.luz
    px_set(data, T, rng_int(0,T-1), rng_int(0,T-1), g, 1)
  end
end

-- ================= CONFIG POR RECETA =================
local function nuevo_cfg(receta)
  local cfg = {}
  if receta >= 7 then
    cfg.base = clamp01(rng_range(0, 0.04))
    cfg.borde, cfg.esquinas = false, false
    cfg.media  = 0.45 + rng()*0.25
    cfg.luz    = 0.75 + rng()*0.25
    cfg.sombra = 0.05 + rng()*0.08
    cfg.agujeros = 0
    cfg.piedras_borde = 0
    if receta == 7 then cfg.aranas = rng_int(1,3); cfg.marana = rng() < 0.75
    elseif receta == 8 then cfg.nervios = rng_int(2,4)
    elseif receta == 9 then cfg.cuadrados = rng_int(1,3)
    else cfg.neuronas = rng_int(1,2); cfg.anillos = rng_int(2,4) end
    return cfg
  end

  if receta == 6 then
    cfg.base = clamp01(rng_range(0, 0.05))
    cfg.borde, cfg.esquinas = false, false
    cfg.media  = 0.45 + rng()*0.25
    cfg.luz    = 0.75 + rng()*0.25
    cfg.sombra = 0.02 + rng()*0.06
    cfg.piedras = rng_int(6,10)
    cfg.piedras_borde = rng_int(5,9)
    cfg.max_radio = rng_int(3,5)
    cfg.puntos = rng_int(10,20)
    cfg.agujeros = rng_int(0,4)
    return cfg
  end

  -- 1..5
  cfg.base   = clamp01(rng_range(MURAL_BASE_MIN, MURAL_BASE_MAX))
  cfg.borde  = rng() < 0.20
  cfg.esquinas = rng() < 0.20
  cfg.media  = 0.35 + rng()*0.25
  cfg.luz    = 0.75 + rng()*0.25
  cfg.sombra = 0.04 + rng()*0.10
  cfg.piedras_borde = rng_int(2,4)
  cfg.agujeros = rng_int(8,16) + math.floor(MURAL_NEGRO * 12)

  if receta == 1 then
    cfg.manchas = rng_int(3,6)
    cfg.puntos_claros = rng_int(4,10)
    cfg.puntos_oscuros = rng_int(3,8)
  elseif receta == 2 then
    cfg.paso = rng_int(3,5)
    cfg.min_size, cfg.max_size = 2, 5
    cfg.puntos = rng_int(4,10)
  elseif receta == 3 then
    cfg.gordos = rng_int(3,6)
    cfg.medianos = rng_int(5,10)
    cfg.finos = rng_int(8,16)
  elseif receta == 4 then
    cfg.circulos = rng_int(3,6)
    cfg.max_radio = rng_int(3,4)
    cfg.puntos = rng_int(5,12)
  else
    cfg.manchas = rng_int(2,4)
    cfg.cuadrados = rng_int(2,4)
    cfg.circulos = rng_int(2,4)
    cfg.max_radio = rng_int(2,3)
    cfg.gordos = rng_int(3,6)
  end
  return cfg
end

local function elegir_receta(fase)
  if not PIEL_RECETA_AZAR then
    return math.max(1, math.min(N_RECETAS, PIEL_RECETA_FIJA))
  end
  if (fase or 1) >= UMB_PIEL_VET and rng() < PIEL_VET_PROB then
    return rng_int(7, 10)
  end
  return rng_int(1, 6)
end

-- ================= API =================
function piel_muro.generar(semilla, T, opts)
  opts = opts or {}
  T = math.max(4, math.floor(T or 8))
  semilla = math.floor(semilla or 1)
  rng_seed(semilla)

  local receta = opts.receta or elegir_receta(opts.fase)
  receta = math.max(1, math.min(N_RECETAS, receta))
  local cfg = nuevo_cfg(receta)
  local hacer = RECETAS[receta]

  local tiles = {}
  for i = 1, MURAL_TILES do
    local data = love.image.newImageData(T, T)
    for y = 0, T-1 do
      for x = 0, T-1 do
        local g = clamp01(cfg.base + rng_range(-0.02, 0.02))
        data:setPixel(x, y, g, g, g, 1)
      end
    end
    hacer(data, T, cfg)
    if cfg.borde    then junta_tile(data, T, cfg) end
    if cfg.esquinas then esquinas_tile(data, T, cfg) end
    if MURAL_EROSION then
      piedras_al_borde(data, T, cfg)
      agujerear(data, T, cfg)
    end
    if MURAL_CORPUSCULOS then motas(data, T, cfg) end

    local img = love.graphics.newImage(data)
    img:setFilter("nearest", "nearest")
    tiles[i] = img
  end

  return { tiles = tiles, receta = receta, semilla = semilla }
end

function piel_muro.tiles(semilla, T, opts)
  return piel_muro.generar(semilla, T, opts).tiles
end

return piel_muro