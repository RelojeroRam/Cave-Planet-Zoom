-- conf.lua
-- ============================================================
-- CONFIGURACIÓN UNIFICADA PARA PROTOTIPOS
-- Junta: ventana + vídeo escalado + fuente pixel + SISTEMA DE PAUSA
-- ============================================================

local CONFIG = {
    titulo          = "Marte: Colonia Roja",
    ancho_ventana   = 640,
    alto_ventana    = 480,
    ancho_interno   = 320,
    alto_interno    = 240,
    min_ancho       = 320,
    min_alto        = 240,
    resizable       = true,
    vsync           = true,
    consola         = false,

    -- ====== SISTEMA DE PAUSA (empaquetado) ======
    tecla_pausa      = "p",       -- tecla principal de pausa
    tecla_pausa_alt  = "escape",  -- tecla alternativa
    tecla_reiniciar  = "r",       -- reiniciar desde la pausa
    tecla_menu       = "m",       -- volver al menú desde la pausa
    texto_pausa      = "PAUSA",
    pausar_al_perder_foco = false, -- pausa automática si pierdes el foco
-- ====== VOLUMEN (empaquetado) ======
vol_musica        = 0.6,
vol_sfx           = 0.8,
vol_paso          = 0.1,
tecla_mus_subir   = "0",
tecla_mus_bajar   = "9",
tecla_sfx_subir   = ".",
tecla_sfx_bajar   = ",",
}

function love.conf(t)
    t.title              = CONFIG.titulo
    t.window.width       = CONFIG.ancho_ventana
    t.window.height      = CONFIG.alto_ventana
    t.window.minwidth    = CONFIG.min_ancho
    t.window.minheight   = CONFIG.min_alto
    t.window.resizable   = CONFIG.resizable
    t.window.vsync       = CONFIG.vsync
    t.console            = CONFIG.consola
end

-- ============================================================
-- MÓDULO: pausa (reutilizable para futuros proyectos)
-- ============================================================
package.preload["pausa"] = function()
    local pausa = {}
    pausa.activa = false
    pausa.tecla = CONFIG.tecla_pausa
    pausa.tecla_alt = CONFIG.tecla_pausa_alt
    pausa.tecla_reiniciar = CONFIG.tecla_reiniciar
    pausa.tecla_menu = CONFIG.tecla_menu
    pausa.texto = CONFIG.texto_pausa
    pausa.anterior_estado = nil

    -- callbacks opcionales que el juego puede asignar
    pausa.alActivar = nil
    pausa.alDesactivar = nil
    pausa.alReiniciar = nil
    pausa.alMenu = nil

    function pausa.activar()
        if not pausa.activa then
            pausa.activa = true
            if pausa.alActivar then pausa.alActivar() end
        end
    end

    function pausa.desactivar()
        if pausa.activa then
            pausa.activa = false
            if pausa.alDesactivar then pausa.alDesactivar() end
        end
    end

    function pausa.toggle()
        if pausa.activa then pausa.desactivar() else pausa.activar() end
    end

    function pausa.estaEnPausa() return pausa.activa end

    -- retorna true si consumió la tecla
    function pausa.keypressed(k)
        if k == pausa.tecla or k == pausa.tecla_alt then
            pausa.toggle()
            return true
        end
        if pausa.activa then
            if k == pausa.tecla_reiniciar then
                if pausa.alReiniciar then pausa.alReiniciar() end
                pausa.desactivar()
                return true
            end
            if k == pausa.tecla_menu then
                if pausa.alMenu then pausa.alMenu() end
                pausa.desactivar()
                return true
            end
            return true -- bloquea todas las teclas mientras esté en pausa
        end
        return false
    end

    -- overlay oscuro; el juego dibuja sus propios textos encima
    function pausa.drawOverlay(w, h)
        if not pausa.activa then return end
        w = w or love.graphics.getWidth()
        h = h or love.graphics.getHeight()
        love.graphics.setColor(0, 0, 0, 0.55)
        love.graphics.rectangle("fill", 0, 0, w, h)
    end

    -- pausa automática al perder el foco de la ventana
    function pausa.focus(f)
        if CONFIG.pausar_al_perder_foco and not f then
            pausa.activar()
        end
    end

    return pausa
end

-- ============================================================
-- MÓDULO: video (escalado pixel-perfect)
-- ============================================================
package.preload["video"] = function()
    local video = {}
    video.internal_w = CONFIG.ancho_interno
    video.internal_h = CONFIG.alto_interno
    video.canvas    = nil
    video.scale     = 1
    video.offset_x  = 0
    video.offset_y  = 0
    video.window_w  = 0
    video.window_h  = 0

    function video.load()
        love.graphics.setDefaultFilter("nearest", "nearest")
        video.canvas = love.graphics.newCanvas(video.internal_w, video.internal_h)
        video.canvas:setFilter("nearest", "nearest")
        local w, h = love.graphics.getDimensions()
        video.resize(w, h)
    end

    function video.resize(w, h)
        if not w or not h then w, h = love.graphics.getDimensions() end
        video.window_w = w
        video.window_h = h
        local s = math.min(w / video.internal_w, h / video.internal_h)
        if s < 0.25 then s = 0.25 end
        video.scale    = s
        video.offset_x = math.floor((w - video.internal_w * s) / 2)
        video.offset_y = math.floor((h - video.internal_h * s) / 2)
    end

    function video.update()
        local w, h = love.graphics.getDimensions()
        if w ~= video.window_w or h ~= video.window_h then
            video.resize(w, h)
        end
    end

    function video.beginFrame()
        love.graphics.setCanvas(video.canvas)
        love.graphics.origin()
        love.graphics.clear(0, 0, 0, 1)
    end

    function video.endFrame()
        love.graphics.setCanvas()
        love.graphics.origin()
        love.graphics.clear(0, 0, 0, 1)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(video.canvas, video.offset_x, video.offset_y,
                           0, video.scale, video.scale)
    end

    function video.toggleFullscreen()
        local fs = love.window.getFullscreen()
        love.window.setFullscreen(not fs, "desktop")
        local w, h = love.graphics.getDimensions()
        video.resize(w, h)
    end

    return video
end

-- ============================================================
-- MÓDULO: fuente_pixel
-- ============================================================
package.preload["fuente_pixel"] = function()
    local fp = {}
    local GL = {
        A = {".#.","#.#","###","#.#","#.#"},
        B = {"##.","#.#","##.","#.#","##."},
        C = {".##","#..","#..","#..",".##"},
        D = {"##.","#.#","#.#","#.#","##."},
        E = {"###","#..","##.","#..","###"},
        F = {"###","#..","##.","#..","#.."},
        G = {".##","#..","#.#","#.#",".##"},
        H = {"#.#","#.#","###","#.#","#.#"},
        I = {"###",".#.",".#.",".#.","###"},
        J = {"..#","..#","..#","#.#",".#."},
        K = {"#.#","#.#","##.","#.#","#.#"},
        L = {"#..","#..","#..","#..","###"},
        M = {"#...#","##.##","#.#.#","#...#","#...#"},
        N = {"#...#","##..#","#.#.#","#..##","#...#"},
        O = {".##","#.#","#.#","#.#",".##"},
        P = {"##.","#.#","##.","#..","#.."},
        Q = {".##","#.#","#.#",".##","..#"},
        R = {"##.","#.#","##.","#.#","#.#"},
        S = {".##","#..",".##","..#","##."},
        T = {"###",".#.",".#.",".#.",".#."},
        U = {"#.#","#.#","#.#","#.#","###"},
        V = {"#.#","#.#","#.#","#.#",".#."},
        W = {"#...#","#...#","#.#.#","##.##","#...#"},
        X = {"#.#","#.#",".#.","#.#","#.#"},
        Y = {"#.#","#.#",".#.",".#.",".#."},
        Z = {"###","..#",".#.","#..","###"},
        ["0"] = {".##","#.#","#.#","#.#",".##"},
        ["1"] = {".#.","##.",".#.",".#.","###"},
        ["2"] = {"##.","..#",".##","#..","###"},
        ["3"] = {"###","..#",".##","..#","###"},
        ["4"] = {"#.#","#.#","###","..#","..#"},
        ["5"] = {"###","#..","##.","..#","##."},
        ["6"] = {".##","#..","###","#.#",".##"},
        ["7"] = {"###","..#","..#",".#.",".#."},
        ["8"] = {".##","#.#",".##","#.#",".##"},
        ["9"] = {".##","#.#",".##","..#","..#"},
        ["."] = {"...","...","...","...",".#."},
        [","] = {"...","...","...",".#.",".#."},
        [":"] = {"...",".#.","...",".#.","..."},
        ["-"] = {"...","...","###","...","..."},
        ["+"] = {"...",".#.","###",".#.","..."},
        ["="] = {"...","###","...","###","..."},
        ["("] = {".#.","#..","#..","#..",".#."},
        [")"] = {".#.","..#","..#","..#",".#."},
        ["/"] = {"..#","..#",".#.","#..","#.."},
        ["!"] = {".#.",".#.",".#.","...",".#."},
        ["?"] = {"###","..#",".##","...",".#."},
        ["%"] = {"#.#","..#",".#.","#..","#.#"},
        [" "] = {"...","...","...","...","..."},
    }

    local function normalizar(txt)
        txt = tostring(txt)
        return (txt:gsub("á","A"):gsub("é","E"):gsub("í","I")
                   :gsub("ó","O"):gsub("ú","U")
                   :gsub("Á","A"):gsub("É","E"):gsub("Í","I")
                   :gsub("Ó","O"):gsub("Ú","U")
                   :gsub("ñ","N"):gsub("Ñ","N"):upper())
    end

    local function ancho_texto(txt, px)
        local w = 0
        for i = 1, #txt do
            local g = GL[txt:sub(i, i)] or GL[" "]
            w = w + (#g[1] + 1)
        end
        return (w > 0 and (w - 1) or 0) * px
    end

    function fp.ancho(txt, px)
        return ancho_texto(normalizar(txt), px or 1)
    end

    function fp.print(txt, x, y, px, r, g, b)
        txt = normalizar(txt)
        px = px or 1
        if r then love.graphics.setColor(r, g, b, 1) end
        local cx = x
        for i = 1, #txt do
            local gl = GL[txt:sub(i, i)] or GL[" "]
            for fy = 1, 5 do
                local row = gl[fy] or "..."
                for fx = 1, #row do
                    if row:sub(fx, fx) == "#" then
                        love.graphics.rectangle("fill",
                            cx + (fx - 1) * px, y + (fy - 1) * px, px, px)
                    end
                end
            end
            cx = cx + (#gl[1] + 1) * px
        end
    end

    function fp.centrado(txt, cx, y, px, r, g, b)
        txt = normalizar(txt)
        px = px or 1
        fp.print(txt, cx - ancho_texto(txt, px) / 2, y, px, r, g, b)
    end

    return fp
end
-- ============================================================
-- MÓDULO: audio (volumen de música y SFX, persistente)
-- ============================================================
package.preload["audio"] = function()
local audio = {}
audio.musica = CONFIG.vol_musica or 0.6
audio.sfx    = CONFIG.vol_sfx or 0.8
audio.paso   = CONFIG.vol_paso or 0.1
audio.aviso_t = 0
local RUTA = "volumen.cfg"
local function redondear(v)
return math.floor(v * 10 + 0.5) / 10
end
local function cargar()
local ok, txt = pcall(love.filesystem.read, RUTA)
if ok and txt then
for k, v in txt:gmatch("(%w+)=([%d.]+)") do
if k == "musica" then audio.musica = redondear(tonumber(v) or audio.musica)
elseif k == "sfx" then audio.sfx = redondear(tonumber(v) or audio.sfx) end
end
end
end
local function guardar()
pcall(love.filesystem.write, RUTA, "musica=" .. audio.musica .. "\nsfx=" .. audio.sfx .. "\n")
end
local function aplicar()
local okm, music = pcall(require, "music")
if okm and type(music) == "table" then music.master = audio.musica end
local oks, sonido = pcall(require, "sonido")
if oks and type(sonido) == "table" then sonido.master = audio.sfx end
end
local function cambiar(canal, delta)
if canal == "musica" then
audio.musica = redondear(math.min(1, math.max(0, audio.musica + delta)))
else
audio.sfx = redondear(math.min(1, math.max(0, audio.sfx + delta)))
end
aplicar()
guardar()
audio.aviso_t = 1.4
if canal == "sfx" then
local oks, sonido = pcall(require, "sonido")
if oks and type(sonido) == "table" and sonido.play then sonido.play("pausa") end
end
end
function audio.keypressed(k)
if k == CONFIG.tecla_mus_bajar then cambiar("musica", -audio.paso); return true end
if k == CONFIG.tecla_mus_subir then cambiar("musica",  audio.paso); return true end
if k == CONFIG.tecla_sfx_bajar then cambiar("sfx", -audio.paso); return true end
if k == CONFIG.tecla_sfx_subir then cambiar("sfx",  audio.paso); return true end
return false
end
function audio.update(dt)
if audio.aviso_t > 0 then audio.aviso_t = audio.aviso_t - dt end
end
function audio.drawOverlay()
if audio.aviso_t <= 0 then return end
local okf, fp = pcall(require, "fuente_pixel")
if not okf or type(fp) ~= "table" then return end
love.graphics.setColor(0, 0, 0, 0.6)
love.graphics.rectangle("fill", 4, 4, 128, 26)
local function barra(txt, v, y)
fp.print(txt, 8, y, 1, 0.7, 0.7, 0.7)
for i = 1, 10 do
local on = v >= (i - 0.5) / 10
if on then love.graphics.setColor(0, 0.8, 1, 1)
else love.graphics.setColor(0.15, 0.15, 0.18, 1) end
love.graphics.rectangle("fill", 44 + (i - 1) * 8, y, 6, 5)
end
end
barra("MUS", audio.musica, 8)
barra("SFX", audio.sfx, 18)
end
cargar()
aplicar()
return audio
end