-- CornerPractice.lua — CSP Lua app for Assetto Corsa 1 (CSP 0.3.x)
-- Fully self-contained: no external scripts needed.
--   F9  = mark current position/speed/gear as the practice point
--   F10 = teleport back to the marker (position + velocity + gear)
--   F11 = clear the marker
-- The marker is also persisted to
--   <Documents>\Assetto Corsa\corner_practice\marker.json
-- so it survives restarts.

local ipcDir = ac.getFolder(ac.FolderID.Documents) .. '\\Assetto Corsa\\corner_practice\\'

----------------------------------------------------------------------
-- Minimal JSON encode/decode (marker persistence only)
----------------------------------------------------------------------
local function jsonEncode(v)
    if type(v) == 'table' then
        if #v > 0 then
            local p = {}
            for _, x in ipairs(v) do p[#p + 1] = jsonEncode(x) end
            return '[' .. table.concat(p, ',') .. ']'
        end
        local p = {}
        for k, x in pairs(v) do p[#p + 1] = jsonEncode(tostring(k)) .. ':' .. jsonEncode(x) end
        return '{' .. table.concat(p, ',') .. '}'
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
                skipWs(); local k = parseValue(); skipWs(); pos = pos + 1
                t[k] = parseValue(); skipWs()
                local d = txt:sub(pos, pos); pos = pos + 1
                if d == '}' then return t end
            end
        elseif c == '[' then
            pos = pos + 1
            local t = {}
            skipWs()
            if txt:sub(pos, pos) == ']' then pos = pos + 1 return t end
            while true do
                t[#t + 1] = parseValue(); skipWs()
                local d = txt:sub(pos, pos); pos = pos + 1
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
                    s[#s + 1] = ch; pos = pos + 1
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
            end
            return nil
        end
    end
    local ok, v = pcall(parseValue)
    if ok then return v end
    return nil
end

local function saveMarker(m)
    local f = io.open(ipcDir .. 'marker.json', 'w')
    if f then f:write(jsonEncode(m)) f:close() end
end

local function loadMarker()
    local f = io.open(ipcDir .. 'marker.json', 'r')
    if not f then return nil end
    local txt = f:read('*a')
    f:close()
    return jsonDecode(txt)
end

local function loadSettings()
    local f = io.open(ipcDir .. 'settings.json', 'r')
    if not f then return nil end
    local txt = f:read('*a')
    f:close()
    return jsonDecode(txt)
end

local function saveSettings(s)
    local f = io.open(ipcDir .. 'settings.json', 'w')
    if f then f:write(jsonEncode(s)) f:close() end
end

-- user-definable hotkeys (key names from ui.KeyIndex, e.g. F9, G, H...)
local settings = loadSettings() or {}
settings.markKey = settings.markKey or 'F9'
settings.teleportKey = settings.teleportKey or 'F10'
settings.clearKey = settings.clearKey or 'F11'

local function keyIndex(name)
    if type(name) == 'string' and ui.KeyIndex[name] then
        return ui.KeyIndex[name]
    end
    return nil
end

local function log(msg)
    pcall(ac.log, '[CornerPractice] ' .. msg)
end

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local marker = loadMarker()
local statusLine = marker and 'marker loaded from disk' or 'no marker — press F9 on track'
local lastEvent = 'app started ' .. os.date('%H:%M:%S')
-- gear re-engagements scheduled after teleport (position reset drops the gear)
local pendingGears = {}   -- list of { gear = n, timer = t }
local GEAR_DELAYS = { 0.25, 0.8 }

local function playerCar()
    local ok, sim = pcall(ac.getSim)
    if ok and sim and sim.focusedCar and sim.focusedCar >= 0 then
        return sim.focusedCar
    end
    return 0
end

local function carState()
    local ok, cs = pcall(ac.getCar, playerCar())  -- ac.getCar is 0-based (getCarState is 1-based, deprecated)
    if ok then return cs end
    return nil
end

local function doMark()
    local cs = carState()
    if not cs then
        statusLine = 'cannot read car state (on track?)'
        return
    end
    marker = {
        pos = { cs.position.x, cs.position.y, cs.position.z },
        vel = { cs.velocity.x, cs.velocity.y, cs.velocity.z },
        speedKmh = cs.speedKmh,
        gear = tonumber(cs.gear) or 0,
        gas = cs.gas,
        brake = cs.brake,
        setAt = os.date('%Y-%m-%d %H:%M:%S'),
    }
    saveMarker(marker)
    statusLine = string.format('MARKER SET: %.1f km/h, gear %d', cs.speedKmh, cs.gear)
    lastEvent = os.date('%H:%M:%S') .. ' F9 mark @ ' .. string.format('%.1f km/h', cs.speedKmh)
    log(statusLine)
end

local function doTeleport()
    if not marker then
        statusLine = 'no marker — press F9 first'
        return
    end
    if not (physics and physics.setCarPosition) then
        statusLine = 'physics.setCarPosition not available (update CSP to 0.3.x)'
        return
    end
    local cs = carState()
    -- engage gear FIRST so the drivetrain isn't in neutral while moving
    local gear = tonumber(marker.gear) or 0
    if gear ~= 0 and physics.engageGear then
        pcall(physics.engageGear, playerCar(), gear)
    end
    local pos = vec3(marker.pos[1], marker.pos[2], marker.pos[3])
    -- CSP's dir is the car's BACKWARD axis: negate velocity direction
    local dir = nil
    local v = marker.vel
    if v and (v[1] ~= 0 or v[2] ~= 0 or v[3] ~= 0) then
        dir = vec3(-v[1], -v[2], -v[3]):normalize()
    end
    local ok, err = pcall(physics.setCarPosition, playerCar(), pos, dir)
    if not ok then
        statusLine = 'setCarPosition error: ' .. tostring(err)
        return
    end
    if physics.setCarVelocity then
        pcall(physics.setCarVelocity, playerCar(), vec3(v[1], v[2], v[3]))
    end
    if gear ~= 0 and physics.engageGear then
        for _, d in ipairs(GEAR_DELAYS) do
            pendingGears[#pendingGears + 1] = { gear = gear, timer = d }
        end
    end
    local now = carState()
    statusLine = string.format('teleported: %.1f km/h, gear %d (now gear %s, %.1f km/h)',
        marker.speedKmh or -1, gear, now and tostring(now.gear) or '?',
        now and now.speedKmh or -1)
    lastEvent = os.date('%H:%M:%S') .. ' F10 teleport OK'
    log(statusLine)
end

local function doClear()
    marker = nil
    local f = io.open(ipcDir .. 'marker.json', 'w')
    if f then f:write('') f:close() end
    statusLine = 'marker cleared'
    lastEvent = os.date('%H:%M:%S') .. ' F11 clear'
end

function script.update(dt)
    dt = dt or 0
    local mk, tk, ck = keyIndex(settings.markKey), keyIndex(settings.teleportKey), keyIndex(settings.clearKey)
    if mk and ac.isKeyPressed(mk) then doMark() end
    if tk and ac.isKeyPressed(tk) then doTeleport() end
    if ck and ac.isKeyPressed(ck) then doClear() end

    for i = #pendingGears, 1, -1 do
        local pg = pendingGears[i]
        pg.timer = pg.timer - dt
        if pg.timer <= 0 then
            table.remove(pendingGears, i)
            local ok, err = pcall(physics.engageGear, playerCar(), pg.gear)
            lastEvent = os.date('%H:%M:%S') .. ' gear ' .. tostring(pg.gear)
                .. ' -> ' .. (ok and 'ok' or tostring(err))
        end
    end
end

function script.windowMain()
    ui.text('Corner Practice  [debug]')
    ui.text('status: ' .. statusLine)
    ui.text('last event: ' .. lastEvent)
    if marker then
        ui.text(string.format('MARKER: %.1f km/h, gear %s',
            marker.speedKmh or -1, tostring(marker.gear)))
        ui.text(string.format('  pos: %.1f, %.1f, %.1f',
            marker.pos[1], marker.pos[2], marker.pos[3]))
        ui.text('  set at ' .. tostring(marker.setAt))
    else
        ui.text('no marker yet')
    end
    ui.text(string.format('%s=mark   %s=teleport   %s=clear',
        settings.markKey, settings.teleportKey, settings.clearKey))
    ui.text('change keys via the gear icon (settings)')
    ui.text('(wheel buttons: map them with JoyToKey)')
end

function script.windowSettings()
    ui.text('Hotkeys (key names, e.g. F9, G, H, Space):')
    local mk = ui.inputText('Mark', settings.markKey, 0, 64)
    local tk = ui.inputText('Teleport', settings.teleportKey, 0, 64)
    local ck = ui.inputText('Clear', settings.clearKey, 0, 64)
    if mk ~= settings.markKey or tk ~= settings.teleportKey or ck ~= settings.clearKey then
        settings.markKey, settings.teleportKey, settings.clearKey = mk, tk, ck
        saveSettings(settings)
        statusLine = 'hotkeys saved: ' .. mk .. ' / ' .. tk .. ' / ' .. ck
    end
    if not keyIndex(settings.markKey) or not keyIndex(settings.teleportKey) or not keyIndex(settings.clearKey) then
        ui.text('warning: unknown key name (see ui.KeyIndex list)')
    end
end
