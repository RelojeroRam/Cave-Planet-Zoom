-- music.lua ===================================================
-- Chip-tune cómico y raro para CAVE PLANET ZOOM: jigas, circo,
-- puntillas y theremin. Armónico pero torpe a propósito.
-- API: load / setSystem / setCombat / toggle / update / setPiece / sfx
local music = {}
local SR = 44100      -- antes 22050: el doble de aire arriba y menos aliasing al subir tono
local MAX_ARM = 28    -- tope de armónicos: timbre redondo sin coste de CPU
local PAREJA_FASE   = true   -- cada fase: tema melódico + interludio en bucle sin costuras
local VUELTAS_MEL   = 2      -- vueltas del tema antes de ceder al interludio
local VUELTAS_PERC  = 1      -- vueltas del interludio antes de devolver el tema
local PROB_VARIANTE = 0.40   -- prob. de que el interludio sea bajo+batería del tema en vez de percusión pura
music.pending = {}
music.fadeVol = 0
music.fadePhase = "in"
music.cur = 1
music.next = nil
music.bar = 1
music.step = 0
music.acc = 0
music.combat = false
music.muted = false
music.master = 1
music.keyMidi = 48
music.scale = {0, 2, 4, 5, 7, 9, 10}
music.pieces = nil
-- ============================================================
-- Sintetizador (armónicos aditivos, slides, vibrato, ruido)
-- ============================================================
-- Onda periódica como suma de senos: sin armónicos por encima de
-- Nyquist, sin bordes duros. Es lo que hace que deje de sonar a chip.
local function bl_wave(ph, f, tipo)
  local hmax = math.floor((SR * 0.45) / f)
  if hmax > MAX_ARM then hmax = MAX_ARM end
  if hmax < 1 then hmax = 1 end
  local w = 2 * math.pi * ph
  local v = 0
  if tipo == "cua" then
    for h = 1, hmax, 2 do v = v + math.sin(w * h) / h end
    v = v * 1.2
  elseif tipo == "sie" then
    for h = 1, hmax do
      v = v + math.sin(w * h) / h * ((h % 2 == 1) and 1 or -1)
    end
    v = v * 0.6
  else  -- tri
    local sgn = 1
    for h = 1, hmax, 2 do
      v = v + sgn * math.sin(w * h) / (h * h)
      sgn = -sgn
    end
    v = v * 0.81
  end
  return v
end

local function makeSample(o)
  local n = math.max(16, math.floor(SR * o.dur))
  local data = love.sound.newSoundData(n, SR, 16, 1)
  local f0 = o.f0 or 440
  local f1 = o.f1 or f0
  local atk = o.atk or 0.005
  local rel = o.rel or (o.dur * 0.5)
  local harm = o.harm
  local lp = o.lp                -- paso bajo (Hz); nil = casi sin filtrar
  local hp = o.hp or 0           -- paso alto (Hz)
  local det = o.detune or 0      -- 2º oscilador desafinado: grosor analógico
  local drive = o.drive or 1     -- saturación suave (>1)
  local fase, fase2 = 0, 0
  local buf = {}
  for i = 0, n - 1 do
    local t = i / SR
    local p = t / o.dur
    local f = f0 + (f1 - f0) * p
    if o.vibr and o.vibr > 0 then
      f = f * (1 + o.vibr * math.sin(2 * math.pi * (o.vibf or 6) * t))
    end
    fase = fase + f / SR
    local v
    if o.onda == "rui" then
      v = math.random() * 2 - 1
elseif harm then
v = 0
for _, h in ipairs(harm) do
local m = h.m or h[1] or 1
local a = h.a or h[2] or 1
v = v + math.sin(2 * math.pi * fase * m) * a
end
    else
      local tipo = o.onda or "cua"
      v = bl_wave(fase % 1, f, tipo)
      if det > 0 then
        fase2 = fase2 + (f * (1 + det)) / SR
        v = (v + bl_wave(fase2 % 1, f, tipo) * 0.6) * 0.7
      end
    end
    if o.noise and o.noise > 0 then
      v = v * (1 - o.noise) + (math.random() * 2 - 1) * o.noise
    end
    -- Ataque suavizado y release exponencial: adiós a los clicks
    local env = 1
    if t < atk then local a = t / atk; env = a * a * (3 - 2 * a) end
    local trest = o.dur - t
    if trest < rel then local r = trest / rel; env = env * r * r end
    v = v * env
    if drive ~= 1 then
      v = v * drive
      v = v / (1 + math.abs(v) * 0.35)   -- clip blando, no escalonado
    end
    buf[i] = v
  end
  -- Filtros post: paso bajo de 2 polos (redondea) y paso alto opcional
  local cut = lp or (SR * 0.42)
  if cut < SR * 0.45 then
    local a = 1 - math.exp(-2 * math.pi * cut / SR)
    for _ = 1, 2 do
      local y = 0
      for i = 0, n - 1 do y = y + a * (buf[i] - y); buf[i] = y end
    end
  end
  if hp > 0 then
    local a = 1 - math.exp(-2 * math.pi * hp / SR)
    local y = 0
    for i = 0, n - 1 do
      local x = buf[i]
      y = y + a * (x - y)
      buf[i] = x - y
    end
  end
  -- Normaliza el pico y aplica el vol de la receta (el balance entre
  -- instrumentos lo sigue llevando inst.vol en play(), como siempre)
  local peak = 0
  for i = 0, n - 1 do
    local a = math.abs(buf[i])
    if a > peak then peak = a end
  end
  local g = (peak > 0.0001) and (1 / peak) or 1
  for i = 0, n - 1 do
    local v = buf[i] * g * (o.vol or 0.5)
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    data:setSample(i, v)
  end
  return data
end
local INST = {}
local function buildInstruments()
INST = {
  -- Melódicos: los agudos conservan su carácter, con un brillo domado
  lead   = {data = makeSample({onda = "cua", f0 = 440, dur = 0.30, atk = 0.004, rel = 0.12, lp = 5200, detune = 0.004, vol = 0.40}), base = 69, vol = 0.5},
  piano  = {data = makeSample({harm = {{1,1},{2,0.45},{3,0.22},{4,0.1}}, f0 = 440, dur = 0.18, atk = 0.002, rel = 0.10, lp = 6500, vol = 0.40}), base = 69, vol = 0.5},
  pizz   = {data = makeSample({harm = {{1,1},{2,0.35},{4,0.15}}, f0 = 880, dur = 0.12, atk = 0.001, rel = 0.08, lp = 7500, vol = 0.40}), base = 81, vol = 0.45},
  pluck  = {data = makeSample({harm = {{1,1},{2.7,0.5},{5.4,0.2}}, f0 = 880, dur = 0.45, atk = 0.002, rel = 0.35, lp = 8000, vol = 0.40}), base = 81, vol = 0.4},
  violin = {data = makeSample({harm = {{1,1},{2,0.25}}, f0 = 440, dur = 1.0, atk = 0.09, rel = 0.6, vibr = 0.02, vibf = 5.5, lp = 5200, detune = 0.003, vol = 0.45}), base = 69, vol = 0.5},
  wob    = {data = makeSample({onda = "sie", f0 = 330, dur = 0.5, atk = 0.01, rel = 0.3, vibr = 0.10, vibf = 4, lp = 1900, vol = 0.38}), base = 69, vol = 0.4},
  pad    = {data = makeSample({harm = {{1,1},{3,0.3},{5,0.15}}, f0 = 220, dur = 1.8, atk = 0.25, rel = 1.2, lp = 2600, detune = 0.006, vol = 0.40}), base = 57, vol = 0.5},
  -- Graves: el punto que pedías. Triángulo/sierra limitados en banda,
  -- oscilador desafinado y saturación suave = bajo analógico, no chip
  bass   = {data = makeSample({onda = "tri", f0 = 110, dur = 0.34, atk = 0.006, rel = 0.20, lp = 950, detune = 0.008, drive = 1.4, vol = 0.60}), base = 45, vol = 0.6},
  cello  = {data = makeSample({onda = "sie", f0 = 98, dur = 0.5, atk = 0.012, rel = 0.32, vibr = 0.012, vibf = 5, lp = 2100, detune = 0.004, vol = 0.50}), base = 45, vol = 0.5},
  -- Percusión: ruido SIEMPRE filtrado (hp/lp). Se acabó el "ffff" sucio
  boing  = {data = makeSample({onda = "cua", f0 = 400, f1 = 90, dur = 0.25, atk = 0.002, rel = 0.15, vibr = 0.25, vibf = 7, lp = 2600, vol = 0.5}), base = 57, vol = 0.5},
  spring = {data = makeSample({onda = "cua", f0 = 90, f1 = 500, dur = 0.30, atk = 0.002, rel = 0.18, vibr = 0.15, vibf = 9, lp = 2800, vol = 0.5}), base = 57, vol = 0.5},
  cow    = {data = makeSample({harm = {{1,1},{1.5,0.8},{2.2,0.4}}, f0 = 540, dur = 0.14, atk = 0.001, rel = 0.10, hp = 400, lp = 4200, vol = 0.40}), base = 69, vol = 0.5},
  hat    = {data = makeSample({onda = "rui", dur = 0.06, atk = 0.001, rel = 0.05, hp = 6500, lp = 11000, vol = 0.5}), base = 69, vol = 0.5},
  snare  = {data = makeSample({onda = "tri", f0 = 200, f1 = 160, dur = 0.14, atk = 0.001, rel = 0.10, noise = 0.75, hp = 700, lp = 5500, vol = 0.5}), base = 45, vol = 0.5},
  boom   = {data = makeSample({onda = "tri", f0 = 120, f1 = 42, dur = 0.32, atk = 0.002, rel = 0.24, lp = 300, drive = 1.6, noise = 0.06, vol = 0.6}), base = 45, vol = 0.6},
  tom    = {data = makeSample({onda = "tri", f0 = 195, f1 = 92, dur = 0.24, atk = 0.002, rel = 0.18, lp = 900, vol = 0.5}), base = 45, vol = 0.5},
  crash  = {data = makeSample({onda = "rui", dur = 0.9, atk = 0.002, rel = 0.8, hp = 3800, lp = 11000, vol = 0.35}), base = 69, vol = 0.5},
  wind   = {data = makeSample({onda = "rui", dur = 2.5, atk = 0.8, rel = 1.2, lp = 750, vol = 0.5}), base = 69, vol = 0.5},
  laser  = {data = makeSample({onda = "sie", f0 = 900, f1 = 240, dur = 0.16, atk = 0.002, rel = 0.1, lp = 4500, vol = 0.4}), base = 69, vol = 0.5},
  jumpfx = {data = makeSample({onda = "sie", f0 = 200, f1 = 900, dur = 0.5, atk = 0.01, rel = 0.3, lp = 3800, vol = 0.4}), base = 69, vol = 0.5},
  explode= {data = makeSample({onda = "rui", dur = 0.9, atk = 0.002, rel = 0.7, hp = 60, lp = 1400, drive = 1.5, vol = 0.6}), base = 45, vol = 0.7},
}
end
-- ============================================================
-- Voces sembradas por sistema: cada acto suena "del mismo grupo
-- pero con otros instrumentos prestados"
-- ============================================================
local VOICES = {
lead = {
  function() return {onda = "cua", f0 = 440, dur = 0.30, atk = 0.004, rel = 0.12, lp = 5200, detune = 0.004, vol = 0.40} end,
  function() return {onda = "cua", f0 = 440, dur = 0.24, atk = 0.004, rel = 0.10, vibr = 0.01, vibf = 6, lp = 4700, detune = 0.005, vol = 0.38} end,
  function() return {onda = "sie", f0 = 440, dur = 0.26, atk = 0.004, rel = 0.10, lp = 3600, vol = 0.34} end,
},
piano = {
  function() return {harm = {{1,1},{2,0.45},{3,0.22},{4,0.1}}, f0 = 440, dur = 0.18, atk = 0.002, rel = 0.10, lp = 6500, vol = 0.40} end,
  function() return {harm = {{1,1},{2,0.5},{3,0.18}}, f0 = 440, dur = 0.22, atk = 0.002, rel = 0.14, noise = 0.03, lp = 5200, vol = 0.38} end,
},
pizz = {
  function() return {harm = {{1,1},{2,0.35},{4,0.15}}, f0 = 880, dur = 0.12, atk = 0.001, rel = 0.08, lp = 7500, vol = 0.40} end,
  function() return {harm = {{1,1},{2,0.3}}, f0 = 880, dur = 0.14, atk = 0.001, rel = 0.10, lp = 6000, vol = 0.42} end,
},
pluck = {
  function() return {harm = {{1,1},{2.7,0.5},{5.4,0.2}}, f0 = 880, dur = 0.45, atk = 0.002, rel = 0.35, lp = 8000, vol = 0.40} end,
  function() return {harm = {{1,1},{3.1,0.4}}, f0 = 660, dur = 0.35, atk = 0.002, rel = 0.25, lp = 6500, vol = 0.42} end,
},
violin = {
  function() return {harm = {{1,1},{2,0.25}}, f0 = 440, dur = 1.0, atk = 0.09, rel = 0.6, vibr = 0.02, vibf = 5.5, lp = 5200, detune = 0.003, vol = 0.45} end,
  function() return {harm = {{1,1},{2,0.2},{3,0.08}}, f0 = 440, dur = 0.8, atk = 0.05, rel = 0.5, vibr = 0.03, vibf = 6.5, lp = 4600, detune = 0.004, vol = 0.42} end,
},
wob = {
  function() return {onda = "sie", f0 = 330, dur = 0.5, atk = 0.01, rel = 0.3, vibr = 0.10, vibf = 4, lp = 1900, vol = 0.38} end,
  function() return {onda = "tri", f0 = 330, dur = 0.4, atk = 0.01, rel = 0.25, vibr = 0.14, vibf = 5, lp = 1500, detune = 0.006, vol = 0.40} end,
},
pad = {
  function() return {harm = {{1,1},{3,0.3},{5,0.15}}, f0 = 220, dur = 1.8, atk = 0.25, rel = 1.2, lp = 2600, detune = 0.006, vol = 0.40} end,
  function() return {harm = {{1,1},{2,0.4}}, f0 = 220, dur = 2.0, atk = 0.4, rel = 1.4, lp = 2000, detune = 0.008, vol = 0.38} end,
},
bass = {
  function() return {onda = "tri", f0 = 110, dur = 0.34, atk = 0.006, rel = 0.20, lp = 950, detune = 0.008, drive = 1.4, vol = 0.60} end,
  function() return {onda = "cua", f0 = 110, dur = 0.26, atk = 0.006, rel = 0.16, lp = 700, drive = 1.3, vol = 0.50} end,
},
cello = {
  function() return {onda = "sie", f0 = 98, dur = 0.5, atk = 0.012, rel = 0.32, vibr = 0.012, vibf = 5, lp = 2100, detune = 0.004, vol = 0.50} end,
  function() return {onda = "sie", f0 = 87, dur = 0.6, atk = 0.014, rel = 0.38, vibr = 0.015, vibf = 5.5, lp = 1800, detune = 0.005, vol = 0.48} end,
},
}
local function buildVoices(rng)
for role, variants in pairs(VOICES) do
local old = INST[role]
local opts = variants[rng:random(1, #variants)]()
INST[role] = {
data = makeSample(opts),
base = (old and old.base) or 69,
vol = (old and old.vol) or 0.5,
}
end
end
local ECHO_TAPS = {{0.13, 0.26}, {0.26, 0.10}}
local MEL = {pad = true, lead = true, piano = true, pizz = true,
violin = true, cello = true, bass = true, pluck = true, wob = true}
local MUTE_VOL = 0.2
local function play(name, midi, volMult, delay, raw)
local inst = INST[name]
if not inst then return end
local mute = 1
if not raw and music.combat and MEL[name] then mute = MUTE_VOL end
local function fire(vm)
local src = love.audio.newSource(inst.data, "static")
src:setPitch(math.pow(2, ((midi or inst.base) - inst.base) / 12))
src:setVolume((inst.vol or 0.5) * (vm or 1) * mute * music.fadeVol * (music.master or 1))
src:play()
end
local t0 = delay or 0
if t0 > 0 then
table.insert(music.pending, {t = t0, fn = function() fire(volMult) end})
else
fire(volMult)
end
if raw or not (music.combat and MEL[name]) then
for _, tap in ipairs(ECHO_TAPS) do
table.insert(music.pending, {t = t0 + tap[1],
fn = function() fire((volMult or 1) * tap[2]) end})
end
end
end
-- ============================================================
-- Teoría: escalas raras pero armónicas, progresiones brincadas
-- ============================================================
local SCALES = {
{0, 2, 4, 5, 7, 9, 10},  -- mixolidia: folclórica y sonriente
{0, 1, 4, 5, 7, 8, 10},  -- frigia dominante: klezmer / circo
{0, 2, 4, 6, 7, 9, 11},  -- lidia: soñadora y ligeramente torcida
{0, 2, 3, 5, 7, 8, 11},  -- menor armónica: carnaval
}
local PROGS = {
{1, 4, 5, 4},
{1, 5, 4, 5},
{1, 2, 5, 1},
{1, 6, 5, 4},
}
local function scaleNote(scale, keyMidi, deg, oct)
local idx = ((deg - 1) % 7) + 1
local o = math.floor((deg - 1) / 7) + (oct or 0)
return keyMidi + scale[idx] + 12 * o
end
-- ============================================================
-- Generador: 5 piezas por sistema, sembradas, cómicas
-- ============================================================
local genPercPiece  -- adelantada: los interludios de genPieces la usan antes de su definición

-- Interludio "variante mínima": bajo y batería de la misma progresión
-- y escala del tema, mismo bpm. El tema desnudo, sin melodía encima.
local function genInterludio(rng, p, keyMidi)
  local q = {bpm = p.bpm, loops = 1, bars = {}}
  for bar = 1, 8 do
    local deg = p.degs[bar]
    local ev = {}
    table.insert(ev, {step = 1, inst = "bass", midi = scaleNote(p.sc, keyMidi, deg, 0) - 12, vol = 0.7})
    table.insert(ev, {step = 4, inst = "bass", midi = scaleNote(p.sc, keyMidi, deg, 0) - 12, vol = 0.5})
    if rng:random() < 0.5 then
      table.insert(ev, {step = 5, inst = "bass", midi = scaleNote(p.sc, keyMidi, deg + 4, 0) - 12, vol = 0.45})
    end
    table.insert(ev, {step = 1, inst = "boom", vol = 0.5})
    table.insert(ev, {step = 4, inst = "snare", vol = 0.45})
    for s = 1, 6 do
      if rng:random() < 0.5 then
        table.insert(ev, {step = s, inst = "hat", vol = 0.15 + rng:random() * 0.1})
      end
    end
    if bar % 4 == 2 and rng:random() < 0.4 then table.insert(ev, {step = 3, inst = "cow", vol = 0.3}) end
    if bar % 4 == 0 then table.insert(ev, {step = 6, inst = "crash", vol = 0.25}) end
    table.insert(q.bars, ev)
  end
  return q
end
local function genPieces(rng)
local keyMidi = 45 + rng:random(0, 7)
local out = {key = keyMidi, scale = SCALES[rng:random(1, #SCALES)], list = {}}
local function notaFalsa(midi)   -- el chiste armónico: 8% de nota "equivocada"
if rng:random() < 0.08 then return midi + 1 end
return midi
end
-- Pieza A: JIGA DEL MINERO TORPE (6/8 brincado, oom-pah, boing)
local scA = out.scale
local progA = PROGS[rng:random(#PROGS)]
local jig = {1, 2, 4, 2, 1, 5}   -- contorno de grados de la jiga
local A = {bpm = 96 + rng:random(0, 16), loops = 2, bars = {}}
for bar = 1, 8 do
local deg = progA[(bar - 1) % 4 + 1]
local ev = {}
table.insert(ev, {step = 1, inst = "bass", midi = scaleNote(scA, keyMidi, deg, 0) - 12, vol = 0.8})
table.insert(ev, {step = 4, inst = "piano", midi = scaleNote(scA, keyMidi, deg, 0), vol = 0.16})
table.insert(ev, {step = 4, inst = "piano", midi = scaleNote(scA, keyMidi, deg + 2, 0), vol = 0.14})
table.insert(ev, {step = 4, inst = "piano", midi = scaleNote(scA, keyMidi, deg + 4, 0), vol = 0.14})
for s = 1, 6 do
if rng:random() < 0.75 then
local d = deg + jig[s] - 1
table.insert(ev, {step = s, inst = "lead", midi = notaFalsa(scaleNote(scA, keyMidi, d, 1)), vol = 0.42})
end
end
if rng:random() < 0.5 then   -- trillo de torpeza al arrancar
table.insert(ev, {step = 1, inst = "pizz", midi = scaleNote(scA, keyMidi, deg + 1, 1), vol = 0.3, delay = 0.06})
end
table.insert(ev, {step = 1, inst = "hat", vol = 0.22})
table.insert(ev, {step = 4, inst = "hat", vol = 0.26})
if bar % 2 == 0 then table.insert(ev, {step = 6, inst = "snare", vol = 0.3}) end
if bar % 4 == 0 then table.insert(ev, {step = 5, inst = "boing", vol = 0.5}) end
table.insert(A.bars, ev)
end
-- Pieza B: PUNTILLAS SOSPECHOSAS (silencios, blips, susto)
local scB = SCALES[rng:random(1, #SCALES)]
local B = {bpm = 70 + rng:random(0, 14), loops = 2, bars = {}}
for bar = 1, 8 do
local ev = {}
local deg = (bar % 2 == 1) and 1 or 5
table.insert(ev, {step = 1, inst = "bass", midi = scaleNote(scB, keyMidi, deg, 0) - 12, vol = 0.55})
if rng:random() < 0.5 then
table.insert(ev, {step = 4 + rng:random(0, 1), inst = "pluck",
midi = scaleNote(scB, keyMidi, 8, 1), vol = 0.35})
end
if bar == 1 or bar == 5 then
table.insert(ev, {step = 2, inst = "violin", midi = scaleNote(scB, keyMidi, 3, 1), vol = 0.3})
end
if bar == 3 or bar == 7 then   -- el acorde que no debería estar ahí
table.insert(ev, {step = 1, inst = "piano", midi = scaleNote(scB, keyMidi, 1, 1), vol = 0.5})
table.insert(ev, {step = 1, inst = "piano", midi = scaleNote(scB, keyMidi, 4, 1), vol = 0.45})
table.insert(ev, {step = 1, inst = "crash", vol = 0.2})
end
if rng:random() < 0.15 then
table.insert(ev, {step = 3, inst = "wob", midi = scaleNote(scB, keyMidi, 6, 0), vol = 0.4})
end
table.insert(ev, {step = 6, inst = "hat", vol = 0.12})
table.insert(B.bars, ev)
end
-- Pieza C: CIRCO DE PULPOS (vals klezmer, stop-time con cowbell)
local scC = SCALES[2]
local progC = PROGS[rng:random(#PROGS)]
local C = {bpm = 84 + rng:random(0, 12), loops = 2, bars = {}}
for bar = 1, 8 do
local deg = progC[(bar - 1) % 4 + 1]
local ev = {}
local oom = (rng:random() < 0.10) and 2 or 1   -- tropiezo: el oom cae a destiempo
table.insert(ev, {step = oom, inst = "cello", midi = scaleNote(scC, keyMidi, deg, 0) - 12, vol = 0.55})
table.insert(ev, {step = 3, inst = "piano", midi = scaleNote(scC, keyMidi, deg, 0), vol = 0.18})
table.insert(ev, {step = 5, inst = "piano", midi = scaleNote(scC, keyMidi, deg + 2, 0), vol = 0.16})
if bar % 4 == 0 then   -- stop-time: solo cowbell y boing, el circo contiene la risa
table.insert(ev, {step = 3, inst = "cow", vol = 0.4})
table.insert(ev, {step = 5, inst = "boing", vol = 0.45})
else
if bar % 2 == 1 then
table.insert(ev, {step = 4, inst = "lead", midi = notaFalsa(scaleNote(scC, keyMidi, deg + 4, 1)), vol = 0.4})
else
table.insert(ev, {step = 4, inst = "cello", midi = scaleNote(scC, keyMidi, deg, 0), vol = 0.4})
end
if rng:random() < 0.4 then
table.insert(ev, {step = 1, inst = "lead", midi = scaleNote(scC, keyMidi, deg + 2, 1), vol = 0.35})
end
end
table.insert(C.bars, ev)
end
-- Pieza D: ARPEGIO NERVIOSO (corcheas de chip, bajo caminante)
local scD = SCALES[rng:random(1, #SCALES)]
local arp = {1, 3, 5, 8, 5, 3}
local D = {bpm = 100 + rng:random(0, 20), loops = 2, bars = {}}
for bar = 1, 8 do
local deg = progA[(bar - 1) % 4 + 1]
local ev = {}
table.insert(ev, {step = 1, inst = "bass", midi = scaleNote(scD, keyMidi, deg, 0) - 12, vol = 0.5})
table.insert(ev, {step = 3, inst = "bass", midi = scaleNote(scD, keyMidi, deg + 2, 0) - 12, vol = 0.45})
table.insert(ev, {step = 5, inst = "bass", midi = scaleNote(scD, keyMidi, deg + 4, 0) - 12, vol = 0.45})
for s = 1, 6 do
table.insert(ev, {step = s, inst = "pluck",
midi = notaFalsa(scaleNote(scD, keyMidi, deg + arp[s] - 1, 1)), vol = 0.3})
end
if rng:random() < 0.25 then
table.insert(ev, {step = 6, inst = "pizz", midi = scaleNote(scD, keyMidi, deg + 7, 1), vol = 0.3, delay = 0.05})
end
table.insert(ev, {step = 2, inst = "hat", vol = 0.18})
table.insert(ev, {step = 4, inst = "hat", vol = 0.18})
table.insert(ev, {step = 6, inst = "hat", vol = 0.2})
if bar % 2 == 0 then table.insert(ev, {step = 6, inst = "snare", vol = 0.28}) end
if bar == 8 then table.insert(ev, {step = 5, inst = "spring", vol = 0.5}) end
table.insert(D.bars, ev)
end
-- Pieza E: BALADA DE THEREMIN RARA (lenta, vibrato, campanas)
local scE = SCALES[rng:random(1, #SCALES)]
local E = {bpm = 60 + rng:random(0, 12), loops = 2, bars = {}}
for bar = 1, 8 do
local deg = progC[(bar - 1) % 4 + 1]
local ev = {}
table.insert(ev, {step = 1, inst = "pad", midi = scaleNote(scE, keyMidi, deg, 0), vol = 0.3})
table.insert(ev, {step = 1, inst = "pad", midi = scaleNote(scE, keyMidi, deg + 4, 0), vol = 0.25})
table.insert(ev, {step = 1, inst = "bass", midi = scaleNote(scE, keyMidi, deg, 0) - 12, vol = 0.4})
table.insert(ev, {step = 2, inst = "violin", midi = scaleNote(scE, keyMidi, deg + 2, 1), vol = 0.4})
table.insert(ev, {step = 5, inst = "violin", midi = scaleNote(scE, keyMidi, deg + 4, 1), vol = 0.38})
if rng:random() < 0.4 then
table.insert(ev, {step = 6, inst = "pluck", midi = scaleNote(scE, keyMidi, 8, 2), vol = 0.3})
end
if bar == 1 then table.insert(ev, {step = 1, inst = "wind", vol = 0.5}) end
if bar % 4 == 0 then table.insert(ev, {step = 4, inst = "tom", midi = keyMidi - 12, vol = 0.25}) end
table.insert(E.bars, ev)
end
out.list = {A, B, C, D, E}
-- Grados y escala de cada pieza: el interludio mínimo los necesita
local function degsDe(prog)
  local d = {}
  for bar = 1, 8 do d[bar] = prog[(bar - 1) % 4 + 1] end
  return d
end
A.degs, D.degs = degsDe(progA), degsDe(progA)
C.degs, E.degs = degsDe(progC), degsDe(progC)
B.degs = {}
for bar = 1, 8 do B.degs[bar] = (bar % 2 == 1) and 1 or 5 end
A.sc, B.sc, C.sc, D.sc, E.sc = scA, scB, scC, scD, scE
-- Un interludio por pieza: variante mínima o percusión pura al mismo bpm
out.interludios = {}
for i, p in ipairs(out.list) do
  if rng:random() < PROB_VARIANTE then
    out.interludios[i] = genInterludio(rng, p, keyMidi)
  else
    out.interludios[i] = genPercPiece(rng, p.bpm)
  end
end
return out
end
-- ============================================================
-- Piezas minimalistas: solo percusión + FX (portada y ranking)
-- ============================================================
local PERC_FX = {"boing", "spring", "laser"}
genPercPiece = function(rng, bpm_forzado)
local p = {bpm = bpm_forzado or (84 + rng:random(0, 24)), loops = 4, bars = {}}
  local patron = rng:random(1, 3)
  for bar = 1, 8 do
    local ev = {}
    for s = 1, 6 do
      if patron == 1 then
        if s == 1 or s == 4 then table.insert(ev, {step = s, inst = "boom", vol = 0.5}) end
        if s == 3 or s == 6 then table.insert(ev, {step = s, inst = "snare", vol = 0.4}) end
      elseif patron == 2 then
        if s == 1 or s == 5 then table.insert(ev, {step = s, inst = "boom", vol = 0.5}) end
        if s == 4 then table.insert(ev, {step = s, inst = "snare", vol = 0.45}) end
        if bar % 2 == 0 and s == 6 then table.insert(ev, {step = s, inst = "snare", vol = 0.3}) end
      else
        if s == 1 then table.insert(ev, {step = s, inst = "boom", vol = 0.55}) end
        if s == 3 and bar % 2 == 1 then table.insert(ev, {step = s, inst = "tom", midi = 40 + rng:random(0, 7), vol = 0.4}) end
        if s == 5 then table.insert(ev, {step = s, inst = "snare", vol = 0.4}) end
      end
      if rng:random() < 0.55 then
        table.insert(ev, {step = s, inst = "hat", vol = 0.16 + rng:random() * 0.12})
      end
    end
    if rng:random() < 0.30 then
      table.insert(ev, {step = rng:random(1, 6), inst = PERC_FX[rng:random(1, #PERC_FX)], vol = 0.35})
    end
    if bar % 4 == 3 and rng:random() < 0.5 then
      table.insert(ev, {step = 2, inst = "cow", vol = 0.3})
    end
    if bar % 4 == 0 then table.insert(ev, {step = 6, inst = "crash", vol = 0.25}) end
    table.insert(p.bars, ev)
  end
  return p
end

-- Lista que secuencia ahora mismo: la del menú o la normal
local function piezas()
  if music.menuActivo and music.menuPiezas then return music.menuPiezas end
  return music.pieces
end
-- Pieza que secuencia ahora: menú > interludio > tema
local function piezaActiva()
if music.menuActivo and music.menuPiezas then return music.menuPiezas[music.cur] end
if music.modulo == 2 and music.interludios then return music.interludios[music.cur] end
return music.pieces and music.pieces[music.cur] or nil
end
local function vueltasDe(mod)
return (mod == 1) and VUELTAS_MEL or VUELTAS_PERC
end
-- ============================================================
-- API
-- ============================================================
function music.load()
music.epoch = love.math.random(1, 2147483646)
buildInstruments()
end
function music.setSystem(sys)
local rng = love.math.newRandomGenerator(sys.id * 7919 + 12345 + (music.epoch or 0))
buildVoices(rng)
local g = genPieces(rng)
music.pieces = g.list
music.interludios = g.interludios or {}
music.modulo = 1
music.keyMidi = g.key
music.scale = g.scale
music.modulo = 1
music.cur = 1
music.bar = 1
music.step = 0
music.acc = 0
music.pending = {}
music.fadeVol = 0
music.fadePhase = "in"
end
function music.setCombat(b)
music.combat = b
end
function music.toggle()
music.muted = not music.muted
end
function music.setPiece(i, conFade)
if music.menuActivo then return end
if not music.pieces then return  end
music.cur = ((i - 1) % #music.pieces) + 1
music.modulo = 1
music.pieces[music.cur].loopsLeft = VUELTAS_MEL
music.bar = 1
music.step = 0
music.acc = 0
if conFade then
music.fadeVol = 0
music.fadePhase = "in"
end
end
-- Modo menú (portada / intro / ranking): solo percusión + FX.
-- No toca las piezas normales: el secuenciador simplemente lee otra lista.
function music.setMenu(on)
  if on then
    music.menuActivo = true
    local rng = love.math.newRandomGenerator(love.math.random(1, 2147483646))
    music.menuPiezas = { genPercPiece(rng), genPercPiece(rng) }
  else
    music.menuActivo = false
  end
  music.cur = 1
  music.bar = 1
  music.step = 0
  music.acc = 0
  music.pending = {}
  music.fadeVol = 0
  music.fadePhase = "in"
end
-- ============================================================
-- Secuenciador (6 pasos por compás, 2 por pulso)
-- ============================================================
local function stepDur()
local p = piezaActiva()
if not p then return 0.25 end
return 60 / p.bpm / 2
end
local function combatLayer()
if not music.combat then return end
if music.menuActivo then return end
local s, bar = music.step, music.bar
if s == 1 then
play("boom", music.keyMidi - 12, 0.6)
if bar % 4 == 1 then play("crash", nil, 0.3) end
end
if s == 2 or s == 6 then play("hat", nil, 0.45) end
if s == 4 then play("snare", nil, 0.55) end
if s == 5 and bar % 2 == 0 then play("tom", music.keyMidi - 12, 0.35) end
if s == 3 and bar % 4 == 3 then play("cow", nil, 0.3) end
end
local function advance()
music.step = music.step + 1
if music.step > 6 then
music.step = 1
music.bar = music.bar + 1
local p = piezaActiva()
if p and music.bar > #p.bars then
music.bar = 1
p.loopsLeft = (p.loopsLeft or vueltasDe(music.modulo)) - 1
if p.loopsLeft <= 0 then
if music.menuActivo then
p.loopsLeft = p.loops
music.fadePhase = "out"
music.next = (music.cur % #music.menuPiezas) + 1
elseif PAREJA_FASE and music.interludios and music.interludios[music.cur] then
-- Traspaso al otro módulo de la pareja, en el tiempo fuerte y sin fundido
music.modulo = (music.modulo == 1) and 2 or 1
piezaActiva().loopsLeft = vueltasDe(music.modulo)
else
p.loopsLeft = vueltasDe(music.modulo)   -- bucle cerrado de la misma pieza
end
end
end
end
local p = piezaActiva()
if p and p.bars[music.bar] then
for _, ev in ipairs(p.bars[music.bar]) do
if ev.step == music.step then
play(ev.inst, ev.midi, ev.vol, ev.delay)
end
end
end
combatLayer()
end
function music.update(dt)
for i = #music.pending, 1, -1 do
local pd = music.pending[i]
pd.t = pd.t - dt
if pd.t <= 0 then
pd.fn()
table.remove(music.pending, i)
end
end
local lista = piezas()
if music.muted or not lista then return end
if music.fadePhase == "out" then
music.fadeVol = math.max(0, music.fadeVol - dt / 1.2)
if music.fadeVol == 0 then
music.cur = music.next or ((music.cur % #lista) + 1)
music.bar = 1
music.step = 0
music.acc = 0
music.fadePhase = "in"
end
elseif music.fadePhase == "in" then
music.fadeVol = math.min(1, music.fadeVol + dt / 2)
if music.fadeVol == 1 then
music.fadePhase = nil
end
end
music.acc = music.acc + dt
local sd = stepDur()
local guard = 8
while music.acc >= sd and guard > 0 do
music.acc = music.acc - sd
guard = guard - 1
advance()
end
end
-- ============================================================
-- SFX (inmunes al mudo de combate)
-- ============================================================
function music.sfx(name)
if music.muted or not INST.laser then return end
local k = music.keyMidi
local sc = music.scale
if name == "laser" then
play("laser", nil, 0.6, nil, true)
elseif name == "boom" then
play("explode", nil, 0.8, nil, true)
play("bass", k - 12, 0.7, nil, true)
elseif name == "hit" then
play("snare", nil, 0.6, nil, true)
play("boom", k - 12, 0.4, nil, true)
elseif name == "dock" then
play("piano", k + 12, 0.45, nil, true)
play("piano", k + 12 + sc[3], 0.45, 0.12, true)
play("piano", k + 12 + sc[5], 0.45, 0.24, true)
elseif name == "jump" then
play("jumpfx", nil, 0.7, nil, true)
play("piano", k + 12 + sc[5], 0.3, 0.1, true)
end
end
return music