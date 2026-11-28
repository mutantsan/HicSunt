-- The grid on the world map: colored squares on the map canvas (so they pan and zoom with the
-- map), a tooltip for the square under the pointer, and the toggle button.

local _, ns = ...

local Grid = {}
ns.Grid = Grid

local RANK_TAG = { [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }
local MAX_TIP_MOBS = 14
local DRAWN_TYPES = { [3] = true, [4] = true, [5] = true, [6] = true } -- zone, dungeon, micro, orphan

local canvas, overlay, button, highlight
local fills, labels = {}, {}
local current      -- grid being shown
local hoverIdx

local function Secret(...)
	if not issecretvalue then return false end
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

local function MapID()
	return WorldMapFrame and WorldMapFrame:GetMapID()
end

local function Drawable(mapID)
	if not mapID then return false end
	local info = C_Map.GetMapInfo(mapID)
	return info and DRAWN_TYPES[info.mapType] or false
end

-- On-screen size matters, not canvas size: the small map shows the same canvas scaled down.
-- `scale` is screen units per canvas unit with the map zoomed all the way out (it fills the
-- map's viewport), and the grid never gets denser than MIN_CELL screen units per square.
local MIN_CELL = 40
local LABEL_MIN_CELL = 30

local function Dims()
	local w, h = canvas:GetSize()
	local vw = WorldMapFrame.ScrollContainer:GetWidth()
	if not w or not h or not vw or Secret(w, h, vw) or w <= 0 or h <= 0 or vw <= 0 then return nil end
	local scale = vw / w
	local cols = math.max(4, math.min(ns.db.cols, math.floor(vw / MIN_CELL)))
	local rows = math.max(1, math.floor(cols * h / w + 0.5))
	return w, h, cols, rows, scale
end

function Grid.EffectiveCols()
	if not canvas then return ns.db.cols end
	local _, _, cols = Dims()
	return cols or ns.db.cols
end

-- Above the zone art and explored-area overlays, below the map's icons.
local function SetLevel()
	local level = canvas:GetFrameLevel() + 2
	if WorldMapFrame.EnumeratePinsByTemplate then
		for pin in WorldMapFrame:EnumeratePinsByTemplate("MapExplorationPinTemplate") do
			local l = pin:GetFrameLevel()
			if l >= level then level = l + 1 end
		end
	end
	overlay:SetFrameLevel(level)
end

local function HideAll()
	for _, t in ipairs(fills) do t:Hide() end
	for _, t in ipairs(labels) do t:Hide() end
	highlight:Hide()
	current = nil
	if GameTooltip:GetOwner() == overlay then GameTooltip:Hide() end
	hoverIdx = nil
end

local function Fill(i)
	local t = fills[i]
	if not t then
		t = overlay:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		fills[i] = t
	end
	return t
end

local function Label(i)
	local fs = labels[i]
	if not fs then
		fs = overlay:CreateFontString(nil, "OVERLAY")
		fs:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
		fs:SetJustifyH("CENTER")
		fs:SetJustifyV("MIDDLE")
		labels[i] = fs
	end
	return fs
end

function Grid.Refresh(rebuild)
	if not overlay then return end
	if rebuild then ns.Index.gridCache = {} end
	Grid.UpdateButton()
	HideAll()
	local mapID = MapID()
	if not (ns.db.on and WorldMapFrame:IsShown() and Drawable(mapID)) then
		overlay:Hide()
		return
	end
	local w, h, cols, rows, scale = Dims()
	if not w then overlay:Hide(); return end
	local grid = ns.Index.Grid(mapID, cols, rows)
	if not grid then overlay:Hide(); return end -- still indexing

	overlay:Show()
	SetLevel()
	current = grid
	local cw, ch = w / cols, h / rows
	local inset = math.max(0.5, math.min(cw, ch) * 0.04)
	-- Text sized for the screen (8-14), then turned back into canvas units
	local sw, sh = cw * scale, ch * scale
	local showLabels = ns.db.labels and sw >= LABEL_MIN_CELL
	local fontSize = math.max(8, math.min(14, sw * 0.21, sh * 0.32)) / scale
	local alpha = ns.db.alpha
	local n = 0
	for idx, cell in pairs(grid.cells) do
		n = n + 1
		local c = (idx - 1) % cols
		local r = math.floor((idx - 1) / cols)
		local con = ns.Con(cell.level)
		local color = ns.COLORS[con]
		local t = Fill(n)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", overlay, "TOPLEFT", c * cw + inset, -(r * ch + inset))
		t:SetSize(cw - inset * 2, ch - inset * 2)
		-- Gray squares stay faint: nothing there is worth your time
		t:SetVertexColor(color[1], color[2], color[3], con == "gray" and alpha * 0.5 or alpha)
		t:Show()
		if showLabels then
			local fs = Label(n)
			fs:SetFont(STANDARD_TEXT_FONT, fontSize, "OUTLINE")
			fs:ClearAllPoints()
			fs:SetPoint("CENTER", t, "CENTER", 0, 0)
			fs:SetText(ns.Range(cell.lo, cell.hi) .. (cell.elite and "+" or ""))
			fs:SetTextColor(1, 1, 1, con == "gray" and 0.6 or 0.95)
			fs:Show()
		end
	end
	highlight:SetSize(cw - inset * 2, ch - inset * 2)
end

-- Tooltip -------------------------------------------------------------------------------

local function ShowTip(idx, cell)
	local cols, rows = current.cols, current.rows
	local c = (idx - 1) % cols
	local r = math.floor((idx - 1) / cols)
	GameTooltip:SetOwner(overlay, "ANCHOR_CURSOR_RIGHT", 24, -8)
	GameTooltip:AddDoubleLine(
		ns.Hex(cell.level, "Level " .. ns.Range(cell.lo, cell.hi)) .. (cell.elite and " |cffffd100Elite|r" or ""),
		("|cff9d9d9d%d,%d - %d,%d|r"):format(c * 100 / cols, r * 100 / rows, (c + 1) * 100 / cols, (r + 1) * 100 / rows))
	local shown = math.min(#cell.mobs, MAX_TIP_MOBS)
	for i = 1, shown do
		local m = cell.mobs[i]
		local _, name, lo, hi, rank, count = unpack(m)
		local tag = RANK_TAG[rank]
		local left = ns.Hex(hi, name) .. (tag and (" |cffffd100(" .. tag .. ")|r") or "")
		local right = ns.Hex(hi, ns.Range(lo, hi)) .. ("  |cff9d9d9dx%d|r"):format(count)
		GameTooltip:AddDoubleLine(left, right)
	end
	if #cell.mobs > shown then
		GameTooltip:AddLine(("|cff9d9d9d+%d more|r"):format(#cell.mobs - shown))
	end
	GameTooltip:Show()
end

local elapsed = 0
local function OnUpdate(_, dt)
	elapsed = elapsed + dt
	if elapsed < 0.04 then return end
	elapsed = 0
	if not current then return end
	local container = WorldMapFrame.ScrollContainer
	local idx
	if container:IsMouseOver() then
		local x, y = WorldMapFrame:GetNormalizedCursorPosition()
		if x and y and not Secret(x, y) and x >= 0 and x < 1 and y >= 0 and y < 1 then
			idx = math.floor(y * current.rows) * current.cols + math.floor(x * current.cols) + 1
			if not current.cells[idx] then idx = nil end
		end
	end
	local owner = GameTooltip:GetOwner()
	local shown = GameTooltip:IsShown()
	local busy = shown and owner ~= overlay -- a map icon's tooltip goes first
	local ours = shown and owner == overlay
	if idx ~= hoverIdx or (idx and not busy and not ours) then
		hoverIdx = idx
		if idx then
			local w, h = canvas:GetSize()
			local cw, ch = w / current.cols, h / current.rows
			local c = (idx - 1) % current.cols
			local r = math.floor((idx - 1) / current.cols)
			highlight:ClearAllPoints()
			highlight:SetPoint("CENTER", overlay, "TOPLEFT", (c + 0.5) * cw, -(r + 0.5) * ch)
			highlight:Show()
			if not busy then ShowTip(idx, current.cells[idx]) end
		else
			highlight:Hide()
			if owner == overlay then GameTooltip:Hide() end
		end
	end
end

-- Toggle button -------------------------------------------------------------------------

function Grid.Toggle()
	ns.db.on = not ns.db.on
	Grid.Refresh()
end

function Grid.UpdateButton()
	if not button then return end
	local on = ns.db.on
	button.icon:SetDesaturated(not on)
	button.icon:SetAlpha(on and 1 or 0.6)
	button.glow:SetShown(on)
	local top = 2000
	local manager = WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
	if manager and manager.GetValidFrameLevel then
		local ok, l = pcall(manager.GetValidFrameLevel, manager, "PIN_FRAME_LEVEL_TOPMOST", 1000)
		if ok and type(l) == "number" then top = l end
	end
	button:SetFrameLevel(math.min(top + 50, 9000))
end

local function ButtonTip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine("|cffc9a25aHic Sunt Dracones|r")
	GameTooltip:AddLine("Mob levels grid: " .. (ns.db.on and "|cff00ff00on|r" or "|cffff4040off|r"), 1, 1, 1)
	if not ns.Index.ready then
		GameTooltip:AddLine(("Reading mob data... %d%%"):format(ns.Index.progress * 100), 1, 0.82, 0)
	elseif ns.db.on and not Drawable(MapID()) then
		GameTooltip:AddLine("Open a zone or dungeon map to see the grid.", 0.7, 0.7, 0.7)
	end
	GameTooltip:AddLine(" ")
	local p = ns.PlayerLevel()
	local legend = {
		{ "red", "Red - far above you (+5)" },
		{ "orange", "Orange - tough (+3, +4)" },
		{ "yellow", "Yellow - even (-2 to +2)" },
		{ "green", "Green - easy, still gives XP" },
		{ "gray", ("Gray - no XP (%d and under)"):format(ns.GrayLevel(p)) },
	}
	for _, l in ipairs(legend) do
		local c = ns.COLORS[l[1]]
		GameTooltip:AddLine(l[2], c[1], c[2], c[3])
	end
	GameTooltip:AddLine("A + after the level marks elites.", 0.7, 0.7, 0.7)
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine("Left-click", "Show / hide", 0, 1, 0, 1, 1, 1)
	local eff = Grid.EffectiveCols()
	local size = eff < ns.db.cols and ("%d, %d at this map size"):format(ns.db.cols, eff) or tostring(ns.db.cols)
	GameTooltip:AddDoubleLine("Right-click", ("Grid size (%s)"):format(size), 0, 1, 0, 1, 1, 1)
	GameTooltip:Show()
end

-- Most squares across this map can show at its current on-screen size.
local function MaxCols()
	local vw = WorldMapFrame.ScrollContainer:GetWidth()
	if not vw or Secret(vw) or vw <= 0 then return ns.SIZES[#ns.SIZES] end
	return math.max(4, math.floor(vw / MIN_CELL))
end

-- Right-click steps only through sizes that look different at the map's current size; the
-- last step is "as fine as fits", stored as the next listed size so a bigger map shows more.
local function NextSize()
	local sizes, maxCols = ns.SIZES, MaxCols()
	local current = math.min(ns.db.cols, maxCols)
	for _, s in ipairs(sizes) do
		if s > current then
			if s <= maxCols then return s end
			if current < maxCols then return s end -- the capped top step
			break
		end
	end
	return sizes[1]
end

local function CreateButton()
	local container = WorldMapFrame.ScrollContainer
	button = CreateFrame("Button", "HicSuntMapButton", WorldMapFrame)
	button:SetSize(32, 32)
	button:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 6, 6)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(24, 24)
	bg:SetPoint("CENTER")

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = button:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
	button.icon = icon

	-- "On" state: a gold disc behind the icon, masked round, so a thin gold ring shows around it
	local glow = button:CreateTexture(nil, "BACKGROUND", nil, 1)
	glow:SetColorTexture(1, 0.82, 0.3, 0.9)
	glow:SetSize(25, 25)
	glow:SetPoint("CENTER")
	local glowMask = button:CreateMaskTexture()
	glowMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	glowMask:SetAllPoints(glow)
	glow:AddMaskTexture(glowMask)
	button.glow = glow

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(54, 54)
	border:SetPoint("TOPLEFT")

	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	button:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then
			ns.db.cols = NextSize()
			Grid.Refresh(true)
		else
			Grid.Toggle()
		end
		ButtonTip(self)
	end)
	button:SetScript("OnEnter", ButtonTip)
	button:SetScript("OnLeave", GameTooltip_Hide)
end

-- Setup -------------------------------------------------------------------------------------

function Grid.OnIndexReady()
	if WorldMapFrame and WorldMapFrame:IsShown() then Grid.Refresh() end
	if button and button:IsMouseOver() then ButtonTip(button) end
end

function Grid.Init()
	if overlay or not WorldMapFrame then return end
	canvas = WorldMapFrame:GetCanvas()
	overlay = CreateFrame("Frame", nil, canvas)
	overlay:SetAllPoints()
	overlay:EnableMouse(false)
	if overlay.SetClipsChildren then overlay:SetClipsChildren(true) end
	overlay:Hide()
	overlay:SetScript("OnUpdate", OnUpdate)

	highlight = overlay:CreateTexture(nil, "ARTWORK", nil, 2)
	highlight:SetColorTexture(1, 1, 1, 0.25)
	highlight:SetBlendMode("ADD")
	highlight:Hide()

	CreateButton()

	hooksecurefunc(WorldMapFrame, "OnMapChanged", function() Grid.Refresh() end)
	WorldMapFrame:HookScript("OnShow", function() Grid.Refresh() end)
	WorldMapFrame:HookScript("OnHide", function() HideAll() end)
	WorldMapFrame.ScrollContainer:HookScript("OnSizeChanged", function()
		if WorldMapFrame:IsShown() then Grid.Refresh() end
	end)
	canvas:HookScript("OnSizeChanged", function()
		if WorldMapFrame:IsShown() then Grid.Refresh() end
	end)
	Grid.UpdateButton()
end
