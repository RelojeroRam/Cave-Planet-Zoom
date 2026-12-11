-- main.lua =====================================================
-- CAVE PLANET ZOOM v4 — sin niebla, mapa original, scroll con snap
-- =====================================================
package.preload["modules.fuente_pixel"] = function() return require("fuente_pixel") end
package.preload["modules.mapa_util"] = function() return require("mapa_util") end
local video = require("video")
local ranking = require("ranking")
local transicion = require("transicion")
local pausa = require("pausa")
local sonido = require("sonido")
local music = require("music")
local audio = require("audio")
local piel_muro = require("piel_muro")
local campamentos = require("mapa_campamentos")
local fp = nil
do
    local ok1, m1 = pcall(require, "fuente_pixel ")
    if ok1 and type(m1) == "table" then fp = m1
    else
        local ok2, m2 = pcall(require, "fuente_pixel")
        if ok2 and type(m2) == "table" then fp = m2 end
    end
end

-- ================= DIALES =================
local CELDA     = 8
local MAPA_W    = 30
local MAPA_H    = 20
local ZOOM      = 3
local MOVE_T    = 0.13
local MOVE_T_EN = 0.18
local EN_BASE   = 3
local EN_MAX    = 8
local N_DIAM    = 4
local OX_DIAM   = 10   -- oxígeno que repone cada piedra al cogerla
local N_BOT     = 3
local N_HIELO   = 4
local N_VERDE   = 4
local CONGELA_T = 6
local RUEDA_MAX   = 2
local RUEDA_PROB  = 0.60
local RUEDA_BORDE = false
local MOVE_T_RUEDA = 0.16
local RUEDA_DELAY = 0.10
local DANO_RUEDA  = 20
local AREA = {x=6, y=16, w=308, h=208}
local VP = {x=0, y=0, w=0, h=0, nx=0, ny=0}
local CX, CY = 160, 120
local VIDA_MAX  = 100

-- ===== SERPIENTE =====
local MOVE_T_SERP    = 0.18
local SERP_DELAY     = 0.30
local UMB_ATASCO     = 2
local MAX_DESATASCOS = 4
local MAX_SIN_SALIR  = 50
local HIST_LEN       = 24
local BUCLE_REP      = 3
local LIBRE_DUR      = 3.0
local ARBIT_CADA     = 11.0
local UMB_PARADA     = 8.0
local TRANSFER_DELAY = 0.12
local DANO_SERPIENTE = 10
local SERP_SPAWN_PROB = 0.5

-- ===== PRISMA =====
local MOVE_T_PRISMA  = 0.12
local PRISMA_DELAY   = 0.18
local PRISMA_ROT_VEL = 2.0
local DANO_PRISMA    = 20
local PRISMA_SPAWN_PROB = 0.5
local MODO_DEV = true   -- tecla de desarrollador ("1"): ponla a false o borra el bloque al terminar
local MUSICA_VOL      = 0.6   -- volumen maestro de la música contra los SFX
local MUSICA_POR_ACTO = true  -- true: sistema por acto y pieza por fase; false: regenerar todo cada fase
local RADIO_PELIGRO   = 2      -- distancia a la que la música entra en modo combate
-- ==========================================
local FASES_POR_COLOR = 1    -- antes 3: actos más largos y frontera en la fase 21
local FASE_PIEL       = 2   -- 1ª fase con piel aleatoria; se alinea al cambio de color
local FASE_MAPA_NUEVO = 10    -- desde esta fase pueden salir mapas de campamentos
local PROB_MAPA_NUEVO = 0.20  -- probabilidad por fase
local FASE_RUEDA    = 6    -- fase de debut de las cuchillas
local FASE_SERP     = 9    -- fase de debut de las serpientes
local FASE_PRISMA   = 12   -- fase de debut de las mariposas
local SERP_MAX    = 2   -- tope de serpientes por fase (antes duro en el código)
local PRISMA_MAX  = 2   -- tope de prismas por fase (antes duro en el código)
-- ==========================================

local G = {}
G.mapa_w, G.mapa_h = MAPA_W, MAPA_H
local musicaParaFase
local mus_acto = 0
local DIRS = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local DV    = {[1]={0,-1}, [2]={0,1}, [3]={-1,0}, [4]={1,0}}
local RIGHT = {[1]=4, [4]=2, [2]=3, [3]=1}
local LEFT  = {[1]=3, [3]=2, [2]=4, [4]=1}
local OPP   = {[1]=2, [2]=1, [3]=4, [4]=3}
local function idx(x, y) return (y-1)*MAPA_W + x end
local function dentro(x, y) return x>=1 and x<=MAPA_W and y>=1 and y<=MAPA_H end
local function esMuro(x, y) return not dentro(x,y) or G.mapa[idx(x,y)] == 1 end

local function ocupada(x, y, excepto)
    if G.jugador and G.jugador.x == x and G.jugador.y == y then return true end
    for _, e in ipairs(G.enemigos or {}) do
        if e ~= excepto and e.x == x and e.y == y then return true end
    end
    for _, s in ipairs(G.serpientes or {}) do
        for _, seg in ipairs(s.cuerpo or {}) do
            if seg.x == x and seg.y == y then return true end
        end
    end
    for _, p in ipairs(G.prismas or {}) do
        if p.x == x and p.y == y then return true end
    end
    return false
end

local function solidaParaEnemigo(x, y, excepto)
    if ocupada(x, y, excepto) then return true end
    if G.items and G.items[idx(x, y)] then return true end
    if G.tele and G.tele.x == x and G.tele.y == y then return true end
    return false
end
local function bloqueActual()
return math.floor((G.fase - 1) / FASES_POR_COLOR) + 1
end
local function vpParaZoom(z)
    local cw = CELDA * z
    local nx = math.max(4, math.min(MAPA_W, math.floor(AREA.w / cw)))
    local ny = math.max(4, math.min(MAPA_H, math.floor(AREA.h / cw)))
    VP.nx, VP.ny = nx, ny
    VP.w, VP.h = nx * cw, ny * cw
    VP.x = math.floor((320 - VP.w) / 2)
    VP.y = math.floor(AREA.y + (AREA.h - VP.h) / 2)
    CX, CY = VP.x + VP.w / 2, VP.y + VP.h / 2
end

-- ========================= SPRITES ===========================
local JUG1 = {"..BBBB..","..BCCB..","..BBBB..",".BBBBBB.","B.BBBB.B","..BBBB..","..B..B..",".B....B."}
local JUG2 = {"..BBBB..","..BCCB..","..BBBB..",".BBBBBB.","B.BBBB.B","..BBBB..","..B..B..","..B..B.."}
local EN1  = {"..X..X..","...XX...","..XXXX..",".XXXXXX.","XX.XX.XX","XXXXXXXX",".X.XX.X.","X......X"}
local EN2  = {"..X..X..","...XX...","..XXXX..",".XXXXXX.","XX.XX.XX","XXXXXXXX","X.X..X.X","..X..X.."}
local DIAM = {"...CC...","..CWWC..",".CCCCCC.","CCCCCCCC",".CCCCCC.","..CCCC..","...CC...","........"}
local BOT  = {"...WW...","...WW...","..CCCC..",".CWCCCC.",".CCCCCC.",".CCCCCC.","..CCCC..","........"}
local COR  = {".RR.RR.","RRRRRRR","RRRRRRR",".RRRRR.","..RRR..","...R..."}
local PLAN = {"..PPPP..",".PPPPPP.","PPPPPPPP","RPPPPPPR",".RPPPPR.","..PPPP.."}
local PAL_JUG  = {B={0.25,0.5,1}, C={0.8,0.95,1}}
local PAL_DIAM = {C={0.3,0.85,1}, W={0.9,1,1}}
local PAL_DIAZ = {C={0.15,0.35,1}, W={0.75,0.9,1}}
local PAL_BOT  = {C={0.2,0.8,1},  W={0.9,1,1}}
local HIELO = {
"........",
".WWWWWW.",
".WCCCCW.",
".WCWCCW.",
".WCCCCW.",
".WWWWWW.",
"........",
"........",
}
local PAL_HIELO = {C={0.35,0.75,1}, W={0.9,1,1}}
local PAL_VERDE = {C={0.2,0.9,0.3}, W={0.9,1,1}}
local VERDE = {
"........",
"...CC...",
"..CWWC..",
".CCCCCC.",
".CCCCCC.",
"..CCCC..",
"...CC...",
"........",
}
local RUEDA1 = {
"..XX....",
"..XX....",
"......XX",
"...OO.XX",
"XX.OO...",
"XX......",
".....XX.",
".....XX.",
}
local RUEDA2 = {
"XX....XX",
"XX....XX",
"........",
".X.OO.X.",
".X.OO.X.",
"........",
"XX....XX",
"XX....XX",
}
local PAL_RUEDA = {X={1,0.55,0.10}, O={1,1,0.30}}

-- ===== SERPIENTE sprites =====
local SERP_HEAD = {
"W......W",
".W....W.",
"..GGGG..",
".GWGGWG.",
".GKGGKG.",
"..GGGG..",
"...GG...",
"........",
}
local SERP_BODY1 = {
"........",
"..GGGG..",
".GGGGGG.",
"LGGGGGGL",
".GGGGGG.",
"..GGGG..",
"........",
"........",
}
local SERP_BODY2 = {
"........",
"..GGGG..",
".GGGGGG.",
".GGGGGG.",
".GGGGGG.",
"..GGGG..",
"L......L",
"........",
}
local SERP_TAIL = {
"........",
"........",
"...GG...",
"..GGGG..",
"..GGGG..",
"...GG...",
"........",
"........",
}
local PAL_SERP = {G={0.30,1,0.65}, K={0.05,0.05,0.05}, W={1,1,1}, L={1,0.85,0.2}}
-- Los 7 colores del Spectrum: azul, rojo, magenta, verde, cian, amarillo, blanco
local COLORES_ZX = {
  {0.00,0.00,0.85},
  {0.85,0.00,0.00},
  {0.85,0.00,0.85},
  {0.00,0.85,0.00},
  {0.00,0.85,0.85},
  {0.85,0.85,0.00},
  {0.85,0.85,0.85},
}
-- Cada serpiente estrena uno de los 7; ojos (K/W) y espolones (L) se mantienen.
local function palSerpienteZX()
  local c = COLORES_ZX[math.random(#COLORES_ZX)]
  return { G = c, K = PAL_SERP.K, W = PAL_SERP.W, L = PAL_SERP.L }
end

local PRISMA1 = {
"X.XCCX.X",
"XXXWWXXX",
"XXXCCXXX",
".XXCCXX.",
"..XCCX..",
"...CC...",
"........",
"........",
}
local PRISMA2 = {
"...CC...",
"...WW...",
".XXCCXX.",
"XXXCCXXX",
"XXXCCXXX",
"X.XCCX.X",
"........",
"........",
}
local PAL_PRISMA = {X={1,0.25,0.85}, C={0.25,0.95,1}, W={1,1,1}}
local PUNTOS_BL = {
{{4,1},{8,3},{3,7}},
{{6,1},{1,4},{5,7}},
{{2,1},{8,5},{6,7}},
}
local PUNTOS_VE = {
{{3,1},{8,4},{5,8}},
{{5,1},{1,3},{4,8}},
{{7,1},{8,6},{2,8}},
}
local COL_PUNTO_BL = {1,1,1}
local COL_PUNTO_VE = {0.6,1,0.6}
local function sprPuntos(frames, col, x, y)
local f = frames[math.floor(G.tele_anim * 8) % 3 + 1]
love.graphics.setColor(col[1], col[2], col[3], 1)
for _, p in ipairs(f) do
love.graphics.rectangle("fill", x + p[1] - 1, y + p[2] - 1, 1, 1)
end
end
local COL_HIELO = {0.6,0.9,1}
local PAL_COR  = {R={1,0.15,0.2}}
local PAL_PLAN = {P={0.4,0.75,1}, R={0.9,0.95,1}}
local COL_OFF  = {0.12,0.16,0.40}
local COLORES_EN = {{0.3,1,0.3},{1,0.2,0.8},{1,0.25,0.15},{0.6,1,0.2},{0.2,0.9,0.6},{1,0.6,0.1}}
local PAL_TELE = {{0.3,0.9,1},{0.9,1,1},{0.25,0.5,1},{0.6,0.8,1}}
local function hacerNube(px_por_frame)
    local frames = {}
    for f = 1, 3 do
        local pix = {}
        for i = 1, px_por_frame do
            table.insert(pix, {
                math.random(1, CELDA),
                math.random(1, CELDA),
                PAL_TELE[math.random(#PAL_TELE)]
            })
        end
        frames[f] = pix
    end
    return frames
end
local function spr(pat, pal, x, y, override)
    for fy = 1, #pat do
        local row = pat[fy]
        for fx = 1, #row do
            local ch = row:sub(fx, fx)
            if ch ~= "." then
                local c = override or pal[ch]
                if c then
                    love.graphics.setColor(c[1], c[2], c[3], 1)
                    love.graphics.rectangle("fill", x + fx - 1, y + fy - 1, 1, 1)
                end
            end
        end
    end
end

local function h2(a, b, c)
    local s = math.sin(a*127.1 + b*311.7 + c*74.7) * 43758.5453
    return s - math.floor(s)
end
local muros_base = {}   -- tiles clásicos (actos sin piel)
local muros = {}        -- tiles activos

local function construirMurosBase()
ZX7 = COLORES_ZX
  local tonos = {{0.85,0.85,0.85},{0.60,0.60,0.60},{0.38,0.38,0.38},{1,1,1}}
  for seed = 1, 4 do
    local c = love.graphics.newCanvas(CELDA, CELDA)
    love.graphics.setCanvas(c)
    love.graphics.clear(0, 0, 0, 1)
    for py = 0, CELDA-1 do for px = 0, CELDA-1 do
      if h2(px, py, seed) < 0.62 then
        local t = tonos[1 + math.floor(h2(px+9, py, seed) * 4)]
        love.graphics.setColor(t[1], t[2], t[3], 1)
        love.graphics.rectangle("fill", px, py, 1, 1)
      end
    end end
    love.graphics.setCanvas()
    love.graphics.setColor(1, 1, 1, 1)
    c:setFilter("nearest", "nearest")
    muros_base[seed] = c
  end
  muros = muros_base
end

-- Acto en el que empieza la piel: FASE_PIEL redondeado hacia delante
-- al siguiente inicio de acto (= siguiente cambio de color).
local function bloquePielInicio()
  if G.piel_dev then return 1 end
  return math.ceil((FASE_PIEL - 1) / FASES_POR_COLOR) + 1
end

-- Una piel por acto. Misma semilla dentro del acto => al reiniciar
-- la fase (R) el muro no cambia.
local function actualizarPielMuro()
  local acto = bloqueActual()
  if acto < bloquePielInicio() then
    muros = muros_base
    G.piel_acto, G.piel_receta = nil, nil
    return
  end
  if G.piel_acto == acto and #muros > 0 then return end

  local semilla = (G.semilla_partida or 1) + acto * 7919
  local ok, p = pcall(piel_muro.generar, semilla, CELDA, { fase = G.fase })
  if ok and p and p.tiles and #p.tiles > 0 then
    muros = p.tiles
    G.piel_acto, G.piel_receta = acto, p.receta
  else
    muros = muros_base
    G.piel_acto, G.piel_receta = nil, nil
    print("PIEL MURO: fallo al generar (" .. tostring(p) .. "), uso muros base")
  end
end
    sonido.cargar()
local SEQ_COL = {6, 5, 1, 2, 3, 4, 7}

-- ============ HELPERS DE SERPIENTE / PRISMA ============
local PRISMA_DIR8 = {
    {x=0,y=-1},{x=1,y=-1},{x=1,y=0},{x=1,y=1},
    {x=0,y=1},{x=-1,y=1},{x=-1,y=0},{x=-1,y=-1},
}

local function dir_entre(a, b, fallback)
    local dx, dy = b.x - a.x, b.y - a.y
    if dy == -1 then return 1 end
    if dy ==  1 then return 2 end
    if dx == -1 then return 3 end
    if dx ==  1 then return 4 end
    return fallback or 4
end

local function contar_en_hist(hist, x, y)
    local n = 0
    for _, p in ipairs(hist) do
        if p.x == x and p.y == y then n = n + 1 end
    end
    return n
end

local function entrar_libre(s)
    s.modo = "libre"
    s.libre_timer = LIBRE_DUR * (0.7 + math.random() * 0.8)
    s.hist = {}
    s.atasco = 0
end

local function invertir_cuerpo(s)
    local n = #s.cuerpo
    local nuevo = {}
    for i = n, 1, -1 do
        local seg = s.cuerpo[i]
        nuevo[#nuevo + 1] = {x=seg.x, y=seg.y, fx=seg.x, fy=seg.y}
    end
    s.cuerpo = nuevo
    if #s.cuerpo >= 2 then
        s.dir = dir_entre(s.cuerpo[1], s.cuerpo[2], s.dir)
    end
end

local function iniciar_transfer(s)
    s.transfer = true
    s.transfer_idx = 1
    s.transfer_timer = 0
end

local function esMuroSerpiente(s, x, y)
    if esMuro(x, y) then return true end
    if G.items and G.items[idx(x, y)] then return true end
    if G.tele and G.tele.x == x and G.tele.y == y then return true end
    if G.jugador and G.jugador.x == x and G.jugador.y == y then return true end
    for _, e in ipairs(G.enemigos or {}) do
        if e.x == x and e.y == y then return true end
    end
    for _, so in ipairs(G.serpientes or {}) do
        if so ~= s then
            for _, seg in ipairs(so.cuerpo or {}) do
                if seg.x == x and seg.y == y then return true end
            end
        end
    end
    if s and s.cuerpo then
        local cola = s.cuerpo[#s.cuerpo]
        local es_cola = cola and cola.x == x and cola.y == y
        if not es_cola then
            for _, seg in ipairs(s.cuerpo) do
                if seg.x == x and seg.y == y then return true end
            end
        end
    end
    for _, p in ipairs(G.prismas or {}) do
        if p.x == x and p.y == y then return true end
    end
    return false
end

local function esMuroPrisma(p, x, y)
    if esMuro(x, y) then return true end
    if G.items and G.items[idx(x, y)] then return true end
    if G.tele and G.tele.x == x and G.tele.y == y then return true end
    if G.jugador and G.jugador.x == x and G.jugador.y == y then return true end
    for _, e in ipairs(G.enemigos or {}) do
        if e.x == x and e.y == y then return true end
    end
    for _, s in ipairs(G.serpientes or {}) do
        for _, seg in ipairs(s.cuerpo or {}) do
            if seg.x == x and seg.y == y then return true end
        end
    end
    for _, po in ipairs(G.prismas or {}) do
        if po ~= p and po.x == x and po.y == y then return true end
    end
    return false
end

local function moverSerpiente(s, dt)
    -- Animación de paso
    if s.moviendo then
        s.t = s.t + dt / MOVE_T_SERP
        if s.t >= 1 then
            s.t = 0
            s.moviendo = false
            for _, seg in ipairs(s.cuerpo) do
                seg.fx, seg.fy = seg.x, seg.y
            end
            s.timer = SERP_DELAY
        end
        return
    end

    -- Transferencia (inversión del cuerpo)
    if s.transfer then
        s.transfer_timer = (s.transfer_timer or 0) + dt
        if s.transfer_timer >= TRANSFER_DELAY then
            s.transfer_timer = 0
            s.transfer_idx = s.transfer_idx + 1
            if s.transfer_idx >= #s.cuerpo then
                invertir_cuerpo(s)
                s.transfer = false
                s.mano = -s.mano
                s.atasco = 0
                s.sin_salir = 0
                s.desatascos = 0
                s.parada_timer = 0
                s.hist = {}
            end
        end
        return
    end

    -- Timer de decisión
    s.timer = (s.timer or 0) - dt
    if s.timer > 0 then return end
    s.timer = 0

    -- Arbitraje: salir a "modo libre" periódicamente
    s.arbit_timer = (s.arbit_timer or ARBIT_CADA) - SERP_DELAY
    if s.arbit_timer <= 0 and s.modo == "pared" then
        entrar_libre(s)
        s.arbit_timer = ARBIT_CADA * (0.6 + math.random() * 1.0)
    end

    if s.modo == "libre" then
        s.libre_timer = (s.libre_timer or 0) - SERP_DELAY
        if s.libre_timer <= 0 then
            s.modo = "pared"
            s.hist = {}
            s.atasco = 0
            s.desatascos = 0
        end
    end

    local head = s.cuerpo[1]
    s.hist = s.hist or {}
    table.insert(s.hist, 1, {x = head.x, y = head.y})
    while #s.hist > HIST_LEN do
        table.remove(s.hist)
    end

    if s.modo == "pared" and contar_en_hist(s.hist, head.x, head.y) >= BUCLE_REP then
        entrar_libre(s)
    end

    local elegido = nil
    if s.modo == "libre" then
        local opts = {}
        for d = 1, 4 do
            local nx, ny = head.x + DV[d][1], head.y + DV[d][2]
            if not esMuroSerpiente(s, nx, ny) then
                opts[#opts + 1] = d
            end
        end
        if #opts > 0 then
            elegido = opts[math.random(1, #opts)]
        end
    else
        local orden = (s.mano == 1)
            and {RIGHT[s.dir], s.dir, LEFT[s.dir], OPP[s.dir]}
            or  {LEFT[s.dir],  s.dir, RIGHT[s.dir], OPP[s.dir]}
        for _, d in ipairs(orden) do
            local nx, ny = head.x + DV[d][1], head.y + DV[d][2]
            if not esMuroSerpiente(s, nx, ny) then
                elegido = d
                break
            end
        end
    end

    if elegido then
        local nx, ny = head.x + DV[elegido][1], head.y + DV[elegido][2]
        local old = {}
        for i, seg in ipairs(s.cuerpo) do
            old[i] = {x=seg.x, y=seg.y}
        end
        for i = #s.cuerpo, 2, -1 do
            s.cuerpo[i].fx, s.cuerpo[i].fy = old[i].x, old[i].y
            s.cuerpo[i].x, s.cuerpo[i].y = old[i-1].x, old[i-1].y
        end
        s.cuerpo[1].fx, s.cuerpo[1].fy = old[1].x, old[1].y
        s.cuerpo[1].x, s.cuerpo[1].y = nx, ny
        s.dir = elegido
        s.t = 0
        s.moviendo = true
        s.atasco = 0
        s.sin_salir = 0
        s.parada_timer = 0
    else
        s.atasco = (s.atasco or 0) + 1
        s.sin_salir = (s.sin_salir or 0) + 1
        s.parada_timer = (s.parada_timer or 0) + SERP_DELAY

        if s.sin_salir >= MAX_SIN_SALIR then
            s.congelada = true
            return
        end

        if s.atasco >= UMB_ATASCO then
            s.atasco = 0
            s.mano = -s.mano
            if s.modo ~= "libre" then
                s.desatascos = (s.desatascos or 0) + 1
                if s.desatascos >= MAX_DESATASCOS then
                    entrar_libre(s)
                end
            end
        end

        if s.parada_timer >= UMB_PARADA then
            iniciar_transfer(s)
        end
    end
end

local function prisma_barajar(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
end

local function prisma_probar(p, idxs)
    prisma_barajar(idxs)
    for _, raw in ipairs(idxs) do
        local i = ((raw - 1) % #PRISMA_DIR8) + 1
        local d = PRISMA_DIR8[i]
        if not esMuroPrisma(p, p.x + d.x, p.y + d.y) then
            return d
        end
    end
    return nil
end

local function prisma_idx_dir(p)
    for i, d in ipairs(PRISMA_DIR8) do
        if d.x == p.vx and d.y == p.vy then return i end
    end
    return math.random(1, #PRISMA_DIR8)
end

local function moverPrisma(p, dt)
    if not p.vx or not p.vy or (p.vx == 0 and p.vy == 0) then
        local d = PRISMA_DIR8[math.random(1, #PRISMA_DIR8)]
        p.vx, p.vy = d.x, d.y
    end

    p.rot = (p.rot or 0) + dt * (p.rot_vel or PRISMA_ROT_VEL)

    if p.moviendo then
        p.t = p.t + dt / MOVE_T_PRISMA
        if p.t >= 1 then
            p.t = 0
            p.moviendo = false
            p.fx, p.fy = p.x, p.y
            p.timer = PRISMA_DELAY
        end
        return
    end

    p.timer = (p.timer or 0) - dt
    if p.timer > 0 then return end
    p.timer = 0

    local idx8 = prisma_idx_dir(p)
    local d = prisma_probar(p, {idx8 - 1, idx8, idx8 + 1})
    if not d then
        d = prisma_probar(p, {idx8 + 3, idx8 + 4, idx8 + 5})
    end
    if not d then
        local todos = {}
        for i = 1, #PRISMA_DIR8 do todos[#todos + 1] = i end
        d = prisma_probar(p, todos)
    end

    if d then
        p.vx = d.x
        p.vy = d.y
        p.fx, p.fy = p.x, p.y
        p.x = p.x + d.x
        p.y = p.y + d.y
        p.t = 0
        p.moviendo = true
        p.atasco = 0
    else
        p.atasco = (p.atasco or 0) + 1
        if p.atasco >= 12 then
            for _ = 1, 60 do
                local nx = math.random(2, MAPA_W-1)
                local ny = math.random(2, MAPA_H-1)
                if not esMuro(nx, ny) and not (G.items and G.items[idx(nx,ny)])
                   and math.abs(nx-p.x)+math.abs(ny-p.y) >= 2
                   and not esMuroPrisma(p, nx, ny) then
                    p.fx, p.fy = p.x, p.y
                    p.x, p.y = nx, ny
                    local nd = PRISMA_DIR8[math.random(1, #PRISMA_DIR8)]
                    p.vx, p.vy = nd.x, nd.y
                    p.t, p.moviendo = 0, true
                    p.atasco = 0
                    break
                end
            end
        elseif p.atasco >= 4 then
            local nd = PRISMA_DIR8[math.random(1, #PRISMA_DIR8)]
            p.vx, p.vy = nd.x, nd.y
        end
    end
end

local function updateSerpientes(dt)
    if (G.congelado or 0) > 0 then return end
    for _, s in ipairs(G.serpientes or {}) do
        if not s.congelada then
            moverSerpiente(s, dt)
        end
    end
end

local function updatePrismas(dt)
    if (G.congelado or 0) > 0 then return end
    for _, p in ipairs(G.prismas or {}) do
        moverPrisma(p, dt)
    end
end

-- ========================= GENERADOR =========================
local function generarFase()
    G.mapa  = {}
    G.items = {}
    G.enemigos = {}
    G.serpientes = {}
    G.prismas = {}
    for i = 1, MAPA_W*MAPA_H do G.mapa[i] = 1; G.items[i] = nil end

local suelos, sx, sy
local usar_camp = G.fase >= FASE_MAPA_NUEVO and math.random() <= PROB_MAPA_NUEVO
if usar_camp then
    campamentos.generar(G)   -- salas + pasillos; deja G.suelos y G.spawn
    suelos = G.suelos
    sx, sy = G.spawn.x, G.spawn.y
else
    local esquinas = {{3,3},{MAPA_W-2,3},{3,MAPA_H-2},{MAPA_W-2,MAPA_H-2}}
    local esq = esquinas[math.random(#esquinas)]
    sx, sy = esq[1], esq[2]
    suelos = {}
    local x, y, cavado, objetivo = sx, sy, 0, MAPA_W*MAPA_H*0.36
    local dirs = {{1,0},{-1,0},{0,1},{0,-1}}
    while cavado < objetivo do
        local i = idx(x, y)
        if G.mapa[i] == 1 then
            G.mapa[i] = 0
            cavado = cavado + 1
            table.insert(suelos, {x=x, y=y})
        end
        local d = dirs[math.random(4)]
        local nx, ny = x + d[1], y + d[2]
        if nx >= 2 and nx <= MAPA_W-1 and ny >= 2 and ny <= MAPA_H-1 then x, y = nx, ny end
    end
end
G.jugador = {x=sx, y=sy, fx=sx, fy=sy, t=0, moviendo=false}
G.tele = {x=sx, y=sy}
    G.tele_sprites = hacerNube(12)
    local lej, dmax = suelos[1], -1
    for _, c in ipairs(suelos) do
        local d = math.abs(c.x-sx) + math.abs(c.y-sy)
        if d > dmax then dmax, lej = d, c end
    end
    G.items[idx(lej.x, lej.y)] = "azul"

    local function ponerSuelo(distMin, tipo, n)
        local puestos, intentos = 0, 0
        while puestos < n and intentos < 500 do
            intentos = intentos + 1
            local c = suelos[math.random(#suelos)]
            local i = idx(c.x, c.y)
            local d = math.abs(c.x-sx) + math.abs(c.y-sy)
            if d >= distMin and not G.items[i] and not ocupada(c.x, c.y) then
                G.items[i] = tipo
                puestos = puestos + 1
            end
        end
    end
    ponerSuelo(5, "diam", N_DIAM)
    ponerSuelo(3, "botella", N_BOT)
    if math.random() <= 0.30 then
        ponerSuelo(4, "corazon", 1)
    end
if math.random() <= 0.30 then
    ponerSuelo(4, "hielo", 1)
end
if math.random() <= 0.35 then
ponerSuelo(4, "verde", 1)
end
    local nEn = math.min(EN_BASE + G.fase, EN_MAX)
if usar_camp then
    nEn = math.min(nEn, math.max(2, math.floor(#suelos / 20)))
end
    local intentos = 0
    while #G.enemigos < nEn and intentos < 800 do
        intentos = intentos + 1
        local c = suelos[math.random(#suelos)]
        local d = math.abs(c.x-sx) + math.abs(c.y-sy)
        if d >= 8 and not G.items[idx(c.x,c.y)] and not ocupada(c.x, c.y) then
local ritmo = math.min(G.fase or 1, 20) / 20
local vel = math.random() * ritmo

if math.random() < 0.15 then
    vel = 0.70 + math.random() * 0.30
end

table.insert(G.enemigos, {
    x = c.x,
    y = c.y,
    fx = c.x,
    fy = c.y,
    t = 0,
    moviendo = false,
    vel = vel,
    timer = esperaBicho(vel),
    color = COLORES_EN[(#G.enemigos % 6) + 1]
})
        end
    end
-- CUCHILLAS
local nRueda = 0
if G.fase >= FASE_RUEDA and math.random() <= RUEDA_PROB + math.min(G.fase * 0.05, 0.30) then
nRueda = math.random(1, RUEDA_MAX)
end
local puestas = 0
intentos = 0
while puestas < nRueda and intentos < 400 do
intentos = intentos + 1
local c = suelos[math.random(#suelos)]
local d = math.abs(c.x-sx) + math.abs(c.y-sy)
local enBorde = (c.x == 2 or c.x == MAPA_W-1 or c.y == 2 or c.y == MAPA_H-1)
if d >= 8 and (not RUEDA_BORDE or enBorde)
and not G.items[idx(c.x,c.y)] and not ocupada(c.x, c.y) then
table.insert(G.enemigos, {tipo="rueda", x=c.x, y=c.y, fx=c.x, fy=c.y,
t=0, moviendo=false, timer=math.random()*0.4, rumor=1.0,
dir=math.random(4), mano=math.random() < 0.5 and 1 or -1})
puestas = puestas + 1
end
end

-- SERPIENTES
if G.fase >= FASE_SERP and math.random() <= SERP_SPAWN_PROB then
    local nSerp = math.random(1, SERP_MAX)
    for _ = 1, nSerp do
        local head_cell = nil
        for _t = 1, 400 do
            local c = suelos[math.random(#suelos)]
            local d = math.abs(c.x-sx) + math.abs(c.y-sy)
            if d >= 10 and not G.items[idx(c.x,c.y)] and not ocupada(c.x, c.y) then
                head_cell = c
                break
            end
        end
        if head_cell then
            local segs = {head_cell}
            local dirs4 = {{1,0},{-1,0},{0,1},{0,-1}}
            local target_len = math.random(4, 5)
            for _i = 2, target_len do
                local prev = segs[#segs]
                for j = #dirs4, 2, -1 do
                    local k = math.random(j)
                    dirs4[j], dirs4[k] = dirs4[k], dirs4[j]
                end
                local placed = false
                for _, d in ipairs(dirs4) do
                    local nx, ny = prev.x+d[1], prev.y+d[2]
                    if not esMuro(nx, ny) and not G.items[idx(nx,ny)]
                       and not ocupada(nx, ny) then
                        local ok = true
                        for _, sp in ipairs(segs) do
                            if sp.x == nx and sp.y == ny then ok = false; break end
                        end
                        if ok then
                            table.insert(segs, {x=nx, y=ny})
                            placed = true
                            break
                        end
                    end
                end
                if not placed then break end
            end
            if #segs >= 2 then
                local cuerpo = {}
                for i2, sp in ipairs(segs) do
                    cuerpo[i2] = {x=sp.x, y=sp.y, fx=sp.x, fy=sp.y}
                end
                local dir0 = dir_entre(cuerpo[1], cuerpo[2], 4)
           table.insert(G.serpientes, {
cuerpo = cuerpo, dir = dir0,
pal = palSerpienteZX(),
                    mano = math.random() < 0.5 and 1 or -1,
                    modo = "pared", hist = {},
                    atasco = 0, desatascos = 0, sin_salir = 0, parada_timer = 0,
                    timer = SERP_DELAY, arbit_timer = ARBIT_CADA,
                    moviendo = false, t = 0,
                    transfer = false, transfer_idx = 1, transfer_timer = 0,
                    congelada = false,
                })
            end
        end
    end
end

-- PRISMAS
if G.fase >= FASE_PRISMA and math.random() <= PRISMA_SPAWN_PROB then
    local nPr = math.random(1, PRISMA_MAX)
    for _ = 1, nPr do
        for _t = 1, 400 do
            local c = suelos[math.random(#suelos)]
            local d = math.abs(c.x-sx) + math.abs(c.y-sy)
            if d >= 8 and not G.items[idx(c.x,c.y)] and not ocupada(c.x, c.y) then
                local dd = PRISMA_DIR8[math.random(1, #PRISMA_DIR8)]
                table.insert(G.prismas, {
                    x=c.x, y=c.y, fx=c.x, fy=c.y, t=0, moviendo=false,
                    vx=dd.x, vy=dd.y, rot=0, rot_vel=PRISMA_ROT_VEL,
                    timer=PRISMA_DELAY, atasco=0,
                })
                break
            end
        end
    end
end

  G.tiene_diamante = false
G.congelado = 0
G.col_fase = SEQ_COL[(bloqueActual() - 1) % #SEQ_COL + 1]
actualizarPielMuro()
G.camX, G.camY = camaraObjetivo()
end

-- ========================= PARTIDA ===========================
local function nuevaPartida()
    G.vidas, G.oxigeno = VIDA_MAX, 100
    G.diamantes = 0
G.verdes, G.hielos = 0, 0
    G.fase = 1
    G.estado = "juego"
    G.flash = 0
    G.dano_timer = 0
    G.error_draw = nil
G.tele_anim = 0
G.semilla_partida = math.random(1, 2000000000)
G.piel_acto, G.piel_receta = nil, nil
generarFase()
mus_acto = 0
musicaParaFase()
end
    local okimg, img = pcall(love.graphics.newImage, "portada.png")
    G.portada_img = (okimg and img) or nil
    if G.portada_img then G.portada_img:setFilter("nearest", "nearest") end
    G.estado = "portada"
local function iniciarTransicion(modo, alTerminar)
G.transicion_es_portada = (modo == "portada")
G.transicion_es_intro = (modo == "intro")
G.fase_actual = G.fase
G.transicion_al_terminar = alTerminar
transicion.iniciar(G)
G.estado = "transicion"
end
local function cadenaIntro()
iniciarTransicion("intro", function()
G.estado = "juego"
music.setMenu(false)
musicaParaFase()
end)
end
local function cadenaArranque()
iniciarTransicion("portada", function() cadenaIntro() end)
music.setMenu(true)
end
function musicaParaFase(fase_objetivo)
local fase = fase_objetivo or G.fase
if MUSICA_POR_ACTO then
local acto = math.floor((fase - 1) / FASES_POR_COLOR) + 1
if acto ~= mus_acto then
mus_acto = acto
music.setSystem({id = acto})
end
music.setPiece(fase, true)
else
if fase ~= mus_acto then
mus_acto = fase
music.setSystem({id = fase})
end
end
end
local function cadenaFaseNueva()
-- La música de la fase siguiente se prepara al arrancar el warp:
-- regenerar voces cuesta unos milisegundos y así caen durante el
-- starfield, no al retomar el control. La melodía nueva entra con
-- fundido mientras viajas y ya suena a volumen completo al aterrizar.
musicaParaFase(G.fase + 1)
iniciarTransicion("fase", function()
G.fase = G.fase + 1
generarFase()
G.estado = "juego"
end)
end
local function llegar()
if G.tele and G.tiene_diamante
and G.jugador.x == G.tele.x and G.jugador.y == G.tele.y then
sonido.play("tele")
cadenaFaseNueva()
return
end

    local i = idx(G.jugador.x, G.jugador.y)
    local it = G.items[i]
    if not it then
        if G.tele and not G.tiene_diamante
           and G.jugador.x == G.tele.x and G.jugador.y == G.tele.y then
            sonido.play("refugio")
        end
        return
    end
if it == "hielo" and G.hielos >= N_HIELO then return end
if it == "verde" and (G.verdes or 0) >= N_VERDE then return end
    G.items[i] = nil
    if it == "diam" then
        G.diamantes = (G.diamantes or 0) + 1
G.oxigeno = math.min(100, G.oxigeno + OX_DIAM)
G.vidas = math.min(VIDA_MAX, G.vidas + 2)
        sonido.play("diam")
   elseif it == "botella" then
G.oxigeno = math.min(100, G.oxigeno + 40)
sonido.play("botella")
    elseif it == "azul" then
        G.tiene_diamante = true
        sonido.play("azul")
elseif it == "hielo" then
G.hielos = G.hielos + 1
sonido.play("hielo")
elseif it == "verde" then
G.verdes = math.min((G.verdes or 0) + 1, N_VERDE)
sonido.play("verde")
    elseif it == "corazon" then
        local jitter = (math.random(2) == 1) and -1 or 1
        G.vidas = math.min(VIDA_MAX, G.vidas + math.floor(VIDA_MAX / 3) + jitter)
        sonido.play("corazon")
    end
end
local function intentarMover(dir)
    local pj = G.jugador
    if pj.moviendo then return end
    local d = DIRS[dir]
    local nx, ny = pj.x + d[1], pj.y + d[2]
    if esMuro(nx, ny) or ocupada(nx, ny) then
        if (G.bump_cd or 0) <= 0 then
            sonido.play("bump")
            G.bump_cd = 0.25
        end
        return
    end
    pj.fx, pj.fy = pj.x, pj.y
    pj.x, pj.y = nx, ny
    pj.t, pj.moviendo = 0, true
    G.paso_n = (G.paso_n or 0) + 1
    sonido.play(G.paso_n % 2 == 0 and "paso1" or "paso2")
end
-- SPACE = acción única contextual:
-- dentro del teletransportador con gemas verdes => saltar de fase;
-- en cualquier otro caso => congelar.
local function usarAccion()
  if G.estado ~= "juego" then return end
  local enTele = G.tele
    and G.jugador.x == G.tele.x and G.jugador.y == G.tele.y
  if enTele and not G.tiene_diamante and (G.verdes or 0) > 0 then
    G.verdes = G.verdes - 1
    sonido.play("tele")
    cadenaFaseNueva()
    return
  end
  if (G.hielos or 0) <= 0 then return end
  G.hielos = G.hielos - 1
  G.congelado = CONGELA_T
  sonido.play("congela")
end
local function usarVerde()
if G.estado ~= "juego" then return end
if (G.verdes or 0) <= 0 then return end
if G.tiene_diamante then return end
if not (G.tele and G.jugador.x == G.tele.x and G.jugador.y == G.tele.y) then return end
G.verdes = G.verdes - 1
sonido.play("tele")
cadenaFaseNueva()
end
-- ========================= CÁMARA ============================
local function posPixel(e)
    local t = e.t or 0
    local gx = e.fx + (e.x - e.fx) * t
    local gy = e.fy + (e.y - e.fy) * t
    return (gx - 0.5) * CELDA, (gy - 0.5) * CELDA
end

local function posSegmento(seg, t)
    local gx = seg.fx + (seg.x - seg.fx) * t
    local gy = seg.fy + (seg.y - seg.fy) * t
    return (gx - 0.5) * CELDA, (gy - 0.5) * CELDA
end

function camaraObjetivo()
    local px, py = posPixel(G.jugador)
    local halfW, halfH = VP.w / (2*ZOOM), VP.h / (2*ZOOM)
    local mapW, mapH = MAPA_W * CELDA, MAPA_H * CELDA
    local tx, ty = px, py
    if mapW <= 2*halfW then tx = mapW / 2 else tx = math.min(math.max(tx, halfW), mapW - halfW) end
    if mapH <= 2*halfH then ty = mapH / 2 else ty = math.min(math.max(ty, halfH), mapH - halfH) end
    return tx, ty
end

local function updateCamara(dt)
    G.camX, G.camY = camaraObjetivo()
end
-- ========================= UPDATE ============================
local function updateJugador(dt)
    local pj = G.jugador
    if pj.moviendo then
        pj.t = pj.t + dt / MOVE_T
        if pj.t >= 1 then
            pj.t = 0
            pj.moviendo = false
            pj.fx, pj.fy = pj.x, pj.y
            llegar()
        end
    end
    if not pj.moviendo then
        local dir = nil
        if G.ultima_dir and (G.click_once or love.keyboard.isDown(G.ultima_dir)) then
            dir = G.ultima_dir
        else
            for k in pairs(DIRS) do if love.keyboard.isDown(k) then dir = k break end end
        end
        G.click_once = false
        if dir then intentarMover(dir) end
    end
end

local EN_ESPERA_MIN = 0.08
local EN_ESPERA_MAX = 0.30
function esperaBicho(vel)
    vel = vel or 1

    if math.random() < 0.20 + vel * 0.70 then
        return EN_ESPERA_MIN + math.random() * (EN_ESPERA_MAX - EN_ESPERA_MIN)
    end

    return EN_ESPERA_MIN + math.random() * (EN_ESPERA_MAX - EN_ESPERA_MIN)
        + (1 - vel) * (1.0 + math.random() * 1.5)
end
local EN_FASE_RITMO_MAX = 20
local EN_PROB_RAPIDO = 0.15

local function esperaBicho(vel)
    vel = vel or 1

    -- Cuanto más rápido es el enemigo, más probable que actúe sin pausa
    if math.random() < 0.20 + vel * 0.70 then
        return EN_ESPERA_MIN + math.random() * (EN_ESPERA_MAX - EN_ESPERA_MIN)
    end

    -- Si no, se queda pensando un rato extra antes de decidir
    local espera = EN_ESPERA_MIN + math.random() * (EN_ESPERA_MAX - EN_ESPERA_MIN)
    return espera + (1 - vel) * (1.0 + math.random() * 1.5)
end
local DANO_CONTACTO = 5
local DANO_ATAQUE   = 10
local DANO_CD       = 0.7
local function recibirDano(cant, sfx)
if G.dano_timer and G.dano_timer > 0 then return end
G.vidas = G.vidas - cant
G.flash = 0.25
sonido.play(sfx or "dano")
G.dano_timer = DANO_CD
end
local HAMBRE_TELE = 0.2

local function enRefugio()
    return G.tele and not G.tiene_diamante
        and G.jugador and G.jugador.x == G.tele.x and G.jugador.y == G.tele.y
end
local function moverRueda(e, dt)
e.rumor = (e.rumor or 0) - dt
if e.rumor <= 0 then
e.rumor = 0.9 + math.random() * 0.5
local d = math.abs(e.x - G.jugador.x) + math.abs(e.y - G.jugador.y)
if d <= 6 then sonido.play("rodar", math.max(0.12, 0.55 - d * 0.07)) end
end
if e.moviendo then
e.t = e.t + dt / MOVE_T_RUEDA
if e.t >= 1 then e.t = 0; e.moviendo = false; e.fx, e.fy = e.x, e.y; e.timer = RUEDA_DELAY end
return
end
e.timer = (e.timer or 0) - dt
if e.timer > 0 then return end
local orden = (e.mano == 1)
and {RIGHT[e.dir], e.dir, LEFT[e.dir], OPP[e.dir]}
or  {LEFT[e.dir],  e.dir, RIGHT[e.dir], OPP[e.dir]}
local elegido = nil
for _, d in ipairs(orden) do
local nx, ny = e.x + DV[d][1], e.y + DV[d][2]
if not (esMuro(nx, ny) or solidaParaEnemigo(nx, ny, e)) then elegido = d break end
end
if elegido then
e.fx, e.fy = e.x, e.y
e.x, e.y = e.x + DV[elegido][1], e.y + DV[elegido][2]
e.dir = elegido
e.t, e.moviendo = 0, true
else
e.mano = -e.mano
e.timer = 0.35
end
end
local function updateEnemigos(dt)
if (G.congelado or 0) > 0 then
G.congelado = G.congelado - dt
return
end
    local pj = G.jugador
    local dirs = {{1,0},{-1,0},{0,1},{0,-1}}
for _, e in ipairs(G.enemigos) do
if e.tipo == "rueda" then
moverRueda(e, dt)
elseif e.moviendo then
            e.t = e.t + dt / MOVE_T_EN
            if e.t >= 1 then
                e.t = 0
                e.moviendo = false
                e.fx, e.fy = e.x, e.y
                e.timer = esperaBicho(e.vel)
            end
        else
            e.timer = e.timer - dt
            if e.timer <= 0 then
                local decidido = false
                for i = 4, 2, -1 do
                    local j = math.random(i)
                    dirs[i], dirs[j] = dirs[j], dirs[i]
                end
                for _, d in ipairs(dirs) do
                    local nx, ny = e.x + d[1], e.y + d[2]
                    if esMuro(nx, ny) then
                        -- bloqueado: prueba otra dirección
                    elseif nx == pj.x and ny == pj.y then
                        if not enRefugio() then
                            recibirDano(DANO_ATAQUE)
                        end
                        e.timer = 0.45
                        decidido = true
                        break
                    elseif not solidaParaEnemigo(nx, ny, e) then
                        e.fx, e.fy = e.x, e.y
                        e.x, e.y = nx, ny
                        e.t = 0
                        e.moviendo = true
                        decidido = true
                        break
                    end
                end
                if not decidido then e.timer = 0.2 end
            end
        end
    end
end

function love.update(dt)
    video.update()
audio.update(dt)
if G.estado == "portada" then music.update(dt) return end
if G.estado == "ranking" then music.update(dt) return end
if G.estado == "transicion" then
music.update(dt)
if transicion.actualizar(dt, G) then
local f = G.transicion_al_terminar
G.transicion_al_terminar = nil
if f then f() end
end
return
end
    if G.flash > 0 then G.flash = G.flash - dt end
    if pausa.estaEnPausa() then return end
    if G.estado == "juego" then
        updateJugador(dt)
        updateEnemigos(dt)
        updateSerpientes(dt)
        updatePrismas(dt)
        updateCamara(dt)
local peligro = false
if (G.congelado or 0) <= 0 and not enRefugio() then
for _, e in ipairs(G.enemigos) do
if math.abs(e.x - G.jugador.x) + math.abs(e.y - G.jugador.y) <= RADIO_PELIGRO then peligro = true break end
end
if not peligro then
for _, s in ipairs(G.serpientes or {}) do
for _, seg in ipairs(s.cuerpo or {}) do
if math.abs(seg.x - G.jugador.x) + math.abs(seg.y - G.jugador.y) <= RADIO_PELIGRO then peligro = true break end
end
if peligro then break end
end
end
if not peligro then
for _, p in ipairs(G.prismas or {}) do
if math.abs(p.x - G.jugador.x) <= RADIO_PELIGRO and math.abs(p.y - G.jugador.y) <= RADIO_PELIGRO then peligro = true break end
end
end
end
music.setCombat(peligro)
music.update(dt)
        G.tele_anim = G.tele_anim + dt
        if G.dano_timer > 0 then G.dano_timer = G.dano_timer - dt end
        if (G.bump_cd or 0) > 0 then G.bump_cd = G.bump_cd - dt end
        if not enRefugio() and (G.congelado or 0) <= 0 then
            local golpeado = false
            -- bichos y ruedas
            for _, e in ipairs(G.enemigos) do
                if math.abs(e.x - G.jugador.x) + math.abs(e.y - G.jugador.y) == 1 then
                    if e.tipo == "rueda" then recibirDano(DANO_RUEDA, "chirrido")
                    else recibirDano(DANO_CONTACTO) end
                    golpeado = true
                    break
                end
            end
            -- serpientes
            if not golpeado then
                for _, s in ipairs(G.serpientes or {}) do
                    local hit_s = false
                    for _, seg in ipairs(s.cuerpo) do
                        if math.abs(seg.x - G.jugador.x) + math.abs(seg.y - G.jugador.y) <= 1 then
                            hit_s = true
                            break
                        end
                    end
                    if hit_s then
                        recibirDano(DANO_SERPIENTE, "chirrido")
                        golpeado = true
                        break
                    end
                end
            end
            -- prismas
            if not golpeado then
                for _, p in ipairs(G.prismas or {}) do
                    if math.abs(p.x - G.jugador.x) <= 1 and math.abs(p.y - G.jugador.y) <= 1 then
                        recibirDano(DANO_PRISMA, "chirrido")
                        break
                    end
                end
            end
        end
        if enRefugio() then
            G.vidas = G.vidas - dt * HAMBRE_TELE
        else
            G.oxigeno = G.oxigeno - dt * 1.2
         if G.oxigeno <= 0 then
G.oxigeno = 0
G.vidas = G.vidas - dt * 12
end
            if G.oxigeno < 25 then
                G.aviso_ox = (G.aviso_ox or 0) - dt
                if G.aviso_ox <= 0 then
                    sonido.play("aviso")
                    G.aviso_ox = 1.2
                end
            end
        end
if G.vidas <= 0 then
G.vidas = 0
G.ranking_lista, G.ranking_pos = ranking.guardar(G.fase)
G.estado = "ranking"
music.setMenu(true)
sonido.play("fin")
end
    elseif G.estado == "fase" then
        G.fase_timer = G.fase_timer - dt
        if G.fase_timer <= 0 then
            G.fase = G.fase + 1
            G.estado = "juego"
            generarFase()
            musicaParaFase()
        end
    end
end

-- ========================= DRAW ==============================
local function drawMundo()
    local camX, camY = G.camX, G.camY
    local halfW, halfH = VP.w/(2*ZOOM), VP.h/(2*ZOOM)
    love.graphics.setScissor(VP.x, VP.y, VP.w, VP.h)
    love.graphics.push()
    love.graphics.translate(CX, CY)
    love.graphics.scale(ZOOM, ZOOM)
    love.graphics.translate(-camX, -camY)

    local x0 = math.max(1, math.floor((camX - halfW) / CELDA) + 1)
    local x1 = math.min(MAPA_W, math.ceil((camX + halfW) / CELDA))
    local y0 = math.max(1, math.floor((camY - halfH) / CELDA) + 1)
    local y1 = math.min(MAPA_H, math.ceil((camY + halfH) / CELDA))

    love.graphics.setLineWidth(1 / ZOOM)
    for y = y0, y1 do for x = x0, x1 do
        local wx, wy = (x-1)*CELDA, (y-1)*CELDA
if G.mapa[idx(x,y)] == 1 then
local c = ZX7[G.col_fase or 1]
love.graphics.setColor(c[1], c[2], c[3], 1)
love.graphics.draw(muros[((x*7 + y*13) % #muros) + 1], wx, wy)
        else
            love.graphics.setColor(0.16, 0.18, 0.16, 1)
            love.graphics.rectangle("line", wx, wy, CELDA, CELDA)
        end
     local it = G.items[idx(x,y)]
     if it then
         if it == "diam" then spr(DIAM, PAL_DIAM, wx, wy)
         elseif it == "botella" then spr(BOT, PAL_BOT, wx, wy)
         elseif it == "azul" then spr(DIAM, PAL_DIAZ, wx, wy)
elseif it == "hielo" then spr(HIELO, PAL_HIELO, wx, wy); sprPuntos(PUNTOS_BL, COL_PUNTO_BL, wx, wy)
elseif it == "verde" then spr(VERDE, PAL_VERDE, wx, wy); sprPuntos(PUNTOS_VE, COL_PUNTO_VE, wx, wy)
         elseif it == "corazon" then spr(COR, PAL_COR, wx+1, wy+1)
         end
end
     end end
    -- Teletransportador
    if G.tele then
        local twx, twy = (G.tele.x-1)*CELDA, (G.tele.y-1)*CELDA
        if twx > camX - halfW - CELDA and twx < camX + halfW + CELDA
           and twy > camY - halfH - CELDA and twy < camY + halfH + CELDA then
            local f = G.tele_sprites[math.floor(G.tele_anim * 8) % 3 + 1]
            for _, p in ipairs(f) do
                love.graphics.setColor(p[3][1], p[3][2], p[3][3], 1)
                love.graphics.rectangle("fill", twx + p[1] - 1, twy + p[2] - 1, 1, 1)
            end
        end
    end
    -- Enemigos base (bichos y ruedas)
    for n, e in ipairs(G.enemigos) do
        local ex, ey = posPixel(e)
        if ex > camX - halfW - CELDA and ex < camX + halfW + CELDA
           and ey > camY - halfH - CELDA and ey < camY + halfH + CELDA then
         if e.tipo == "rueda" then
local pat = math.floor(G.tele_anim * 10) % 2 == 0 and RUEDA1 or RUEDA2
spr(pat, PAL_RUEDA, ex - 4, ey - 4, (G.congelado or 0) > 0 and COL_HIELO or nil)
else
local pat = (e.moviendo and math.floor(e.t*2 + n) % 2 == 0) and EN2 or EN1
spr(pat, {X=e.color}, ex - 4, ey - 4, (G.congelado or 0) > 0 and COL_HIELO or nil)
end
        end
    end

    -- Serpientes (de cola a cabeza para que la cabeza quede encima)
    for _, s in ipairs(G.serpientes or {}) do
        for i = #s.cuerpo, 1, -1 do
            local seg = s.cuerpo[i]
            local sx2, sy2 = posSegmento(seg, s.t or 0)
            if sx2 > camX - halfW - CELDA and sx2 < camX + halfW + CELDA
               and sy2 > camY - halfH - CELDA and sy2 < camY + halfH + CELDA then
                local pat
if i == 1 then pat = SERP_HEAD
elseif i == #s.cuerpo then pat = SERP_TAIL
else pat = (math.floor(G.tele_anim * 8) + i) % 2 == 0 and SERP_BODY1 or SERP_BODY2 end
spr(pat, s.pal or PAL_SERP, sx2 - 4, sy2 - 4,
(G.congelado or 0) > 0 and COL_HIELO or nil)
            end
        end
    end

    -- Prismas
    for _, p in ipairs(G.prismas or {}) do
        local px, py = posPixel(p)
        if px > camX - halfW - CELDA and px < camX + halfW + CELDA
           and py > camY - halfH - CELDA and py < camY + halfH + CELDA then
local patp = math.floor(G.tele_anim * 10 + (p.rot or 0)) % 2 == 0 and PRISMA1 or PRISMA2
spr(patp, PAL_PRISMA, px - 4, py - 4, (G.congelado or 0) > 0 and COL_HIELO or nil)
        end
    end

    local px, py = posPixel(G.jugador)
    local pat = (G.jugador.moviendo and math.floor(G.jugador.t*2) % 2 == 0) and JUG2 or JUG1
    spr(pat, PAL_JUG, px - 4, py - 4)

    love.graphics.pop()
    love.graphics.setScissor()
    if G.flash > 0 then
        love.graphics.setColor(1, 0, 0, G.flash * 1.6)
        love.graphics.rectangle("fill", VP.x, VP.y, VP.w, VP.h)
    end
end

local function texto(txt, x, y, px, r, g, b)
    if fp and fp.print then
        fp.print(txt, x, y, px, r, g, b)
    else
        love.graphics.setColor(r or 1, g or 1, b or 1, 1)
        love.graphics.print(txt, x, y)
    end
end
local function centrado(txt, cx, y, px, r, g, b)
    if fp and fp.centrado then
        fp.centrado(txt, cx, y, px, r, g, b)
    else
        texto(txt, cx - #txt * 2 * px, y, px, r, g, b)
    end
end

local function drawHUD()
    spr(COR, PAL_COR, 125, 4)
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", 134, 4, 60, 7)
    local v = G.vidas
    love.graphics.setColor(v > 50 and 0 or 1, v > 50 and 1 or (v > 25 and 1 or 0), 0, 1)
        love.graphics.rectangle("fill", 134, 4, (v/VIDA_MAX)*60, 7)
for k = 1, N_HIELO do
local lit = k <= G.hielos
spr(HIELO, PAL_HIELO, 214 + (k-1)*9, 4, not lit and COL_OFF or nil)
end
for k = 1, N_VERDE do
local lit = k <= (G.verdes or 0)
spr(VERDE, PAL_VERDE, 70 + (k-1)*9, 4, not lit and COL_OFF or nil)
end
spr(DIAM, PAL_DIAZ, 227, 228, not G.tiene_diamante and COL_OFF or nil)   
spr(PLAN, PAL_PLAN, 79, 228)
texto(tostring(G.fase), 89, 229, 1, 1, 1, 1)
spr(BOT, PAL_BOT, 110, 228)
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", 119, 229, 90, 7)
    love.graphics.setColor(0, 0.8, 1, 1)
    love.graphics.rectangle("fill", 119, 229, (G.oxigeno/100)*90, 7)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", VP.x, VP.y, VP.w, VP.h)
end

local function drawOverlays()
    if G.estado == "fin" then
        love.graphics.setColor(0, 0, 0, 0.7); love.graphics.rectangle("fill", 0, 0, 320, 240)
        centrado("FIN DE LA PARTIDA", 160, 105, 2, 1, 0.3, 0.3)
        centrado("PULSA R", 160, 125, 1, 1, 1, 1)
    elseif G.estado == "fase" then
        love.graphics.setColor(0, 0, 0, 0.6); love.graphics.rectangle("fill", 0, 0, 320, 240)
        centrado("FASE COMPLETADA", 160, 112, 2, 0.4, 1, 0.6)
    end
    if pausa.estaEnPausa() then
        pausa.drawOverlay(320, 240)
        centrado("PAUSA", 160, 90, 2, 1, 1, 1)
        centrado("FLECHAS O CLIC MOVER", 160, 112, 1, 1, 1, 1)
             centrado("F PANTALLA COMPLETA", 160, 122, 1, 1, 1, 1)
        centrado("R REINICIAR FASE", 160, 132, 1, 1, 1, 1)
        centrado("M NUEVA PARTIDA", 160, 142, 1, 1, 1, 1)
centrado("ZOOM X "..ZOOM.."  "..VP.nx.."X"..VP.ny, 160, 152, 1, 0.6, 0.6, 0.6)
centrado("0 / 9 MUSICA   , / . SFX", 160, 162, 1, 0.6, 0.6, 0.6)
centrado( "SPACE CONGELA O SALTA FASE ", 160, 172, 1, 0.6, 0.6, 0.6)
    end
end
local function drawPortada()
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, 320, 240)
    if G.portada_img then
        local w, h = G.portada_img:getDimensions()
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(G.portada_img, math.floor((320-w)/2), math.floor((240-h)/2))
    else
        centrado("CAVE PLANET", 160, 70, 4, 0, 0.8, 1)
        centrado("ZOOM", 160, 100, 2, 1, 1, 0)
        spr(JUG1, PAL_JUG, 120, 130)
        spr(EN1, {X={0.3,1,0.3}}, 152, 130)
        spr(DIAM, PAL_DIAM, 184, 130)
    end
    centrado("CAVE PLANET ZOOM", 160, 9, 2, 1, 1, 1)
    if math.floor(love.timer.getTime() * 2) % 2 == 0 then
        centrado("PULSA UNA TECLA", 160, 226, 1, 1, 1, 1)
    end
end
function love.draw()
    video.beginFrame()
    local ok, err = pcall(function()
if G.estado == "portada" then
drawPortada()
elseif G.estado == "transicion" then
transicion.dibujar(G)
elseif G.estado == "ranking" then
drawMundo()
drawHUD()
ranking.dibujar(G)
else
            drawMundo()
            drawHUD()
        drawOverlays()
end
audio.drawOverlay()
end)
    love.graphics.setScissor()
    love.graphics.origin()
    love.graphics.setColor(1, 1, 1, 1)
    video.endFrame()
if not ok then
G.error_draw = err
print("ERROR DE DIBUJO: " .. tostring(err))
else
G.error_draw = nil
end
    if G.error_draw then
        love.graphics.setColor(1, 0.2, 0.2, 1)
        love.graphics.print("ERROR: " .. tostring(G.error_draw), 8, 8)
    end
end

-- ========================= INPUT =============================
function love.keypressed(k)
if audio.keypressed(k) then return end
if G.estado == "portada" then
nuevaPartida()
cadenaIntro()
return
end
if G.estado == "ranking" then
if k == "space" then
nuevaPartida()
cadenaArranque()
end
return
end
if G.estado == "transicion" then
if k == "space" or G.transicion_es_portada then transicion.saltar(G) end
return
end
if pausa.keypressed(k) then return end
    if G.estado == "fin" then
        if k == "r" then nuevaPartida() end
        return
    end
    if DIRS[k] or k == "w" or k == "a" or k == "s" or k == "d" then
        local d = k
        if k == "w" then d = "up" elseif k == "s" then d = "down"
        elseif k == "a" then d = "left" elseif k == "d" then d = "right" end
        G.ultima_dir = d
  elseif k == "space" then
usarAccion()
elseif k == "f" then
video.toggleFullscreen()
elseif k == "1" and MODO_DEV then
    G.oxigeno = 100
    G.vidas = VIDA_MAX
    sonido.play("botella")
elseif k == "2" and MODO_DEV then
    G.piel_dev = not G.piel_dev
    G.piel_acto = nil
    G.semilla_partida = math.random(1, 2000000000)
    actualizarPielMuro()
    print("PIEL DEV:", G.piel_dev, "receta:",
          G.piel_receta and piel_muro.nombre(G.piel_receta) or "base")
elseif k == "3" and MODO_DEV then
    if G.estado == "juego" then
        G.fase = G.fase + 1
        generarFase()
        musicaParaFase()
    end
elseif k == "4" and MODO_DEV then
    if G.estado == "juego" and G.fase > 1 then
        G.fase = G.fase - 1
        generarFase()
        musicaParaFase()
    end
end
end
function love.mousepressed(mx, my, b)
    if G.estado == "portada" then
nuevaPartida()
cadenaIntro()
return
end
    if b ~= 1 or pausa.estaEnPausa() or G.estado ~= "juego" then return end
    if not G.camX then return end
    local ix = (mx - video.offset_x) / video.scale
    local iy = (my - video.offset_y) / video.scale
    if ix < VP.x or ix > VP.x+VP.w or iy < VP.y or iy > VP.y+VP.h then return end
    local wx = G.camX + (ix - CX) / ZOOM
    local wy = G.camY + (iy - CY) / ZOOM
    local dx = math.floor(wx/CELDA) + 1 - G.jugador.x
    local dy = math.floor(wy/CELDA) + 1 - G.jugador.y
    if math.abs(dx) > math.abs(dy) then G.ultima_dir = dx > 0 and "right" or "left"
    else G.ultima_dir = dy > 0 and "down" or "up" end
    G.click_once = true
end

-- ========================= ARRANQUE ==========================
pausa.alReiniciar = function() generarFase() end
pausa.alMenu      = function() nuevaPartida() end
pausa.alActivar    = function() sonido.play("pausa") end
pausa.alDesactivar = function() sonido.play("pausa") end
function love.load()
    video.load()
music.load()
    construirMurosBase()
    vpParaZoom(ZOOM)
G.ancho_base, G.alto_base = 320, 240
G.offset_x, G.offset_y = 0, 0
G.tamano_celda = 1
G.offset_x_pantalla, G.offset_y_pantalla, G.escala_pantalla = 0, 0, 1
G.area_x_inicio, G.area_y_inicio = VP.x + 1, VP.y + 1
G.area_x_fin, G.area_y_fin = VP.x + VP.w, VP.y + VP.h
math.randomseed(os.time())
nuevaPartida()
cadenaArranque()
end

function love.resize(w, h) video.resize(w, h) end
function love.focus(f) pausa.focus(f) end