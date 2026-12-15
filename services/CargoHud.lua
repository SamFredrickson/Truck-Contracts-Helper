local Config = require "tch.common.config"
local TextdrawText = require "tch.common.textdrawtext"
local Hud = {}

-- TextDraw anchors used by the server cargo panel (640x448 coordinates).
-- Verified against the supplied Truck Helper bytecode; never filter by ID ranges.
local anchors = {
    {536,126}, {542,129}, {620,126}, {538,135}, {543,155},
    {543,164}, {544,164}, {542,162}, {585,178}, {585,238},
    {584,220}, {584,199}, {615,199}, {615,198}, {585,142},
    {543,171}, {542,177}, {543,191}, {542,197}, {543,211},
    {542,217}, {543,231}, {542,237}, {538,137}, {511,273}, {560,259}
}
-- Retain the last valid percentage when the server temporarily hides the bar.
local known, fatigueId, fatigue = {}, nil, nil
local applied = false
local disconnected = false
local unloadDeadline, unloadDuration
local initialTons, awaitingInitialTons = nil, false
local FULL_FATIGUE_WIDTH = 81.97200012207
local fields = {
    ["585:142"] = "company", ["585:178"] = "tons",
    ["584:199"] = "cargo", ["585:238"] = "price", ["584:220"] = "documents"
}
local function clean(text)
    return (tostring(text or ""):gsub("~.-~", ""):gsub("{%x+}", ""):gsub("[\r\n]", " "):match("^%s*(.-)%s*$"))
end

local function anchor(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    for _, point in ipairs(anchors) do
        if math.floor(x) == point[1] and math.floor(y) == point[2] then return true end
    end
    return false
end

function Hud.isEnabled()
    local settings = Config.new().data.settings
    return settings.customCargoHud == true and settings.selectedScriptStatus > 0
end

local function readFatigue(width)
    if type(width) ~= "number" or width ~= width or math.abs(width) == math.huge then return end
    fatigue = math.max(0, math.min(100, math.floor(width / FULL_FATIGUE_WIDTH * 100 + 0.5)))
end

local function captureTons(text)
    if not awaitingInitialTons then return end
    local tons = tonumber(clean(text):match("%d+"))
    if tons and tons > 0 then
        initialTons, awaitingInitialTons = tons, false
    end
end

function Hud.clearCargo()
    initialTons, awaitingInitialTons = nil, false
end

function Hud.startCargo()
    initialTons, awaitingInitialTons = nil, true
    for id, point in pairs(known) do
        if point.field == "tons" then
            -- Read the actual server value, not the contract's remaining stock.
            if sampTextdrawIsExists(id) then
                point.text = clean(sampTextdrawGetString(id))
                captureTons(point.text)
            end
        end
    end
end
local function remember(id, x, y, width, text)
    known[id] = { x = x, y = y, hidden = false,
        field = fields[math.floor(x) .. ":" .. math.floor(y)], text = clean(text) }
    if known[id].field == "tons" then captureTons(known[id].text) end
    if math.floor(x) == 543 and math.floor(y) == 164 then
        fatigueId = id
        if width then readFatigue(width) end
    end
end

function Hud.onShow(id, data)
    -- A reused ID must never retain the identity of an older TextDraw.
    known[id] = nil
    if fatigueId == id then fatigueId = nil end
    if disconnected then return end
    if not data.position or not anchor(data.position.x, data.position.y) then return end
    remember(id, data.position.x, data.position.y, data.lineWidth, data.text)
    if Hud.isEnabled() then
        known[id].hidden = true
        data.position.x = -500
        return { id, data }
    end
end

function Hud.onHide(id)
    known[id] = nil
    if fatigueId == id then fatigueId = nil end
end

function Hud.restore()
    for id, point in pairs(known) do
        if point.hidden and sampTextdrawIsExists(id) then
            local x, y = sampTextdrawGetPos(id)
            if x == -500 and math.abs(y - point.y) < 0.1 then
                sampTextdrawSetPos(id, point.x, point.y)
            end
        end
        point.hidden = false
    end
    applied = false
end

function Hud.startUnloading(seconds)
    seconds = tonumber(seconds)
    if not seconds or seconds ~= seconds or seconds <= 0 or seconds == math.huge then
        Hud.stopUnloading()
        return
    end
    unloadDuration, unloadDeadline = seconds, os.time() + seconds
end

function Hud.stopUnloading()
    unloadDeadline, unloadDuration = nil, nil
end

function Hud.getUnloading()
    if not unloadDeadline then return nil end
    local remaining = math.max(0, unloadDeadline - os.time())
    if remaining <= 0 then Hud.stopUnloading(); return nil end
    return { seconds = math.ceil(remaining), progress = math.max(0, math.min(1, 1 - remaining / unloadDuration)) }
end
function Hud.reset()
    Hud.stopUnloading()
    Hud.clearCargo()
    known, fatigueId, fatigue, applied, disconnected = {}, nil, nil, false, false
end

function Hud.disconnect()
    Hud.reset()
    disconnected = true
end

function Hud.update()
    if disconnected then return end
    local enabled = Hud.isEnabled()
    if not enabled then
        Hud.restore()
        return
    end
    if not applied then
        -- One scan on activation also handles loading TCH while the panel is open.
        for id = 0, 2303 do
            if sampTextdrawIsExists(id) then
                local x, y = sampTextdrawGetPos(id)
                if anchor(x, y) then remember(id, x, y) end
            end
        end
        applied = true
    end
    for id, point in pairs(known) do
        if not sampTextdrawIsExists(id) then
            Hud.onHide(id)
        else
            local x, y = sampTextdrawGetPos(id)
            if (point.hidden and x == -500 and math.abs(y - point.y) < 0.1)
            or (not point.hidden and math.abs(x - point.x) < 0.1 and math.abs(y - point.y) < 0.1) then
                if not point.hidden then
                    sampTextdrawSetPos(id, -500, point.y)
                    point.hidden = true
                end
                if point.field then
                    point.text = clean(sampTextdrawGetString(id))
                    if point.field == "tons" then captureTons(point.text) end
                end
                if id == fatigueId then
                    local _, _, width = sampTextdrawGetBoxEnabledColorAndSize(id)
                    readFatigue(width)
                end
            else
                Hud.onHide(id)
            end
        end
    end
end

function Hud.onSetString(id, text)
    if known[id] then
        known[id].text = clean(text)
        if known[id].field == "tons" then captureTons(known[id].text) end
    end
end

function Hud.getData()
    if disconnected or not Hud.isEnabled() then return nil end
    local result, hasData = {}, false
    for _, point in pairs(known) do
        if point.field then
            result[point.field] = TextdrawText.decode(point.text, point.field)
            hasData = true
        end
    end
    result.unloading = Hud.getUnloading()
    if not hasData and not result.unloading then return nil end
    result.fatigue = fatigue
    result.initialTons = initialTons
    return result
end
function Hud.getRadioMessage(kind)
    local data = Hud.getData()
    if not data then return nil end
    if kind == "fatigue" and data.fatigue ~= nil then
        return string.format("/j Усталость: %d проц.", data.fatigue)
    end
    if kind == "unloading" and data.unloading then
        return string.format("/j До разгрузки осталось %d с.", data.unloading.seconds)
    end
    return nil
end
function Hud.getFatigue() return fatigue end

function Hud.fatigueRole()
    if fatigue == nil then return "muted" end
    if fatigue >= 80 then return "error" end
    if fatigue >= 50 then return "warning" end
    return "success"
end

return Hud
