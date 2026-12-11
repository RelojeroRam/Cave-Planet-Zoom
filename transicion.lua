local transicion = {}

-- ============================================================
-- STARFIELD estilo BASIC de Spectrum + PORTADA + INTRO,
-- recortado a la escotilla (área jugable) para que no asome
-- por los lados al escalar la ventana.
-- ============================================================
local T_FASE     = 1.6
local T_TITULO   = 6.0     -- un segundo más para leer la frase (antes 3.0)
local T_APAR_TIT = 0.6
local T_APAR_SUB = 1.7
local T_PORTADA  = 6.0     -- portada al arranque; cualquier tecla la salta

local TITULO = "CAVE PLANET"

-- Banco de subfrases de presentación; en cada intro se sortea una.
local SUBTITULOS = {
    "El universo es una caja de bombones",
    "Solo un planetita más",
    "Donde ningún pico ha picado antes",
    "Traje el oxígeno justo, como siempre",
    "Los pulpos también cantan, a su manera",
    "No toques la serpiente. En serio",
    "Minero espacial: glamour cero, deudas infinitas",
    "El sindicato de astronautas sigue sin responder",
    "La cueva respira. Tú, de momento, también",
    "Cada diamante, una pequeña traición al vacío",
    "Houston, tenemos un problema de liquidez",
    "Pico, pala y un poco de existencialismo",
    "El cosmos no perdona, pero espera",
    "Hoy tampoco hay café en la nave",
    "La geología es paciencia con premio",
    "Solo tú, la piedra y el reloj de oxígeno",
    "Bajo la roca, la fortuna. Y bajo la fortuna, más roca",
    "Respira hondo: aquí el aire se paga",
    "Ningún planeta está demasiado lejos si tienes deudas",
    "El vacío es paciente. Tú no tanto",
}

local subtitulo_actual = SUBTITULOS[1]

local NUM_ESTRELLAS = 120
local VEL           = 0.55

local CYAN = {0, 0.8, 1}
local GRIS = {0.7, 0.7, 0.7}

local estrellas      = {}
local modo           = "fase"
local intro_espera = false
local portada_espera = false
local numero_mostrar = 1
local fuente_num     = nil

local fuente_pixel = require("modules.fuente_pixel")

-- Portada (portada_zx.png); si falta, la portada se autosalta
local portada_img = nil
do
    local ok, img = pcall(love.graphics.newImage, "portada_zx.png")
    if ok and img then
        img:setFilter("nearest", "nearest")
        portada_img = img
    end
end

-- Rectángulo del área jugable en coords base (= la escotilla del juego)
local function rect_area(G)
    local rx = G.offset_x + (G.area_x_inicio - 1) * G.tamano_celda
    local ry = G.offset_y + (G.area_y_inicio - 1) * G.tamano_celda
    local rw = (G.area_x_fin - G.area_x_inicio + 1) * G.tamano_celda
    local rh = (G.area_y_fin - G.area_y_inicio + 1) * G.tamano_celda
    return rx, ry, rw, rh
end

local function nueva_estrella()
    return {
        x = (math.random() * 2 - 1),
        y = (math.random() * 2 - 1),
        z = 1,
    }
end

function transicion.iniciar(G)
    estrellas = {}
    for i = 1, NUM_ESTRELLAS do
        local e = nueva_estrella()
        e.z = math.random() * 0.9 + 0.1
        estrellas[i] = e
    end

    if G.transicion_es_portada then
        modo = "portada"
        numero_mostrar = G.fase_actual or 1
    elseif G.transicion_es_intro then
        modo = "intro"
        numero_mostrar = (G.fase_actual or 1)
        subtitulo_actual = SUBTITULOS[math.random(1, #SUBTITULOS)]   -- sorteo de frase
    else
        modo = "fase"
        numero_mostrar = (G.fase_actual or 1) + 1
    end
intro_espera = (modo == "intro")
portada_espera = (modo == "portada" and portada_img ~= nil)
    G.transicion_timer = 0
    if fuente_num == nil then fuente_num = love.graphics.newFont(40) end
end

function transicion.actualizar(dt, G)
    G.transicion_timer = (G.transicion_timer or 0) + dt

    -- Sin imagen de portada: salta directo a la presentación normal
    if modo == "portada" and portada_img == nil then return true end
    if portada_espera then return false end
    for i = 1, #estrellas do
        local e = estrellas[i]
        e.z = e.z - dt * VEL
        if e.z <= 0.04 then
            estrellas[i] = nueva_estrella()
        end
    end
if modo == "intro" and intro_espera then
if G.transicion_timer >= T_TITULO then G.transicion_timer = T_TITULO - 0.001 end
return false
end
    local total
    if modo == "intro" then total = T_TITULO + T_FASE
    elseif modo == "portada" then total = T_PORTADA
    else total = T_FASE end

    return G.transicion_timer >= total
end

-- SPACE durante la intro/warp: salta directo al final (lo llama main).
function transicion.saltar(G)
if modo == "portada" then
portada_espera = false
G.transicion_timer = T_PORTADA
    elseif modo == "intro" then
        if intro_espera then
intro_espera = false
G.transicion_timer = T_TITULO
else
G.transicion_timer = T_TITULO + T_FASE
end
    else
        G.transicion_timer = T_FASE
    end
end

local function dibujar_estrellas(G, cx, cy, W, H)
    love.graphics.setColor(1, 1, 1, 1)
    for i = 1, #estrellas do
        local e  = estrellas[i]
        local sx = math.floor(cx + (e.x / e.z) * (W * 0.5))
        local sy = math.floor(cy + (e.y / e.z) * (H * 0.5))
        local s  = (e.z < 0.3) and 3 or 2
        love.graphics.rectangle("fill", sx, sy, s, s)
    end
end

local function dibujar_numero(G, cx, cy, n)
    local texto = tostring(n)
    love.graphics.setFont(fuente_num)
    local tw = fuente_num:getWidth(texto)
    local th = fuente_num:getHeight()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.print(texto, cx - tw / 2, cy - th / 2)
end

local function dibujar_titulo(G, cx, cy, t)
    if t < T_APAR_TIT then return end

    -- Título en la fuente pixel: el punto de "juego acabado"
    fuente_pixel.centrado(TITULO, cx, cy - 30, 6, 0, 0.8, 1)

    if t >= T_APAR_SUB then
        fuente_pixel.centrado(subtitulo_actual, cx, cy + 14, 1, GRIS[1], GRIS[2], GRIS[3])
        if math.floor(t * 2) % 2 == 0 then
            local sw = fuente_pixel.ancho(subtitulo_actual, 1)
            love.graphics.setColor(CYAN[1], CYAN[2], CYAN[3], 1)
            love.graphics.rectangle("fill", cx + sw / 2 + 4, cy + 16, 4, 2)
        end
    if intro_espera and math.floor(love.timer.getTime() * 2) % 2 == 0 then
        fuente_pixel.centrado("PULSA SPACE", cx, cy + 40, 1, CYAN[1], CYAN[2], CYAN[3])
    end
    end
end

-- PORTADA: imagen a pantalla completa + texto en la fuente pixel
local function dibujar_portada(G, t)
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, G.ancho_base, G.alto_base)

    if portada_img then
        local s  = math.min(G.ancho_base / portada_img:getWidth(),
                            G.alto_base / portada_img:getHeight())
        local dw = portada_img:getWidth() * s
        local dh = portada_img:getHeight() * s
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(portada_img, (G.ancho_base - dw) / 2, (G.alto_base - dh) / 2, 0, s, s)
    end

-- Rótulo arriba a la derecha, sobre la banda clara: tinta negra con
-- halo blanco que solo asoma donde el dithering es oscuro
local NEGRO = {0, 0, 0}
local HALO = {1, 1, 1}
local function rotulo(txt, x, y, px)
fuente_pixel.print(txt, x - px, y, px, HALO[1], HALO[2], HALO[3])
fuente_pixel.print(txt, x + px, y, px, HALO[1], HALO[2], HALO[3])
fuente_pixel.print(txt, x, y - px, px, HALO[1], HALO[2], HALO[3])
fuente_pixel.print(txt, x, y + px, px, HALO[1], HALO[2], HALO[3])
fuente_pixel.print(txt, x, y, px, NEGRO[1], NEGRO[2], NEGRO[3])
end
local TITULO_PX = 4
local ZOOM_PX   = 3                 -- antes 2: el ZOOM gana cuerpo
local TITULO_Y  = 24
local tw = fuente_pixel.ancho(TITULO, TITULO_PX)
local tx = G.ancho_base - tw - 8
rotulo(TITULO, tx, TITULO_Y, TITULO_PX)
local zw = fuente_pixel.ancho("ZOOM", ZOOM_PX)
local zx = tx + math.floor((tw - zw) / 2)          -- centrado bajo el título
local zy = TITULO_Y + 5 * TITULO_PX + 4            -- 5 filas del glifo + hueco
rotulo("ZOOM", zx, zy, ZOOM_PX)
if math.floor(t * 2) % 2 == 0 then
local pw = fuente_pixel.ancho("PULSA UNA TECLA", 2)
rotulo("PULSA UNA TECLA", (G.ancho_base - pw) / 2, 214, 2)
end
end
function transicion.dibujar(G)
    local t = G.transicion_timer or 0

    if modo == "portada" then
        dibujar_portada(G, t)
        return
    end

    local rx, ry, rw, rh = rect_area(G)
    local cx, cy = rx + rw / 2, ry + rh / 2

    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, G.ancho_base, G.alto_base)

    local scx = math.floor(G.offset_x_pantalla + rx * G.escala_pantalla)
    local scy = math.floor(G.offset_y_pantalla + ry * G.escala_pantalla)
    local scw = math.ceil(rw * G.escala_pantalla)
    local sch = math.ceil(rh * G.escala_pantalla)
    love.graphics.setScissor(scx, scy, scw, sch)

    dibujar_estrellas(G, cx, cy, rw, rh)

    if modo == "fase" then
        dibujar_numero(G, cx, cy, numero_mostrar)
    else
        if t < T_TITULO then
            dibujar_titulo(G, cx, cy, t)
        else
            dibujar_numero(G, cx, cy, numero_mostrar)
        end
    end

    love.graphics.setScissor()

    love.graphics.setColor(0, 1, 1, 1)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", rx, ry, rw, rh)
    love.graphics.setLineWidth(1)
end

return transicion