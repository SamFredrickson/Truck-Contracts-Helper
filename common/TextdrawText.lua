local encoding = require "encoding"
encoding.default = "CP1251"
local TextdrawText = {}

-- Reverse GTA SanLtd/1C font slots, not a change to the Lua file encoding.
-- Slot reference: https://github.com/ziggi/rustext/blob/master/src/converter.cpp
local letters = "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏĞÑÒÓÔÕÖ×ØÙÚÛÜİŞßàáâãäåæçèéêëìíîïğñòóôõö÷øùúûüışÿ"
local sanLtd = {65,128,139,130,131,69,132,136,133,134,75,135,77,72,79,140,80,67,143,89,129,88,137,141,142,138,144,145,146,147,148,149,
    97,151,162,153,154,101,155,159,156,157,107,158,175,174,111,163,112,99,166,121,152,120,160,164,165,161,167,168,169,170,171,172}
local oneC = {65,129,139,136,131,69,132,133,134,135,75,138,77,141,79,140,80,67,84,89,144,88,145,130,142,146,147,148,149,143,128,173,
    97,152,162,159,154,101,155,156,157,158,107,161,109,164,111,163,112,99,116,121,167,120,168,153,165,169,170,171,172,166,151,174}
local function reverse(slots)
    local result = {}
    for i, slot in ipairs(slots) do result[slot] = letters:sub(i,i) end
    return result
end
local maps = { reverse(sanLtd), reverse(oneC) }
local function recode(text, map)
    return (text:gsub(".", function(c) return map[c:byte()] or c end))
end
local function upper(text)
    return (text:gsub(".", function(c)
        local byte = c:byte()
        if byte >= 224 then return string.char(byte - 32) end
        if byte == 184 then return string.char(168) end
        return c:upper()
    end))
end
local recognised = {}
for _, text in ipairs({"ÍÅÔÒÜ", "ÓÃÎËÜ", "ÄÅĞÅÂÎ", "ÄĞÅÂÅÑÈÍÀ", "ÄÎÑÊÈ", "ÑÒĞÎÉÌÀÒÅĞÈÀËÛ", "ÑÒĞÎÈÒÅËÜÍÛÅ ÌÀÒÅĞÈÀËÛ", "ÏĞÎÄÓÊÒÛ", "ÒÎÂÀĞÛ", "ÍÅÒ", "Â ÍÀËÈ×ÈÈ", "ÎÒÑÓÒÑÒÂÓŞÒ", "ÍÅÒ ÃĞÓÇÀ"}) do recognised[text] = true end

local function utf8(text)
    local i, extended = 1, false
    while i <= #text do
        local b = text:byte(i)
        local count = b < 128 and 1 or (b >= 194 and b <= 223 and 2 or (b >= 224 and b <= 239 and 3 or (b >= 240 and b <= 244 and 4 or 0)))
        if count == 0 or i + count - 1 > #text then return false end
        for offset=1,count-1 do local nextByte=text:byte(i+offset);if nextByte<128 or nextByte>191 then return false end end
        if count > 1 then extended = true end
        i = i + count
    end
    return extended
end

function TextdrawText.decode(text, kind)
    if kind == "documents" and text:upper() == "HET" then return "ÍÅÒ" end
    if utf8(text) then
        local ok, decoded = pcall(function() return encoding.UTF8:decode(text) end)
        if ok then return decoded end
    end
    -- Keep normal CP1251 Russian and ordinary Latin company/city names intact.
    if text:find("[\192-\255]") then return text end
    for _, map in ipairs(maps) do
        local decoded = recode(text, map)
        if kind ~= "company" and recognised[upper(decoded)] then return decoded end
    end
    if text:find("[\128-\175]") then return recode(text, maps[1]) end
    return text
end

return TextdrawText
