local imgui = require "mimgui"
local Theme = require "tch.gui.themes.theme"
local Scale = require "tch.gui.scale"
local Icons = {}

local function lower(text)
    return (tostring(text or ""):gsub(".", function(c)
        local byte = c:byte()
        if byte >= 192 and byte <= 223 then return string.char(byte + 32) end
        if byte == 168 then return string.char(184) end
        return c:lower()
    end))
end

function Icons.kind(cargo)
    local text = lower(cargo)
    local function has(words)
        for _, word in ipairs(words) do if text:find(word, 1, true) then return true end end
        return false
    end
    if has({"нефт", "oil"}) then return "oil" end
    if has({"угол", "coal"}) then return "coal" end
    if has({"дерев", "древес", "доск", "бревн", "брёвн", "пиломат", "wood", "timber", "lumber", "logs"}) then return "wood" end
    if has({"строймат", "строительн", "кирпич", "цемент", "brick", "cement", "concrete", "building material"}) then return "bricks" end
    return "truck"
end

function Icons.draw(cargo, position)
    local draw = imgui.GetWindowDrawList()
    local function p(x,y) return imgui.ImVec2(position.x + Scale.px(x), position.y + Scale.px(y)) end
    local function tint(role, alpha) return imgui.ColorConvertFloat4ToU32(Theme.color(role, alpha)) end
    local outline, fill = tint("text"), tint("accent", 0.65)
    local thickness = Scale.px(1.3)
    local function line(x1,y1,x2,y2) draw:AddLine(p(x1,y1),p(x2,y2),outline,thickness) end
    local function polygon(vertices, cx, cy)
        for i, vertex in ipairs(vertices) do
            local nextVertex = vertices[i % #vertices + 1]
            draw:AddTriangleFilled(p(cx,cy),p(vertex[1],vertex[2]),p(nextVertex[1],nextVertex[2]),fill)
            line(vertex[1],vertex[2],nextVertex[1],nextVertex[2])
        end
    end
    local kind = Icons.kind(cargo)
    if kind == "oil" then
        polygon({{13,0},{16,5},{20,11},{21,15},{20,19},{17,22},{13,23},{9,22},{6,19},{5,15},{6,11},{10,5}},13,14)
        line(9,14,9,17)
        line(9,17,11,19)
    elseif kind == "coal" then
        polygon({{1,15},{4,10},{10,10},{13,16},{10,22},{3,21}},7,16)
        polygon({{12,13},{16,9},{23,11},{26,17},{22,22},{14,21}},19,16)
        polygon({{7,8},{10,3},{17,2},{21,7},{17,12},{10,12}},14,7)
        line(10,4,13,7)
        line(17,14,21,17)
    elseif kind == "wood" then
        local function log(x,y)
            draw:AddRectFilled(p(x,y),p(x+16,y+7),fill,Scale.px(3))
            line(x,y,x+14,y)
            line(x,y+7,x+14,y+7)
            draw:AddCircle(p(x+15,y+3.5),Scale.px(4),outline,16,thickness)
            draw:AddCircle(p(x+15,y+3.5),Scale.px(1.5),outline,12,Scale.px(1))
        end
        log(2,13)
        log(9,6)
        log(0,3)
    elseif kind == "bricks" then
        local function brick(x,y,w)
            draw:AddRectFilled(p(x,y),p(x+w,y+7),fill,Scale.px(1))
            draw:AddRect(p(x,y),p(x+w,y+7),outline,Scale.px(1),15,thickness)
        end
        brick(1,14,12)
        brick(14,14,12)
        brick(7,6,13)
        line(10,8,17,8)
    else
        draw:AddRectFilled(p(0,4),p(15,16),fill,Scale.px(1))
        draw:AddRect(p(0,4),p(15,16),outline,Scale.px(1),15,thickness)
        line(15,8,21,8)
        line(21,8,25,13)
        line(25,13,25,16)
        line(15,16,25,16)
        line(17,9,17,13)
        line(17,13,24,13)
        draw:AddCircle(p(5,18),Scale.px(2.5),outline,12,thickness)
        draw:AddCircle(p(20,18),Scale.px(2.5),outline,12,thickness)
    end
end

return Icons
