-- modules/ranking.lua
-- Top-5 de pantallas superadas. Persiste en ranking.txt DENTRO de la
-- carpeta del juego (junto a main.lua), para que puedas verlo y borrarlo.
local ranking = {}
local fuente_pixel = require("modules.fuente_pixel")
local MAX = 5
local function ruta()
    return love.filesystem.getSource() .. "/ranking.txt"
end
local function leer()
    local lista = {}
    local f = io.open(ruta(), "r")
    if f then
        for linea in f:lines() do
            local n = tonumber(linea)
            if n then lista[#lista + 1] = n end
        end
        f:close()
    end
    return lista
end
local function escribir(lista)
    local f = io.open(ruta(), "w")
    if f then
        f:write(table.concat(lista, "\n"))
        f:close()
    end
end
-- Inserta score, ordena descendente SIEMPRE, recorta al top y devuelve
-- (lista, posición) para el resaltado.
function ranking.guardar(score)
    local lista = leer()
    table.insert(lista, score)
    table.sort(lista, function(a, b) return a > b end)
    while #lista > MAX do table.remove(lista) end
    local pos = nil
    for i, v in ipairs(lista) do
        if v == score then pos = i break end
    end
    escribir(lista)
    return lista, pos
end
function ranking.dibujar(G)
    love.graphics.setColor(0, 0, 0, 0.85)
    love.graphics.rectangle("fill", 0, 0, G.ancho_base, G.alto_base)
    local cx = G.ancho_base / 2
fuente_pixel.centrado("RANKING", cx, 40, 4, 0, 0.8, 1)
fuente_pixel.centrado("PANTALLAS", cx, 66, 2, 0.7, 0.7, 0.7)
local y = 92
for i, v in ipairs(G.ranking_lista or {}) do
local c = (i == G.ranking_pos) and {1, 1, 0} or {1, 1, 1}
fuente_pixel.centrado(i .. ". " .. v, cx, y, 2, c[1], c[2], c[3])
y = y + 16
end
end
return ranking