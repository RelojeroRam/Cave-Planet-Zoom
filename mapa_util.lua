-- mapa_util.lua ================================================
-- Adaptador de generadores de mapa (mapa_campamentos y futuros)
-- al mapa de celdas de Cave Planet: G.mapa[i] = 1 muro / 0 suelo.
-- API: U.papel(G) | U.talla(G, x0,y0,x1,y1) | U.finalizar(G)
-- Deja en G.suelos la lista de celdas de suelo y en G.spawn el
-- punto de aparición (jugador y teletransportador).
-- ==============================================================
local U = {}

function U.papel(G)
  local w, h = G.mapa_w, G.mapa_h
  G.mapa, G.items = {}, {}
  for i = 1, w * h do G.mapa[i] = 1; G.items[i] = nil end
  G.suelos = {}
  -- límites tallables en celdas (deja un muro de borde)
  G.gen = { x0 = 2, y0 = 2, x1 = w - 1, y1 = h - 1 }
end

local function idxG(G, x, y) return (y - 1) * G.mapa_w + x end

function U.talla(G, x0, y0, x1, y1)
  local b = G.gen
  x0, x1 = math.max(x0, b.x0), math.min(x1, b.x1)
  y0, y1 = math.max(y0, b.y0), math.min(y1, b.y1)
  for y = y0, y1 do
    for x = x0, x1 do
      local i = idxG(G, x, y)
      if G.mapa[i] == 1 then
        G.mapa[i] = 0
        G.suelos[#G.suelos + 1] = {x = x, y = y}
      end
    end
  end
end

function U.finalizar(G)
  local b = G.gen
  if #G.suelos == 0 then   -- red de seguridad: sala mínima central
    local cx, cy = math.floor((b.x0 + b.x1) / 2), math.floor((b.y0 + b.y1) / 2)
    U.talla(G, cx - 2, cy - 2, cx + 2, cy + 2)
  end
  local cx, cy = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2
  local mejor, md = nil, math.huge
  for _, c in ipairs(G.suelos) do
    local d = math.abs(c.x - cx) + math.abs(c.y - cy)
    if d < md then md, mejor = d, c end
  end
  G.spawn = { x = mejor.x, y = mejor.y }
end

return U