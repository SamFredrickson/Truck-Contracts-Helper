local imgui = require "mimgui"
local encoding = require "encoding"
local Config = require "tch.common.config"
local Hud = require "tch.services.cargohud"
local Theme = require "tch.gui.themes.theme"
local Palette = require "tch.gui.themes.palette"
local Scale = require "tch.gui.scale"
local Number = require "tch.entities.number"
local Window = require "tch.gui.windows.window"
local CargoIcons = require "tch.gui.cargoicons"
local ChatService = require "tch.services.chatservice"
local Message = require "tch.entities.chat.message"
encoding.default = "CP1251"
local u8 = encoding.UTF8

local CargoHud = {}

local function textOr(value, fallback)
    return value and value ~= "" and value or fallback
end

function CargoHud.new(canMove, wantsCursor)
    local self = {}
    local config = Config.new()
    local position, lastScale, lastScreenX, lastScreenY, lastHeight
    local changed = false
    local chatService = ChatService.new()
    local lastShareAt = -math.huge
    local function cursorActive()
        return (type(isCursorActive) == "function" and isCursorActive())
            or (type(sampIsCursorActive) == "function" and sampIsCursorActive())
            or (canMove and canMove()) or false
    end
    local function savePosition()
        if not changed or not position then return end
        local settings = config.data.settings
        local previousX, previousY = settings.cargoHudX, settings.cargoHudY
        settings.cargoHudX, settings.cargoHudY = position.x, position.y
        if not Window.reportSave(config.save()) then
            settings.cargoHudX, settings.cargoHudY = previousX, previousY
        end
        changed = false
    end

    imgui.OnFrame(function()
        local visible = Hud.getData() ~= nil
        if not visible then savePosition() end
        return visible
    end, function(player)
        local data = Hud.getData()
        if not data then return end
        Theme.apply("transparent")
        -- Own the cursor only for an explicit hotkey request; never latch an external cursor.
        local requestedCursor = wantsCursor and wantsCursor() or false
        player.HideCursor = not requestedCursor
        local screenX, screenY = getScreenResolution()
        local size = Scale.windowSize(320, data.unloading and 166 or 124)
        local editing = requestedCursor or cursorActive()
        if not position then
            position = imgui.ImVec2(tonumber(config.data.settings.cargoHudX) or (screenX - size.x - Scale.px(18)),
                tonumber(config.data.settings.cargoHudY) or (screenY * 0.37))
        end
        if lastScale ~= Scale.percent() or lastScreenX ~= screenX or lastScreenY ~= screenY or lastHeight ~= size.y then
            position = Scale.clampPosition(position, size.x, size.y)
            imgui.SetNextWindowPos(position, imgui.Cond.Always)
        end
        lastScale, lastScreenX, lastScreenY = Scale.percent(), screenX, screenY
        lastHeight = size.y
        imgui.SetNextWindowSize(size, imgui.Cond.Always)
        local flags = imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoCollapse
            + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse
            + imgui.WindowFlags.NoNav + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.NoMove
        if not editing then flags = flags + imgui.WindowFlags.NoMouseInputs end
        imgui.PushStyleColor(imgui.Col.WindowBg, Theme.color("bg", Palette.current().light and 0.96 or 0.9))
        imgui.Begin("##TchCargoHud", nil, flags)
        local origin = imgui.GetWindowPos()
        if editing then
            imgui.SetCursorPos(Scale.vec(0, 0))
            imgui.InvisibleButton("##MoveCargoHud", imgui.ImVec2(size.x, Scale.px(36)))
            if imgui.IsItemHovered() then imgui.SetTooltip(u8("Зажмите верхнюю строку и перетащите карточку.")) end
            if imgui.IsItemActive() and imgui.IsMouseDragging(0) then
                local delta = imgui.GetIO().MouseDelta
                origin = Scale.clampPosition(imgui.ImVec2(origin.x + delta.x, origin.y + delta.y), size.x, size.y)
                imgui.SetWindowPosVec2(origin)
            end
            local clamped = Scale.clampPosition(origin, size.x, size.y)
            if position.x ~= clamped.x or position.y ~= clamped.y then changed = true end
            position = clamped
            if origin.x ~= clamped.x or origin.y ~= clamped.y then
                imgui.SetWindowPosVec2(clamped)
                origin = clamped
            end
        end
        local draw = imgui.GetWindowDrawList()
        local padding = Scale.px(14)
        local left, right = origin.x + padding, origin.x + size.x - padding
        local function point(x, y) return imgui.ImVec2(origin.x + Scale.px(x), origin.y + Scale.px(y)) end
        local function tint(role, alpha) return imgui.ColorConvertFloat4ToU32(Theme.color(role, alpha)) end
        local textScale = 1.15
        local fontSize = imgui.GetFontSize() * textScale
        local function measure(value, factor)
            return imgui.CalcTextSize(u8(value)).x * textScale * (factor or 1)
        end
        local function fit(text, width, factor)
            factor = factor or 1
            while #text > 0 and measure(text, factor) > width + Scale.px(0.5) do text = text:sub(1, -2) end
            return u8(text)
        end
        local function text(value, x, y, role, width)
            draw:AddTextFontPtr(imgui.GetFont(), fontSize, imgui.ImVec2(x, origin.y + Scale.px(y)), tint(role), fit(value, width or (right - x)))
        end
        local function shareRow(kind, y, available, tooltip)
            if not editing then return end
            imgui.SetCursorPos(imgui.ImVec2(padding, Scale.px(y)))
            local clicked = imgui.InvisibleButton("##ShareCargo" .. kind, imgui.ImVec2(right - left, Scale.px(38)))
            if imgui.IsItemHovered() then
                draw:AddRectFilled(imgui.ImVec2(left, origin.y + Scale.px(y)),
                    imgui.ImVec2(right, origin.y + Scale.px(y + 38)), tint("accent", 0.1), Scale.px(3))
                imgui.SetTooltip(u8(available and tooltip or "Значение пока недоступно."))
                if available then imgui.SetMouseCursor(imgui.MouseCursor.Hand) end
            end
            if clicked and available then
                local now = localClock()
                if now - lastShareAt >= 1 then
                    local message = Hud.getRadioMessage(kind)
                    if message then
                        chatService.send(Message.new(message))
                        lastShareAt = now
                    end
                end
            end
        end
        draw:AddLine(point(4, 1), imgui.ImVec2(origin.x + size.x - Scale.px(4), origin.y + Scale.px(1)), tint("accent", 0.8), Scale.px(2))
        local tons = data.tons and tonumber(data.tons:match("%d+"))
        local tonsText = tons and (data.initialTons and string.format("%d из %d т", tons, data.initialTons) or (tons .. " т")) or "— т"
        local titleScale = 1.15
        local tonsWidth = measure(tonsText, titleScale)
        local iconCenterX = 26
        local titleCenterY = 15 + fontSize * titleScale / Scale.factor() / 2
        CargoIcons.draw(data.cargo, point(iconCenterX - 13, titleCenterY - 12))
        local cargoX = left + Scale.px(33)
        local cargo = textOr(data.cargo, "Груз")
        draw:AddTextFontPtr(imgui.GetFont(), fontSize * titleScale,
            imgui.ImVec2(cargoX, origin.y + Scale.px(15)), tint("text"),
            fit(cargo, right - tonsWidth - cargoX - Scale.px(8), titleScale))
        draw:AddTextFontPtr(imgui.GetFont(), fontSize * titleScale,
            imgui.ImVec2(right - tonsWidth, origin.y + Scale.px(15)), tint("text"), u8(tonsText))
        local priceNumber = tonumber(((data.price or ""):gsub("[^%d]", "")))
        local price = priceNumber and (Number.new(priceNumber).format(0, "", "") .. " $") or "— $"
        local priceWidth = measure(price)
        -- Align the office symbol to the actual text height at every UI scale.
        local companyIconY = 43 + fontSize / Scale.factor() / 2 - 8.5
        draw:AddRectFilled(point(iconCenterX - 8, companyIconY), point(iconCenterX + 8, companyIconY + 17), tint("accent", 0.18), Scale.px(1))
        draw:AddRect(point(iconCenterX - 8, companyIconY), point(iconCenterX + 8, companyIconY + 17), tint("muted"), Scale.px(1), 15, Scale.px(1.2))
        for row = 0, 1 do
            for column = 0, 1 do
                local x, y = iconCenterX - 5 + column * 7, companyIconY + 3 + row * 5
                draw:AddRectFilled(point(x, y), point(x + 3, y + 2), tint("muted"))
            end
        end
        draw:AddRect(point(iconCenterX - 2, companyIconY + 13), point(iconCenterX + 2, companyIconY + 17), tint("muted"), 0, 15, Scale.px(1))
        text(textOr(data.company, "Компания не указана"), cargoX, 43, "muted", math.max(0, right - priceWidth - cargoX - Scale.px(10)))
        text(price, right - priceWidth, 43, priceNumber and "success" or "muted")
        draw:AddLine(imgui.ImVec2(left, origin.y + Scale.px(68)), imgui.ImVec2(right, origin.y + Scale.px(68)), tint("muted", 0.25))
        shareRow("fatigue", 76, data.fatigue ~= nil, "Нажмите, чтобы сообщить усталость в /j.")
        text("Усталость", left, 80, "muted")
        local fatigue = data.fatigue
        local fatigueText = fatigue and (fatigue .. "%") or "—"
        text(fatigueText, right - measure(fatigueText), 80, Hud.fatigueRole())
        local barMin = imgui.ImVec2(left, origin.y + Scale.px(104))
        local barMax = imgui.ImVec2(right, origin.y + Scale.px(110))
        draw:AddRectFilled(barMin, barMax, tint("button", 0.6), Scale.px(3))
        if fatigue and fatigue > 0 then
            draw:AddRectFilled(barMin, imgui.ImVec2(left + (right-left)*fatigue/100, barMax.y), tint(Hud.fatigueRole()), Scale.px(3))
        end
        if data.unloading then
            shareRow("unloading", 118, true, "Нажмите, чтобы сообщить оставшееся время в /j.")
            text("До разгрузки", left, 122, "muted")
            local remainingText = data.unloading.seconds .. " с"
            text(remainingText, right - measure(remainingText), 122, "accent")
            local progressMin = imgui.ImVec2(left, origin.y + Scale.px(146))
            local progressMax = imgui.ImVec2(right, origin.y + Scale.px(152))
            draw:AddRectFilled(progressMin, progressMax, tint("button", 0.6), Scale.px(3))
            if data.unloading.progress > 0 then
                draw:AddRectFilled(progressMin, imgui.ImVec2(left + (right-left)*data.unloading.progress, progressMax.y), tint("accent"), Scale.px(3))
            end
        end
        imgui.End()
        imgui.PopStyleColor(1)
        if not imgui.IsMouseDown(0) then savePosition() end
    end)
    return self
end

return CargoHud
