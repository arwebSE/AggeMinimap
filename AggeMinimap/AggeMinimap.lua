local addonName, addon = ...
local addonVersion = C_AddOns.GetAddOnMetadata(addonName, "Version") or "unknown"
local events = CreateFrame("Frame")
local border
local hookedCluster
local hookedHeader
local hookedMap
local headerUnderneath = false
local settingsWindow
local announced = false
local renderedMap, renderedWidth, renderedHeight, renderedScale
local hiddenQuestRingMap

local function EnabledByDefault(key)
    return type(AggeMinimapDB) ~= "table" or AggeMinimapDB[key] ~= false
end

local function QuestAreaFixEnabled()
    return type(AggeMinimapDB) == "table" and AggeMinimapDB.questAreaFix == true
end

local function ApplyQuestAreaFix(map)
    if not map.SetQuestBlobRingAlpha then return end
    -- Only suppress the decorative ring; keep objective-area fill and pins.
    if QuestAreaFixEnabled() then
        map:SetQuestBlobRingAlpha(0)
        hiddenQuestRingMap = map
    elseif hiddenQuestRingMap == map then
        map:SetQuestBlobRingAlpha(1)
        hiddenQuestRingMap = nil
    end
end
local addonButtonLayouts = setmetatable({}, {__mode = "k"})
local addonButtonScanQueued = false

local function AlignAddonButtons()
    return type(AggeMinimapDB) ~= "table" or AggeMinimapDB.alignAddonButtons ~= false
end

local function GetAddonButtonPadding()
    local library = LibStub and LibStub("LibDBIcon-1.0", true)
    local padding = library and library.radius
    if type(padding) == "number" and padding == padding and math.abs(padding) < math.huge then
        return padding
    end
    return 5 -- LibDBIcon's default distance from the map edge.
end

local function GetVisibleMapSize(map)
    local container = MinimapCluster and MinimapCluster.MinimapContainer
    return (container or map):GetSize()
end

local function PlaceAddonButton(button, layout, map)
    if not layout.x or not layout.y then return end
    if button:IsProtected() then return end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local width, height = GetVisibleMapSize(map)
    if (layout.library and width == height) or (not layout.library and not AlignAddonButtons()) then
        if layout.projected then
            layout.applying = true
            button:ClearAllPoints()
            button:SetPoint("CENTER", map, "CENTER", layout.x, layout.y)
            layout.applying = false
            layout.projected = false
        end
        return
    end
    local padding = GetAddonButtonPadding()
    local halfWidth = width / 2 + padding
    local halfHeight = height / 2 + padding
    if halfWidth <= 0 or halfHeight <= 0 then return end
    local x, y = layout.x, layout.y
    local angle = layout.library and ((button.db and button.db.minimapPos) or button.minimapPos)
    if type(angle) == "number" and angle == angle then
        x, y = math.cos(math.rad(angle)), math.sin(math.rad(angle))
    end
    local divisor = math.max(math.abs(x) / halfWidth, math.abs(y) / halfHeight)
    if divisor <= 0 then return end
    layout.applying = true
    button:ClearAllPoints()
    button:SetPoint("CENTER", map, "CENTER", x / divisor, y / divisor)
    layout.applying = false
    layout.projected = true
end

local function HookAddonButton(button, map)
    if addonButtonLayouts[button] or not button:IsObjectType("Button") or button:IsProtected()
        or button == map.ZoomIn or button == map.ZoomOut then return end
    -- Library buttons need the visible rectangle rather than the square native
    -- canvas. The optional fallback remains limited to draggable addon buttons.
    local name = button:GetName()
    local library = name and name:find("^LibDBIcon") ~= nil
    local visibleWidth, visibleHeight = GetVisibleMapSize(map)
    if library and visibleWidth == visibleHeight then return end
    if not library and (not AlignAddonButtons() or (not button:GetScript("OnDragStart") and not button:GetScript("OnDragStop"))) then return end
    local width, height = button:GetSize()
    if width < 12 or height < 12 or width > 64 or height > 64 or button:GetNumPoints() ~= 1 then return end
    local point, relativeTo, relativePoint, x, y = button:GetPoint(1)
    if point ~= "CENTER" or (relativeTo ~= map and relativeTo ~= "Minimap") or relativePoint ~= "CENTER" then return end
    if type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return end
    local radius = math.sqrt(x * x + y * y)
    if radius < math.min(visibleWidth, visibleHeight) / 2 - 24
        or radius > math.max(visibleWidth, visibleHeight) / 2 + 64 then return end
    local layout = {library = library}
    addonButtonLayouts[button] = layout
    local function Capture(self, point, relativeTo, relativePoint, x, y)
        if layout.applying then return end
        layout.x, layout.y = nil, nil
        layout.projected = false
        if point ~= "CENTER" or (relativeTo ~= map and relativeTo ~= "Minimap") or relativePoint ~= "CENTER"
            or type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return end
        local radius = math.sqrt(x * x + y * y)
        if radius == 0 or radius == math.huge then return end
        layout.x, layout.y = x, y
        PlaceAddonButton(self, layout, map)
    end
    hooksecurefunc(button, "SetPoint", Capture)
    Capture(button, button:GetPoint(1))
end

local function HookAddonButtons(map)
    for _, button in ipairs({map:GetChildren()}) do HookAddonButton(button, map) end
    if MinimapBackdrop then
        for _, button in ipairs({MinimapBackdrop:GetChildren()}) do HookAddonButton(button, map) end
    end
end

local function QueueAddonButtonScan()
    if addonButtonScanQueued then return end
    local function Scan()
        addonButtonScanQueued = false
        if InCombatLockdown() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        elseif Minimap then
            HookAddonButtons(Minimap)
        end
    end
    if C_Timer and C_Timer.After then
        addonButtonScanQueued = true
        C_Timer.After(0, Scan)
    else
        Scan()
    end
end
local function GetNumberSetting(key, default, minimum, maximum)
    local value = type(AggeMinimapDB) == "table" and AggeMinimapDB[key]
    if type(value) ~= "number" or value ~= value then
        return default
    end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end

local minMapDimension, maxMapDimension = 100, 400
local function GetMapDimension(key)
    -- Preserve the old square-size setting when upgrading an existing profile.
    local legacySize = GetNumberSetting("size", 200, minMapDimension, maxMapDimension)
    return GetNumberSetting(key, legacySize, minMapDimension, maxMapDimension)
end

local function IsAspectLinked()
    return type(AggeMinimapDB) ~= "table" or AggeMinimapDB.linkAspect ~= false
end

local function SetMapDimension(key, value)
    local width, height = GetMapDimension("width"), GetMapDimension("height")
    local minimum, maximum = minMapDimension, maxMapDimension
    local function Round(number) return math.max(minimum, math.min(maximum, math.floor(number + 0.5))) end
    if IsAspectLinked() then
        local ratio = AggeMinimapDB.aspectRatio
        if type(ratio) ~= "number" or ratio ~= ratio or ratio < minimum / maximum or ratio > maximum / minimum then
            ratio = width / height
        end
        AggeMinimapDB.aspectRatio = ratio
        -- Limit both dimensions together so the linked ratio survives the bounds.
        if key == "width" then
            width = math.max(math.max(minimum, minimum * ratio), math.min(math.min(maximum, maximum * ratio), value))
            height = width / ratio
        else
            height = math.max(math.max(minimum, minimum / ratio), math.min(math.min(maximum, maximum / ratio), value))
            width = height * ratio
        end
    elseif key == "width" then
        width = value
    else
        height = value
    end
    AggeMinimapDB.width, AggeMinimapDB.height = Round(width), Round(height)
end

local minSpacing, maxSpacing = -80, 40
local function GetSpacing()
    return GetNumberSetting("spacing", 0, minSpacing, maxSpacing)
end

local function GetDayNightSize()
    return GetNumberSetting("dayNightSize", 100, 50, 150)
end

local sunCorners = {"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}
local zoomSides = {"LEFT", "RIGHT", "TOP", "BOTTOM"}
local function GetPositionSetting(key, choices, default)
    local value = type(AggeMinimapDB) == "table" and AggeMinimapDB[key]
    for _, choice in ipairs(choices) do
        if value == choice then
            return value
        end
    end
    return default
end

local clampX, clampTop, clampBottom = 0, 0, 0
local function ApplyCanvasClamp(cluster)
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    cluster:SetClampRectInsets(-clampX, clampX, clampTop, -clampBottom)
end

local refreshTerrain, terrainMode, indoorBackground
local function IsSeparateTerrainActive()
    if terrainMode ~= "outdoor" then return false end
    local width, height = GetVisibleMapSize(Minimap)
    return width > height
end

local function WatchTerrainPins(pins)
    if addon and addon.WatchTerrainPins and pins and pins.Minimap == Minimap then
        addon.WatchTerrainPins(pins, IsSeparateTerrainActive)
    end
end

local function ApplyLayout()
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local cluster = MinimapCluster
    local container = cluster and cluster.MinimapContainer
    local map = Minimap
    if not container or not map or not cluster.SetFixedSize then
        return
    end

    local spacing = GetSpacing()
    ApplyQuestAreaFix(map)
    local scale = container:GetScale()
    local width = GetMapDimension("width")
    local height = GetMapDimension("height")
    if not scale or scale <= 0 or width <= 0 or height <= 0 then
        return
    end
    -- The stock container includes room for circular art outside the map.
    -- Fit it to the map, then size the Edit Mode frame explicitly.
    local useVisibleCanvas = terrainMode ~= nil and width > height
    local canvasSize = useVisibleCanvas and height or math.max(width, height)
    local cropX, cropY = math.max(0, (canvasSize - width) / 2), (canvasSize - height) / 2
    -- Native markers and pings also need a square canvas. On wide terrain,
    -- the shorter side keeps that canvas centered and on-screen.
    map:SetSize(canvasSize, canvasSize)
    container:SetSize(width, height)
    local showIndoorBackground = useVisibleCanvas and terrainMode == "indoor"
    if showIndoorBackground and not indoorBackground then
        indoorBackground = container:CreateTexture(nil, "BACKGROUND")
        indoorBackground:SetAllPoints(container)
        indoorBackground:SetColorTexture(0, 0, 0, 1)
    end
    if indoorBackground then
        if showIndoorBackground then indoorBackground:Show() else indoorBackground:Hide() end
    end
    local span = useVisibleCanvas and 256 or math.floor(math.min(width, height) / canvasSize * 128 + 0.5) * 2
    local mask = span == 256 and "Square.tga" or ("Masks\\" .. (width > height and "W" or "T") .. span .. ".tga")
    map:SetMaskTexture("Interface\\AddOns\\AggeMinimap\\" .. mask)
    map:SetHitRectInsets(cropX, cropX, cropY, cropY)
    HookAddonButtons(map)
    for button, layout in pairs(addonButtonLayouts) do
        PlaceAddonButton(button, layout, map)
    end
    map:ClearAllPoints()
    map:SetPoint("CENTER", container, "CENTER", 0, 0)
    if border then
        -- Size the border explicitly on every resize instead of relying on
        -- two opposing anchors being refreshed by the native minimap frame.
        border:SetSize(width + 2, height + 2)
    end
    local header = cluster.ZoneTextButton
    local desiredHeaderScale = cluster.scaleMinimapHeader and math.max(scale, 1) or 1
    local rowScale = math.min(desiredHeaderScale, width * scale / 198)
    local rowHeight = 23 * rowScale
    local outerSpacing = math.max(0, spacing)
    local mapHeight = height * scale
    local mapTop = headerUnderneath and 0 or rowHeight + spacing
    local rowY = headerUnderneath and mapHeight + spacing or 0
    local contentTop = math.min(mapTop, rowY)
    local contentBottom = math.max(mapTop + mapHeight, rowY + rowHeight)
    -- Edit Mode selects the visible map and header, not the hidden canvas.
    local frameWidth = width * scale + 2 * outerSpacing
    local frameHeight = contentBottom - contentTop + 2 * outerSpacing
    mapTop = mapTop - contentTop + outerSpacing
    rowY = rowY - contentTop + outerSpacing
    cluster:SetFixedSize(frameWidth, frameHeight)
    cluster:SetSize(frameWidth, frameHeight)
    cluster:SetHitRectInsets(0, 0, 0, 0)
    -- Keep only the actual native canvas on-screen. Clamp bounds can extend
    -- beyond the selection without reserving a second header-sized margin.
    clampX = math.max(0, cropX * scale - outerSpacing)
    clampTop = math.max(0, cropY * scale - mapTop)
    clampBottom = math.max(0, mapTop + (height + cropY) * scale - frameHeight)
    ApplyCanvasClamp(cluster)
    cluster:SetClampedToScreen(true)

    container:ClearAllPoints()
    container:SetPoint("TOP", cluster, "TOP", 0,
        -mapTop / scale)

    -- Keep the native zoom buttons and their hover area on the selected edge.
    local zoomSide = GetPositionSetting("zoomSide", zoomSides, "LEFT")
    local vertical = zoomSide == "LEFT" or zoomSide == "RIGHT"
    local inset = (zoomSide == "RIGHT" or zoomSide == "TOP") and -12 or 12
    local zoomX, zoomY = vertical and inset or 0, vertical and 0 or inset
    if map.ZoomIn then
        map.ZoomIn:ClearAllPoints()
        map.ZoomIn:SetPoint("CENTER", container, zoomSide, zoomX + (vertical and 0 or -10), zoomY + (vertical and 10 or 0))
    end
    if map.ZoomOut then
        map.ZoomOut:ClearAllPoints()
        map.ZoomOut:SetPoint("CENTER", container, zoomSide, zoomX + (vertical and 0 or 10), zoomY + (vertical and -10 or 0))
    end
    if map.ZoomHitArea then
        map.ZoomHitArea:ClearAllPoints()
        map.ZoomHitArea:SetSize(vertical and 40 or 48, vertical and 48 or 40)
        map.ZoomHitArea:SetPoint("CENTER", container, zoomSide, zoomX, zoomY)
    end
    if cluster.DielFrame then
        -- This frame belongs to the cluster, so match the map container's
        -- scale explicitly, including Edit Mode scales below one.
        local iconScale = GetDayNightSize() / 100
        cluster.DielFrame:SetScale(scale * iconScale)
        cluster.DielFrame:ClearAllPoints()
        local corner = GetPositionSetting("sunCorner", sunCorners, "TOPLEFT")
        local inset = 4 / iconScale
        cluster.DielFrame:SetPoint(corner, container, corner,
            corner:find("LEFT") and inset or -inset, corner:find("TOP") and -inset or inset)
        if EnabledByDefault("showDayNight") then
            cluster.DielFrame:Show()
        else
            cluster.DielFrame:Hide()
        end
    end

    local rowWidth = width * scale / rowScale
    local gap = 3
    local left, right = 0, rowWidth
    local function Place(frame, x, elementWidth, elementHeight)
        frame:SetScale(rowScale)
        frame:SetSize(elementWidth, elementHeight)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", cluster, "TOPLEFT",
            outerSpacing / rowScale + x, -(rowY / rowScale + (23 - elementHeight) / 2))
    end
    -- Anchor every header control to the same row. Do not inherit Blizzard's
    -- stacked calendar/compartment anchors or its clock-inside-zone placement.
    if cluster.Tracking then
        Place(cluster.Tracking, left, 23, 23)
        left = left + 23 + gap
    end
    for _, frame in ipairs({AddonCompartmentFrame or false, GameTimeFrame or false, TimeManagerClockButton or false}) do
        if frame then
            local clock = frame == TimeManagerClockButton
            local elementWidth = clock and 48 or 23
            right = right - elementWidth
            Place(frame, right, elementWidth, clock and 16 or 23)
            right = right - gap
        end
    end
    if header then
        Place(header, left, math.max(1, right - left), 23)
        if MinimapZoneText then
            MinimapZoneText:ClearAllPoints()
            MinimapZoneText:SetPoint("LEFT", header, "LEFT", 2, 0)
            MinimapZoneText:SetWidth(math.max(1, right - left - 4))
            MinimapZoneText:SetWordWrap(false)
            MinimapZoneText:SetNonSpaceWrap(false)
        end
    end

    -- Changing the frame dimensions can leave the native map render surface at
    -- its old size. Rebuild it through the zoom API, without button clicks or
    -- sounds, and restore the user's zoom before the next rendered frame.
    local renderScale = map.GetEffectiveScale and map:GetEffectiveScale() or scale
    if map ~= renderedMap or width ~= renderedWidth or height ~= renderedHeight or renderScale ~= renderedScale then
        if map.GetZoom and map.SetZoom and map.GetZoomLevels and map:GetZoomLevels() > 1 then
            renderedMap, renderedWidth, renderedHeight, renderedScale = map, width, height, renderScale
            local zoom = map:GetZoom()
            map:SetZoom(zoom == 0 and 1 or zoom - 1)
            map:SetZoom(zoom)

            -- HereBeDragons caches dimensions, and the zoom is restored
            -- before its next update. Refresh pins at the new size now.
            local pins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
            if pins and pins.Minimap == map and type(pins.SetMinimapObject) == "function" then
                WatchTerrainPins(pins)
                pins:SetMinimapObject(map)
            end
        end
    end
    if refreshTerrain then refreshTerrain(width > height, EnabledByDefault("customTerrain")) end
end

if addon and addon.CreateTerrainRenderer then
    refreshTerrain = addon.CreateTerrainRenderer(function(mode)
        local previousMode = terrainMode
        terrainMode = mode
        renderedMap = nil
        ApplyLayout()
        local cluster = MinimapCluster
        local manager = EditModeManagerFrame
        if (mode == nil) ~= (previousMode == nil) and not InCombatLockdown() and cluster and cluster.ApplySystemAnchor
            and cluster.systemInfo and cluster.systemInfo.anchorInfo
            and manager and not manager:IsEditModeActive() then
            -- Reapply Edit Mode's anchor with the current canvas limits.
            cluster:ApplySystemAnchor()
        end
    end)
end

local settingsControls = {}
local refreshingControls = false
local settingsCategory

local function SettingsText(parent, value, x, y, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    text:SetPoint("TOPLEFT", x, y)
    text:SetText(value)
    text:SetJustifyH("LEFT")
    if font == "GameFontHighlightSmall" then
        text:SetTextColor(0.8, 0.73, 0.6)
    end
    return text
end

local function SettingsButton(parent, name, label, width, x, y)
    local button = CreateFrame("Button", name, parent)
    button:SetSize(width, 28)
    button:SetPoint("TOPLEFT", x, y)
    local fill = button:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetAtlas("UI-Character-Info-Title")
    fill:SetVertexColor(0.65, 0.65, 0.68)
    button.highlight = button:CreateTexture(nil, "ARTWORK")
    button.highlight:SetAllPoints()
    button.highlight:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    button.highlight:SetVertexColor(0.78, 0.81, 0.86)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("LEFT", 8, 0)
    button.label:SetPoint("RIGHT", -8, 0)
    button.label:SetJustifyH("CENTER")
    function button:SetText(value) self.label:SetText(value) end
    button.selection = {}
    for _, edge in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local line = button:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(1, 0.76, 0.2, 0.85)
        if edge == "TOP" or edge == "BOTTOM" then
            line:SetPoint(edge .. "LEFT")
            line:SetPoint(edge .. "RIGHT")
            line:SetHeight(1)
        else
            line:SetPoint("TOP" .. edge)
            line:SetPoint("BOTTOM" .. edge)
            line:SetWidth(1)
        end
        table.insert(button.selection, line)
    end
    function button:Select(selected)
        self.selected = selected
        self.highlight:SetAlpha(selected and 0.4 or 0)
        self.label:SetTextColor(1, selected and 0.82 or 0.95, selected and 0.2 or 0.85)
        for _, line in ipairs(self.selection) do line:SetAlpha(selected and 1 or 0) end
    end
    button:SetText(label)
    button:Select(false)
    button:SetScript("OnEnter", function(self) self.highlight:SetAlpha(self.selected and 0.5 or 0.25) end)
    button:SetScript("OnLeave", function(self) self:Select(self.selected) end)
    return button
end

local function RefreshSettingsControls()
    refreshingControls = true
    local width, height = GetMapDimension("width"), GetMapDimension("height")
    local dayNightSize = GetDayNightSize()
    for _, controls in ipairs(settingsControls) do
        controls.spacing:SetValue(GetSpacing())
        controls.width:SetValue(width)
        controls.height:SetValue(height)
        controls.dayNightSize:SetValue(dayNightSize)
        controls.spacingText:SetText("Spacing: " .. GetSpacing() .. " px")
        controls.widthText:SetText("Width: " .. width .. " px")
        controls.heightText:SetText("Height: " .. height .. " px")
        controls.dayNightSizeText:SetText("Day/night icon size: " .. dayNightSize .. "%")
        controls.squarePreset:Select(width == height)
        controls.rectanglePreset:Select(math.abs(height - width * 3 / 4) <= 0.5)
        local linked = IsAspectLinked()
        controls.link:Select(linked)
        controls.link.connector:SetAlpha(linked and 1 or 0)
        for _, mark in ipairs(controls.link.breakMarks) do mark:SetAlpha(linked and 0 or 1) end
        controls.alignButtons:SetChecked(AlignAddonButtons())
        controls.questAreaFix:SetChecked(QuestAreaFixEnabled())
        controls.dayNight:SetChecked(EnabledByDefault("showDayNight"))
        controls.rightClick:SetChecked(EnabledByDefault("rightClickSettings"))
        controls.customTerrain:SetChecked(EnabledByDefault("customTerrain"))
        for _, group in ipairs(controls.positions) do
            local selected = GetPositionSetting(group.key, group.choices, group.default)
            if group.selected ~= selected then
                group.selected = selected
                group.dropdown:GenerateMenu()
            end
        end
    end
    refreshingControls = false
end

local function CreateSettingsControls(parent, prefix)
    local controls = {}
    SettingsText(parent, "MAP SETTINGS", 0, 0)
    SettingsText(parent, "MAP ICONS", 286, 0)
    local function ShapePreset(suffix, label, x, ratio, tooltip)
        local button = SettingsButton(parent, prefix .. suffix, label, 110, x, -126)
        button:SetScript("OnClick", function()
            AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
            AggeMinimapDB.linkAspect, AggeMinimapDB.aspectRatio = true, ratio
            SetMapDimension("width", GetMapDimension("width"))
            RefreshSettingsControls()
            ApplyLayout()
        end)
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 0.82, 0)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        local function HideTooltip(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
        button:HookScript("OnLeave", HideTooltip)
        button:HookScript("OnHide", HideTooltip)
        return button
    end
    controls.squarePreset = ShapePreset("SquarePreset", "Square", 8, 1,
        "Fits against the screen edge in Edit Mode. Set spacing to 0 for a flush edge.")
    controls.rectanglePreset = ShapePreset("RectanglePreset", "Rectangle (4:3)", 124, 4 / 3,
        "Wide layout with a centered arrow. Supports flush placement outdoors with Rotate Minimap off where terrain tiles are available.")
    local divider = parent:CreateTexture(nil, "BACKGROUND")
    divider:SetColorTexture(0.65, 0.45, 0.2, 0.45)
    divider:SetPoint("TOPLEFT", 262, 0)
    divider:SetSize(1, 354)
    local function Slider(suffix, key, offset, minimum, maximum, low, high, x, width)
        local name = prefix .. suffix
        local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
        slider:SetPoint("TOPLEFT", x or 8, offset)
        slider:SetWidth(width or 226)
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        _G[name .. "Low"]:SetText(low)
        _G[name .. "High"]:SetText(high)
        slider:SetScript("OnValueChanged", function(_, value)
            if refreshingControls then
                return
            end
            AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
            value = math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
            if key == "width" or key == "height" then
                SetMapDimension(key, value)
            else
                AggeMinimapDB[key] = value
            end
            RefreshSettingsControls()
            ApplyLayout()
        end)
        return slider, _G[name .. "Text"]
    end
    local dimensionLow, dimensionHigh = tostring(minMapDimension), tostring(maxMapDimension)
    controls.width, controls.widthText =
        Slider("Width", "width", -170, minMapDimension, maxMapDimension, dimensionLow, dimensionHigh)
    SettingsText(parent, "Default: 200 px", 8, -200, "GameFontHighlightSmall")
    controls.height, controls.heightText =
        Slider("Height", "height", -234, minMapDimension, maxMapDimension, dimensionLow, dimensionHigh)
    SettingsText(parent, "Default: 200 px", 8, -264, "GameFontHighlightSmall")
    controls.link = SettingsButton(parent, prefix .. "LinkAspect", "", 22, 0, 0)
    controls.link:ClearAllPoints()
    controls.link:SetPoint("CENTER", controls.width, "RIGHT", 15, -32)
    local function LinkStroke(x1, y1, x2, y2, gold)
        local line = controls.link:CreateLine(nil, "OVERLAY")
        line:SetStartPoint("CENTER", controls.link, x1, y1)
        line:SetEndPoint("CENTER", controls.link, x2, y2)
        line:SetThickness(1.5)
        if gold then line:SetColorTexture(1, 0.82, 0.38, 1)
        else line:SetColorTexture(0.72, 0.66, 0.53, 1) end
        return line
    end
    local loop = {{-2, 2}, {-3.5, 3.5}, {-3.5, 8}, {-2, 9.5}, {2, 9.5}, {3.5, 8}, {3.5, 3.5}, {2, 2}}
    for _, direction in ipairs({1, -1}) do
        for index = 2, #loop do
            local first, last = loop[index - 1], loop[index]
            LinkStroke(first[1], direction * first[2], last[1], direction * last[2], true)
        end
        LinkStroke(-10, direction * 32, 0, direction * 32)
        LinkStroke(0, direction * 32, 0, direction * 18)
    end
    controls.link.connector = LinkStroke(0, -5, 0, 5, true)
    controls.link.breakMarks = {LinkStroke(-7, 2, -4, 0), LinkStroke(4, 0, 7, -2)}
    controls.link:HookScript("OnEnter", function(self)
        local linked = IsAspectLinked()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(linked and "Width and height linked" or "Width and height unlinked", 1, 0.82, 0)
        GameTooltip:AddLine(linked and "Click to resize each dimension independently."
            or "Click to keep the current proportions when resizing.", 1, 1, 1)
        GameTooltip:Show()
    end)
    controls.link:HookScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    controls.link:SetScript("OnClick", function()
        local linked = IsAspectLinked()
        local ratio = GetMapDimension("width") / GetMapDimension("height")
        AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
        AggeMinimapDB.linkAspect = not linked
        AggeMinimapDB.aspectRatio = not linked and ratio or nil
        RefreshSettingsControls()
    end)
    controls.spacing, controls.spacingText =
        Slider("Spacing", "spacing", -317, minSpacing, maxSpacing, tostring(minSpacing), tostring(maxSpacing))
    SettingsText(parent, "Default: 0 px. Negative overlaps header.", 8, -347, "GameFontHighlightSmall")
    controls.positions = {}
    local function PositionDropdown(key, choices, default, title, labels, y)
        local dropdown = CreateFrame("DropdownButton", prefix .. key, parent, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("TOPLEFT", 428, y)
        dropdown:SetWidth(124)
        local label = SettingsText(parent, title, 286, y, "GameFontHighlightSmall")
        label:ClearAllPoints()
        label:SetPoint("LEFT", dropdown, "LEFT", -142, 0)
        local function IsSelected(choice)
            return GetPositionSetting(key, choices, default) == choice
        end
        local function Select(choice)
            AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
            AggeMinimapDB[key] = choice
            RefreshSettingsControls()
            ApplyLayout()
        end
        dropdown:SetupMenu(function(_, menu)
            for index, choice in ipairs(choices) do
                menu:CreateRadio(labels[index], IsSelected, Select, choice)
            end
        end)
        table.insert(controls.positions, {key = key, choices = choices, default = default, dropdown = dropdown})
    end
    local function Toggle(suffix, label, key, x, y, apply)
        local checkbox = CreateFrame("CheckButton", prefix .. suffix, parent, "UICheckButtonTemplate")
        checkbox:SetSize(26, 26)
        checkbox:SetPoint("TOPLEFT", x, y)
        checkbox:SetHitRectInsets(0, -226, 0, 0)
        SettingsText(parent, label, x + 26, y - 6, "GameFontHighlightSmall")
        checkbox:SetScript("OnClick", function(self)
            AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
            AggeMinimapDB[key] = self:GetChecked()
            RefreshSettingsControls()
            if apply then ApplyLayout() end
        end)
        return checkbox
    end
    controls.dayNight = Toggle("ShowDayNight", "Show day/night icon", "showDayNight", 284, -27, true)
    PositionDropdown("sunCorner", sunCorners, "TOPLEFT", "Day/night icon position",
        {"Top left", "Top right", "Bottom left", "Bottom right"}, -64)
    controls.dayNightSize, controls.dayNightSizeText =
        Slider("DayNightSize", "dayNightSize", -122, 50, 150, "50%", "150%", 286, 266)
    PositionDropdown("zoomSide", zoomSides, "LEFT", "Zoom button position",
        {"Left", "Right", "Top", "Bottom"}, -159)
    SettingsText(parent, "TERRAIN", 286, -232)
    controls.customTerrain = Toggle("CustomTerrain", "Use custom terrain rendering", "customTerrain", 284, -253, true)
    SettingsText(parent, "Native terrain may need a screen-edge inset.", 310, -283, "GameFontHighlightSmall")
    controls.rightClick = Toggle("RightClickSettings", "Right-click to open settings", "rightClickSettings", 0, -27)
    controls.alignButtons = CreateFrame("CheckButton", prefix .. "AlignAddonButtons", parent, "UICheckButtonTemplate")
    controls.alignButtons:SetSize(26, 26)
    controls.alignButtons:SetPoint("TOPLEFT", 284, -192)
    controls.alignButtons:SetHitRectInsets(0, -226, 0, 0)
    SettingsText(parent, "Minimap icon compatibility fix", 310, -198, "GameFontHighlightSmall")
    controls.alignButtons:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Minimap icon compatibility fix", 1, 0.82, 0)
        GameTooltip:AddLine("Helps older addon icons that follow a circular path line up with square or rectangular minimap edges.", 1, 1, 1, true)
        GameTooltip:AddLine("Enabled by default.", 1, 1, 1, true)
        GameTooltip:AddLine("Changes made during combat apply when combat ends.", 0.8, 0.73, 0.6, true)
        GameTooltip:Show()
    end)
    local function HideCompatibilityTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    controls.alignButtons:SetScript("OnLeave", HideCompatibilityTooltip)
    controls.alignButtons:SetScript("OnHide", HideCompatibilityTooltip)
    controls.alignButtons:SetScript("OnClick", function(self)
        AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
        AggeMinimapDB.alignAddonButtons = self:GetChecked()
        RefreshSettingsControls()
        ApplyLayout()
    end)
    controls.questAreaFix = CreateFrame("CheckButton", prefix .. "QuestAreaFix", parent, "UICheckButtonTemplate")
    controls.questAreaFix:SetSize(26, 26)
    controls.questAreaFix:SetPoint("TOPLEFT", 0, -59)
    controls.questAreaFix:SetHitRectInsets(0, -226, 0, 0)
    SettingsText(parent, "Quest-area outline fix", 26, -65, "GameFontHighlightSmall")
    controls.questAreaFix:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Quest-area outline fix (experimental)", 1, 0.82, 0)
        GameTooltip:AddLine("Hides the decorative quest-area ring that may look circular on a square minimap. Keeps shaded quest areas and icons.", 1, 1, 1, true)
        GameTooltip:AddLine("Disabled by default. Compare on/off while tracking a quest area.", 1, 1, 1, true)
        GameTooltip:AddLine("Changes made during combat apply when combat ends.", 0.8, 0.73, 0.6, true)
        GameTooltip:Show()
    end)
    controls.questAreaFix:SetScript("OnLeave", HideCompatibilityTooltip)
    controls.questAreaFix:SetScript("OnHide", HideCompatibilityTooltip)
    controls.questAreaFix:SetScript("OnClick", function(self)
        AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
        AggeMinimapDB.questAreaFix = self:GetChecked()
        RefreshSettingsControls()
        ApplyLayout()
    end)
    local footer = parent:CreateTexture(nil, "BACKGROUND")
    footer:SetColorTexture(0.65, 0.45, 0.2, 0.45)
    footer:SetPoint("TOPLEFT", 0, -366)
    footer:SetSize(552, 1)
    SettingsText(parent, "Saved automatically for your account.", 0, -384, "GameFontHighlightSmall")
    SettingsText(parent, "Layout changes apply after combat.", 0, -402, "GameFontHighlightSmall")
    local reset = SettingsButton(parent, prefix .. "ResetDefaults", "Reset defaults", 140, 286, -382)
    reset:SetScript("OnClick", function()
        AggeMinimapDB = type(AggeMinimapDB) == "table" and AggeMinimapDB or {}
        AggeMinimapDB.size = nil
        AggeMinimapDB.width, AggeMinimapDB.height = 200, 200
        AggeMinimapDB.spacing = 0
        AggeMinimapDB.linkAspect, AggeMinimapDB.aspectRatio = true, 1
        AggeMinimapDB.sunCorner, AggeMinimapDB.zoomSide = "TOPLEFT", "LEFT"
        AggeMinimapDB.alignAddonButtons = true
        AggeMinimapDB.questAreaFix = false
        AggeMinimapDB.showDayNight, AggeMinimapDB.rightClickSettings = true, true
        AggeMinimapDB.dayNightSize = 100
        AggeMinimapDB.customTerrain = true
        RefreshSettingsControls()
        ApplyLayout()
    end)
    table.insert(settingsControls, controls)
    RefreshSettingsControls()
    return controls
end

local function OpenSettings()
    if not settingsWindow then
        local panel = CreateFrame("Frame", "AggeMinimapSettings", UIParent, "PortraitFrameTemplate")
        if panel.PortraitContainer then panel.PortraitContainer:Hide() end
        if panel.NineSlice and NineSliceUtil then
            NineSliceUtil.ApplyLayoutByName(panel.NineSlice, "ButtonFrameTemplateNoPortrait")
        end
        if panel.TitleContainer then
            panel.TitleContainer:ClearAllPoints()
            panel.TitleContainer:SetPoint("TOPLEFT", 18, -1)
            panel.TitleContainer:SetPoint("TOPRIGHT", -24, -1)
        end
        local title = panel.TitleContainer and panel.TitleContainer.TitleText or panel.TitleText
        title:SetText("AggeMinimap")
        if panel.Bg then
            panel.Bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
            panel.Bg:SetVertexColor(0.65, 0.65, 0.65)
        end
        panel:SetSize(600, 505)
        panel:SetPoint("CENTER")
        panel:SetFrameStrata("DIALOG")
        -- Raise the whole window together, including its background and child
        -- controls, rather than interleaving with another dialog's children.
        panel:SetToplevel(true)
        panel:EnableMouse(true)
        panel:SetClampedToScreen(true)
        panel:SetMovable(true)
        local titleBar = CreateFrame("Frame", nil, panel)
        titleBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -2)
        titleBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -28, -2)
        titleBar:SetHeight(24)
        titleBar:EnableMouse(true)
        titleBar:SetScript("OnMouseDown", function() panel:Raise() end)
        titleBar:RegisterForDrag("LeftButton")
        titleBar:SetScript("OnDragStart", function() panel:StartMoving() end)
        titleBar:SetScript("OnDragStop", function() panel:StopMovingOrSizing() end)
        panel:SetScript("OnHide", function() panel:StopMovingOrSizing() end)
        local content = CreateFrame("Frame", nil, panel)
        content:SetPoint("TOPLEFT", 24, -55)
        content:SetSize(552, 425)
        CreateSettingsControls(content, "AggeMinimap")
        local done = SettingsButton(panel, nil, "Done", 100, 476, -437)
        done:SetScript("OnClick", function() panel:Hide() end)
        panel:SetScript("OnShow", RefreshSettingsControls)
        table.insert(UISpecialFrames, "AggeMinimapSettings")
        settingsWindow = panel
    end
    RefreshSettingsControls()
    settingsWindow:Show()
    -- Show does not fire OnShow when an already-visible window is reopened.
    settingsWindow:Raise()
end

local function RegisterSettings()
    if settingsCategory or not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then
        return
    end
    local panel = CreateFrame("Frame", "AggeMinimapOptions")
    panel:Hide()
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("AggeMinimap")
    -- Construct the same controls on demand, with separate names for each view.
    panel:SetScript("OnShow", function(self)
        if not self.controls then
            local content = CreateFrame("Frame", nil, self)
            content:SetSize(552, 425)
            content:SetPoint("TOPLEFT", 16, -40)
            self.controls = CreateSettingsControls(content, "AggeMinimapOptions")
        end
        RefreshSettingsControls()
    end)
    settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "AggeMinimap")
    Settings.RegisterAddOnCategory(settingsCategory)
end

SLASH_AGGEMINIMAP1 = "/amm"
SlashCmdList.AGGEMINIMAP = OpenSettings


local function HideArt(region)
    if region then
        -- Keep the region and its anchors intact for Blizzard's layout code.
        region:SetAlpha(0)
        -- The header's hover handler changes alpha; transparent vertex color
        -- keeps its decorative textures invisible through those state changes.
        if region.SetVertexColor then
            region:SetVertexColor(1, 1, 1, 0)
        end
    end
end

local function CreateBorder(map)
    local frame = CreateFrame("Frame", nil, map)
    frame:SetPoint("CENTER", map, "CENTER", 0, 0)
    frame:EnableMouse(false)

    local function Edge(first, second, horizontal)
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(0.07, 0.07, 0.07, 1)
        texture:SetPoint(first)
        texture:SetPoint(second)
        if horizontal then
            texture:SetHeight(1)
        else
            texture:SetWidth(1)
        end
    end

    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)
    return frame
end

local function ApplyStyle()
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    local map = Minimap
    if not map or not map.SetMaskTexture then
        return
    end

    map:EnableMouseWheel(true) -- Forever already implements mouse-wheel zoom.
    if map ~= hookedMap then
        map:HookScript("OnMouseUp", function(_, button)
            if button == "RightButton" and EnabledByDefault("rightClickSettings") then
                OpenSettings()
            elseif button == "LeftButton" and map.PingLocation and map.GetEffectiveScale then
                -- Blizzard's handler rejects square/rectangle corners outside
                -- its old circular hit test. Fill only that missing region.
                local cursorX, cursorY = GetCursorPosition()
                local centerX, centerY = map:GetCenter()
                local scale = map:GetEffectiveScale()
                local x, y = cursorX / scale - centerX, cursorY / scale - centerY
                local width, height = GetVisibleMapSize(map)
                if math.abs(x) <= width / 2 and math.abs(y) <= height / 2
                    and x * x + y * y >= (map:GetWidth() / 2) ^ 2 then
                    map:PingLocation(x, y)
                end
            end
        end)
        map:HookScript("OnEnter", QueueAddonButtonScan)
        hookedMap = map
    end

    -- Only decorative regions: never hide MinimapBackdrop, which owns buttons.
    HideArt(MinimapCompassTexture)
    HideArt(MinimapCompassTextureUnderlay)
    HideArt(MinimapBorder)
    HideArt(MinimapBorderTop)

    local cluster = MinimapCluster
    if cluster then
        HideArt(cluster.BorderTop)
        local header = cluster.ZoneTextButton
        if header then
            HideArt(header.StateTexture)
            HideArt(header.AddTexture)
        end

        -- Camelot resets the mask and compass art when rotateMinimap changes.
        -- A secure post-hook preserves Blizzard's implementation.
        if cluster ~= hookedCluster and type(cluster.UpdateMinimapConfig) == "function" then
            hooksecurefunc(cluster, "UpdateMinimapConfig", ApplyStyle)
            hookedCluster = cluster
            if type(cluster.SetHeaderUnderneath) == "function" then
                hooksecurefunc(cluster, "SetHeaderUnderneath", function(_, underneath)
                    headerUnderneath = underneath
                    ApplyLayout()
                end)
            end
            if type(cluster.SetEditModeScale) == "function" then
                hooksecurefunc(cluster, "SetEditModeScale", ApplyLayout)
            end
            -- ResizeLayout may otherwise grow the selection back around the
            -- old decorative extents after Edit Mode or a visibility change.
            if type(cluster.Layout) == "function" then
                hooksecurefunc(cluster, "Layout", ApplyLayout)
            end
            -- Edit Mode recomputes its clamp from the visible selection.
            -- Preserve the larger native canvas limit before movement starts.
            if type(cluster.UpdateClampOffsets) == "function" then
                hooksecurefunc(cluster, "UpdateClampOffsets", ApplyCanvasClamp)
            end
        end
        if header and header ~= hookedHeader and header.GetPoint then
            local point = header:GetPoint(1)
            headerUnderneath = point and point:find("BOTTOM") ~= nil or false
            hookedHeader = header
        end
    end

    if not border then
        border = CreateBorder(map)
    end
    border:SetFrameLevel(map:GetFrameLevel() + 1)
    ApplyLayout()

    -- Used by LibDBIcon and other minimap-button placement libraries.
    if not GetMinimapShape or GetMinimapShape() ~= "SQUARE" then
        GetMinimapShape = function()
            return "SQUARE"
        end
    end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name ~= addonName and name ~= "Blizzard_Minimap" and name ~= "Blizzard_TimeManager"
        and name ~= "Blizzard_Settings" and name ~= "Blizzard_Settings_Shared" then
        WatchTerrainPins(LibStub and LibStub("HereBeDragons-Pins-2.0", true))
        QueueAddonButtonScan()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
    end
    RegisterSettings()
    ApplyStyle()
    QueueAddonButtonScan()
    if event == "PLAYER_LOGIN" and not announced then
        announced = true
        print("|cff80e5b0AggeMinimap:|r v" .. addonVersion .. " loaded. /amm for settings.")
    end
end)
