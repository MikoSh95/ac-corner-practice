-- CornerPractice.lua — CSP Lua app for Assetto Corsa 1 (CSP 0.3.x)
-- Watches <Documents>\Assetto Corsa\corner_practice\ for marker.json / command.json
-- written by the Python recorder, then teleports the player car:
--   physics.setCarPosition(0, vec3(pos), dirFromVelocity)
--   physics.setCarVelocity(0, vec3(vel))
-- Both invalidate the current lap (fine for practice).

----------------------------------------------------------------------
-- Minimal JSON (decode/encode) — no external module needed
----------------------------------------------------------------------
local function jsonDecode(txt)
    local pos = 1
    local function skipWs()
        while pos <= #txt and txt:sub(pos, pos):match('%s') do pos = pos + 1 end
    end
    local function parseValue()
        skipWs()
        local c = txt:sub(pos, pos)
        if c == '{' then
            pos = pos + 1
            local t = {}
            skipWs()
            if txt:sub(pos, pos) == '}' then pos = pos + 1 return t end
            while true do
                skipWs()
                local k = parseValue()
                skipWs()
                pos = pos + 1 -- ':'
                t[k] = parseValue()
                skipWs()
                local d = txt:sub(pos, pos)
                pos = pos + 1
                if d == '}' then return t end
            end
        elseif c == '[' then
            pos = pos + 1
            local t = {}
            skipWs()
            if txt:sub(pos, pos) == ']' then pos = pos + 1 return t end
            while true do
                t[#t + 1] = parseValue()
                skipWs()
                local d = txt:sub(pos, pos)
                pos = pos + 1
                if d == ']' then return t end
            end
        elseif c == '"' then
            pos = pos + 1
            local s = {}
            while pos <= #txt do
                local ch = txt:sub(pos, pos)
                if ch == '"' then pos = pos + 1 return table.concat(s) end
                if ch == '\\' then
                    local n = txt:sub(pos + 1, pos + 1)
                    s[#s + 1] = (n == 'n' and '\n') or (n == 't' and '\t') or n
                    pos = pos + 2
                else
                    s[#s + 1] = ch
                    pos = pos + 1
                end
            end
            return table.concat(s)
        else
            local num = txt:match('^%-?%d+%.?%d*[eE]?%-?%d*', pos)
            if num and #num > 0 then pos = pos + #num return tonumber(num) end
            local word = txt:match('^%a+', pos)
            if word and #word > 0 then
                pos = pos + #word
                if word == 'true' then return true end
                if word == 'false' then return false end
                return nil
            end
            return nil
        end
    end
    local ok, v = pcall(parseValue)
    if ok then return v end
    return nil
end

local function jsonEncode(v)
    if type(v) == 'table' then
        if #v > 0 then
            local parts = {}
            for _, x in ipairs(v) do parts[#parts + 1] = jsonEncode(x) end
            return '[' .. table.concat(parts, ',') .. ']'
        end
        local parts = {}
        for k, x in pairs(v) do
            parts[#parts + 1] = jsonEncode(tostring(k)) .. ':' .. jsonEncode(x)
        end
        return '{' .. table.concat(parts, ',') .. '}'
    elseif type(v) == 'number' then
        return string.format('%.6g', v)
    elseif type(v) == 'boolean' then
        return tostring(v)
    end
    return '"' .. tostring(v):gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' end
        if c == '\\' then return '\\\\' end
        return string.format('\\u%04x', c:byte())
    end) .. '"'
end

----------------------------------------------------------------------
-- IPC folder + file helpers
----------------------------------------------------------------------
local ipcDir = ac.getFolder(ac.FolderID.Documents) .. '\\Assetto Corsa\\corner_practice\\'

local function readRaw(name)
    local f = io.open(ipcDir .. name, 'r')
    if not f then return nil end
    local txt = f:read('*a')
    f:close()
    return txt
end

local function readJSON(name)
    local raw = readRaw(name)
    if not raw then return nil end
    return jsonDecode(raw)
end

local function writeJSON(name, tbl)
    local f = io.open(ipcDir .. name, 'w')
    if not f then return false end
    f:write(jsonEncode(tbl))
    f:close()
    return true
end

local function log(msg)
    pcall(ac.log, '[CornerPractice] ' .. msg)
end

----------------------------------------------------------------------
-- State + boot diagnostics
----------------------------------------------------------------------
local lastSeq = -1
local marker = nil
local statusLine = 'starting...'
local pollTimer = 0
local cmdCount = 0
local lastEvent = 'none yet'
local lastMarkerRaw = nil

local bootInfo = {
    loaded = os.date('%H:%M:%S'),
    ipcDir = ipcDir,
    hasSetCarPosition = (physics ~= nil and physics.setCarPosition ~= nil),
    hasSetCarVelocity = (physics ~= nil and physics.setCarVelocity ~= nil),
    hasVec3 = (vec3 ~= nil),
}
log('loaded; ipcDir=' .. ipcDir
    .. ' setCarPosition=' .. tostring(bootInfo.hasSetCarPosition)
    .. ' setCarVelocity=' .. tostring(bootInfo.hasSetCarVelocity))
writeJSON('status.json', bootInfo)
statusLine = 'loaded, watching corner_practice folder'

-- ignore any command left over from a previous session
do
    local cmd = readJSON('command.json')
    if cmd and type(cmd.seq) == 'number' then lastSeq = cmd.seq end
end

local function carSpeedKmh()
    local ok, cs = pcall(ac.getCarState, 0)
    if ok and cs then
        if cs.speedKmh then return cs.speedKmh end
        if cs.speedMs then return cs.speedMs * 3.6 end
    end
    return -1
end

-- gear changes applied shortly AFTER setCarPosition (same-tick gets overridden)
local pendingGear = nil   -- { gear = n, timer = t }
local GEAR_DELAY = 0.25

local function doTeleport(m)
    if not (physics and physics.setCarPosition) then
        return false, 'physics.setCarPosition not available in this CSP build'
    end
    -- engage gear FIRST so the drivetrain isn't in neutral while moving
    if m.gear and physics.engageGear then
        pcall(physics.engageGear, 0, m.gear)
    end
    local pos = vec3(m.pos[1], m.pos[2], m.pos[3])
    -- CSP's dir is the car's BACKWARD axis, so negate the velocity direction.
    -- Fall back to AI-spline alignment when standing still.
    local dir = nil
    if m.vel and (m.vel[1] ~= 0 or m.vel[2] ~= 0 or m.vel[3] ~= 0) then
        dir = vec3(-m.vel[1], -m.vel[2], -m.vel[3]):normalize()
    end
    local ok, err = pcall(physics.setCarPosition, 0, pos, dir)
    if not ok then
        return false, 'setCarPosition error: ' .. tostring(err)
    end
    if m.vel and physics.setCarVelocity then
        pcall(physics.setCarVelocity, 0, vec3(m.vel[1], m.vel[2], m.vel[3]))
    end
    if m.gear and physics.engageGear then
        pendingGear = { gear = m.gear, timer = GEAR_DELAY }
    end
    return true, string.format('teleported to (%.1f, %.1f, %.1f) gear=%s, speed now %.1f km/h',
        m.pos[1], m.pos[2], m.pos[3], tostring(m.gear), carSpeedKmh())
end

local function poll()
    local raw = readRaw('marker.json')
    if raw and raw ~= lastMarkerRaw then
        lastMarkerRaw = raw
        local m = jsonDecode(raw)
        if m then
            marker = m
            lastEvent = os.date('%H:%M:%S') .. ' MARKER SET t='
                .. tostring(m.t) .. 's speed=' .. tostring(m.speedKmh) .. ' km/h'
        end
    end

    local cmd = readJSON('command.json')
    if not cmd then return end
    if cmd.seq ~= lastSeq then
        cmdCount = cmdCount + 1
        lastEvent = os.date('%H:%M:%S') .. ' cmd=' .. tostring(cmd.cmd)
            .. ' seq=' .. tostring(cmd.seq)
    end
    if cmd.cmd == 'teleport' and cmd.seq ~= lastSeq then
        lastSeq = cmd.seq
        marker = marker or readJSON('marker.json')
        if not marker then
            statusLine = 'teleport ignored: no marker.json'
            lastEvent = lastEvent .. ' | NO MARKER'
            return
        end
        local ok, msg = doTeleport(marker)
        statusLine = msg
        lastEvent = lastEvent .. ' | teleport ' .. (ok and 'OK' or 'FAILED')
        log(msg)
        writeJSON('status.json', { seq = cmd.seq, ok = ok, msg = msg,
                                   at = os.date('%H:%M:%S') })
    end
end

function script.update(dt)
    dt = dt or 0
    pollTimer = pollTimer + dt
    if pollTimer >= 0.1 then
        pollTimer = 0
        poll()
    end
    if pendingGear then
        pendingGear.timer = pendingGear.timer - dt
        if pendingGear.timer <= 0 then
            local g = pendingGear.gear
            pendingGear = nil
            local ok, err = pcall(physics.engageGear, 0, g)
            lastEvent = lastEvent .. ' | gear ' .. tostring(g)
                .. ' -> ' .. (ok and 'ok' or tostring(err))
        end
    end
end

function script.windowMain()
    ui.text('Corner Practice  [debug]')
    ui.text('status: ' .. statusLine)
    ui.text('last event: ' .. lastEvent)
    ui.text('commands seen: ' .. cmdCount)
    ui.text('ipc: ' .. ipcDir)
    ui.text('setCarPosition: ' .. tostring(bootInfo.hasSetCarPosition)
        .. '  setCarVelocity: ' .. tostring(bootInfo.hasSetCarVelocity))
    if marker then
        ui.text(string.format('MARKER: t=%.2fs speed=%.1f km/h',
            marker.t or -1, marker.speedKmh or -1))
        ui.text(string.format('  pos: %.1f, %.1f, %.1f',
            marker.pos[1], marker.pos[2], marker.pos[3]))
    else
        ui.text('no marker yet (press F9 in recorder)')
    end
    ui.text('recorder: F9=mark  F10=teleport  F11=clear')
end
