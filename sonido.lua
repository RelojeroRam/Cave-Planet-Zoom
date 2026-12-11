-- sonido.lua ==================================================
-- SFX estilo chip (AY-3-8912 / ZX Spectrum 128) sintetizados al cargar:
-- cuadrada + ruido LFSR, 16 niveles de volumen y envolventes a escalones.
-- Uso: local sonido = require("sonido")  /  sonido.cargar()  /  sonido.play("dano")
-- =============================================================
local sonido = {}
sonido.sfx = {}
sonido.master = 1
local SR = 22050   -- sample rate: de sobra para un chip y ligero de memoria
local AY = {0,0.02,0.03,0.045,0.06,0.08,0.11,0.15,
            0.21,0.29,0.40,0.55,0.72,0.86,0.94,1.0}   -- curva log de 16 niveles

local function nivel(v)
    local i = math.floor(v * 15 + 0.5)
    if i < 0 then i = 0 elseif i > 15 then i = 15 end
    return AY[i+1]
end

-- Cada parche = lista de segmentos {t, f0, f1, tipo="sq"|"ns", v0, v1, esc}
local PATCHES = {
    paso1   = {{t=0.06, f0=90,   f1=70,   tipo="ns", v0=0.50, v1=0.15, esc=3}},
    paso2   = {{t=0.06, f0=120,  f1=80,   tipo="ns", v0=0.45, v1=0.12, esc=3}},
    bump    = {{t=0.05, f0=60,   f1=50,   tipo="sq", v0=0.35, v1=0.10, esc=2}},
    diam    = {{t=0.07, f0=1046, f1=1046, tipo="sq", v0=0.50, v1=0.40, esc=2},
               {t=0.10, f0=1568, f1=1568, tipo="sq", v0=0.50, v1=0.05, esc=4}},
    botella = {{t=0.09, f0=300,  f1=900,  tipo="sq", v0=0.40, v1=0.30, esc=3},
               {t=0.05, f0=1200, f1=1400, tipo="sq", v0=0.30, v1=0.05, esc=2}},
    corazon = {{t=0.09, f0=220,  f1=180,  tipo="sq", v0=0.60, v1=0.20, esc=3},
               {t=0.12, f0=330,  f1=294,  tipo="sq", v0=0.50, v1=0.05, esc=4}},
    azul    = {{t=0.07, f0=784,  f1=784,  tipo="sq", v0=0.50, v1=0.35, esc=2},
               {t=0.07, f0=988,  f1=988,  tipo="sq", v0=0.50, v1=0.35, esc=2},
               {t=0.07, f0=1175, f1=1175, tipo="sq", v0=0.50, v1=0.35, esc=2},
               {t=0.16, f0=1568, f1=1568, tipo="sq", v0=0.50, v1=0.05, esc=5}},
    refugio = {{t=0.10, f0=600,  f1=300,  tipo="sq", v0=0.35, v1=0.20, esc=3},
               {t=0.12, f0=300,  f1=600,  tipo="sq", v0=0.20, v1=0.05, esc=3}},
    tele    = {{t=0.30, f0=200,  f1=1600, tipo="sq", v0=0.40, v1=0.40, esc=6},
               {t=0.25, f0=1600, f1=200,  tipo="ns", v0=0.35, v1=0.05, esc=5}},
    dano    = {{t=0.09, f0=220,  f1=110,  tipo="sq", v0=0.70, v1=0.30, esc=3},
               {t=0.12, f0=400,  f1=90,   tipo="ns", v0=0.50, v1=0.05, esc=4}},
    aviso   = {{t=0.08, f0=1200, f1=1200, tipo="sq", v0=0.35, v1=0.30, esc=2},
               {t=0.06, f0=0,    f1=0,    tipo="sq", v0=0,    v1=0,    esc=1},
               {t=0.08, f0=1200, f1=1200, tipo="sq", v0=0.35, v1=0.30, esc=2}},
    fin     = {{t=0.18, f0=392,  f1=392,  tipo="sq", v0=0.50, v1=0.35, esc=3},
               {t=0.18, f0=330,  f1=330,  tipo="sq", v0=0.50, v1=0.35, esc=3},
               {t=0.30, f0=262,  f1=247,  tipo="sq", v0=0.50, v1=0.05, esc=6}},
hielo   = {{t=0.06, f0=1568, f1=1568, tipo="sq", v0=0.40, v1=0.30, esc=2},
{t=0.09, f0=2093, f1=2093, tipo="sq", v0=0.35, v1=0.05, esc=4}},
verde   = {{t=0.07, f0=659,  f1=659,  tipo="sq", v0=0.45, v1=0.30, esc=2},
           {t=0.10, f0=988,  f1=988,  tipo="sq", v0=0.45, v1=0.05, esc=3}},
congela = {{t=0.22, f0=1800, f1=400,  tipo="sq", v0=0.45, v1=0.25, esc=5},
{t=0.18, f0=2400, f1=600,  tipo="sq", v0=0.30, v1=0.05, esc=4}},
chirrido = {{t=0.10, f0=2400, f1=2100, tipo="sq", v0=0.30, v1=0.22, esc=2},
            {t=0.14, f0=2800, f1=1900, tipo="ns", v0=0.30, v1=0.05, esc=4}},
rodar    = {{t=0.12, f0=80,  f1=60,  tipo="ns", v0=0.22, v1=0.05, esc=2}},
    pausa   = {{t=0.05, f0=880,  f1=880,  tipo="sq", v0=0.30, v1=0.10, esc=2}},
}

local function renderizar(segs)
    local n = 0
    for _, s in ipairs(segs) do n = n + math.floor(s.t * SR) end
    local data = love.sound.newSoundData(n, SR, 16, 1)
    local fase, nfase, rnd, nz = 0, 0, 0xACE1, 1
    local pos = 0
    for _, s in ipairs(segs) do
        local ns = math.floor(s.t * SR)
        local esc = s.esc or 4
        for i = 0, ns-1 do
            local u = i / ns
            local ve = s.v0 + (s.v1 - s.v0) * (math.floor(u * esc) / esc)  -- escalones
            local f = s.f0 + (s.f1 - s.f0) * u                              -- slide
            fase = fase + f / SR
            local muestra
            if s.tipo == "ns" then
                nfase = nfase + f / SR
                while nfase >= 1 do                 -- LFSR de 16 bits, taps 0 y 3
                    nfase = nfase - 1
                    local b0 = rnd % 2
                    local b3 = math.floor(rnd / 8) % 2
                    rnd = math.floor(rnd / 2) + ((b0 + b3) % 2) * 32768
                    nz = b0 * 2 - 1
                end
                muestra = nz
            else
                muestra = (fase % 1 < 0.5) and 1 or -1
            end
            data:setSample(pos, muestra * nivel(ve))
            pos = pos + 1
        end
    end
    return love.audio.newSource(data, "static")
end

function sonido.cargar()
    for nombre, segs in pairs(PATCHES) do
        sonido.sfx[nombre] = renderizar(segs)
    end
end

function sonido.play(nombre, vol)
    local base = sonido.sfx[nombre]
    if not base then return end
    local s = base:clone()      -- comparte el buffer: solapes baratos
    s:setVolume((vol or 1) * (sonido.master or 1))
    s:play()
end

return sonido