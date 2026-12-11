local U = require("modules.mapa_util")
local g = {}
g.nombre = "CAMPAMENTOS"

local function solapa(salas, x0, y0, x1, y1)
    for _, s in ipairs(salas) do
        if not (x1 < s[1] or x0 > s[3] or y1 < s[2] or y0 > s[4]) then return true end
    end
    return false
end

function g.generar(G)
    U.papel(G)
local b = G.gen
local cx = math.floor((b.x0 + b.x1) / 2)
local cy = math.floor((b.y0 + b.y1) / 2)
    local salas, centros = {}, {{cx, cy}}   -- el centro encabeza la cadena de pasillos

    for i = 1, math.random(3, 6) do
        local w = math.random(3, 6)
        local h = math.random(3, 5)
        local px, py, ok = 0, 0, false
        for intento = 1, 30 do
px = math.random(b.x0 + 1, math.max(b.x0 + 1, b.x1 - w - 1))
py = math.random(b.y0 + 1, math.max(b.y0 + 1, b.y1 - h - 1))
            if not solapa(salas, px, py, px + w, py + h) then ok = true; break end
        end
        U.talla(G, px, py, px + w, py + h)
        salas[#salas + 1] = {px, py, px + w, py + h}
        centros[#centros + 1] = {px + math.floor(w / 2), py + math.floor(h / 2)}
    end

    -- Pasillos en L en cadena (centro -> sala1 -> sala2 ...): todo queda unido
    for i = 2, #centros do
        local a, b = centros[i - 1], centros[i]
        U.talla(G, math.min(a[1], b[1]), a[2], math.max(a[1], b[1]), a[2])
        U.talla(G, b[1], math.min(a[2], b[2]), b[1], math.max(a[2], b[2]))
    end

    U.finalizar(G)
end
return g