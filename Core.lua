-- Hic Sunt Dracones: settings, level colors and slash commands.

local ADDON, ns = ...

ns.defaults = {
	on = true,      -- Grid shown on the world map
	cols = 24,      -- Squares across the map (rows follow the map's shape)
	alpha = 0.38,   -- Fill opacity of a square
	labels = true,  -- Level text in each square
}

ns.SIZES = { 12, 16, 20, 24, 32, 40 }

function ns:InitDB()
	HicSuntDB = HicSuntDB or {}
	for k, v in pairs(self.defaults) do
		if HicSuntDB[k] == nil then HicSuntDB[k] = v end
	end
	self.db = HicSuntDB
end

local function Secret(v) return issecretvalue and issecretvalue(v) end

function ns.PlayerLevel()
	local l = UnitLevel("player")
	if not l or Secret(l) then return ns.lastLevel or 1 end
	ns.lastLevel = l
	return l
end

-- Classic con rules: what color a mob of this level is for you.
function ns.GrayLevel(p)
	if p <= 5 then return 0 end
	if p <= 39 then return p - math.floor(p / 10) - 5 end
	if p <= 59 then return p - math.floor(p / 5) - 1 end
	return p - 9
end

ns.COLORS = {
	red    = { 1.00, 0.10, 0.10 },
	orange = { 1.00, 0.50, 0.25 },
	yellow = { 1.00, 1.00, 0.00 },
	green  = { 0.25, 0.75, 0.25 },
	gray   = { 0.50, 0.50, 0.50 },
}

function ns.Con(level)
	local p = ns.PlayerLevel()
	local d = level - p
	if d >= 5 then return "red" end
	if d >= 3 then return "orange" end
	if d >= -2 then return "yellow" end
	if level > ns.GrayLevel(p) then return "green" end
	return "gray"
end

function ns.ConColor(level)
	return ns.COLORS[ns.Con(level)]
end

function ns.Hex(level, text)
	local c = ns.ConColor(level)
	return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, text)
end

function ns.Range(lo, hi)
	if not lo then return "?" end
	if not hi or hi == lo then return tostring(lo) end
	return lo .. "-" .. hi
end

function ns.Print(msg)
	print("|cffc9a25aHic Sunt:|r " .. msg)
end

-- Events --------------------------------------------------------------------------

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_LEVEL_UP")
boot:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		ns:InitDB()
	elseif event == "PLAYER_LOGIN" then
		ns.Index.Start()
		ns.Grid.Init()
	elseif event == "PLAYER_LEVEL_UP" then
		if type(arg1) == "number" and not Secret(arg1) then ns.lastLevel = arg1 end
		-- UnitLevel lags behind the event for a moment
		C_Timer.After(0.5, function() ns.Grid.Refresh() end)
	end
end)

SLASH_HICSUNT1 = "/hsd"
SLASH_HICSUNT2 = "/hicsunt"
SlashCmdList.HICSUNT = function(msg)
	local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	if cmd == "" or cmd == "toggle" then
		ns.Grid.Toggle()
		ns.Print("grid " .. (ns.db.on and "on" or "off"))
	elseif cmd == "size" then
		local n = tonumber(arg)
		if n and n >= 6 and n <= 60 then
			ns.db.cols = math.floor(n)
			ns.Grid.Refresh(true)
			ns.Print("grid size " .. ns.db.cols)
		else
			ns.Print("usage: /hsd size 6-60 (now " .. ns.db.cols .. ")")
		end
	elseif cmd == "alpha" then
		local a = tonumber(arg)
		if a and a > 0 and a <= 1 then
			ns.db.alpha = a
			ns.Grid.Refresh()
			ns.Print("opacity " .. a)
		else
			ns.Print("usage: /hsd alpha 0.1-1 (now " .. ns.db.alpha .. ")")
		end
	elseif cmd == "labels" then
		ns.db.labels = not ns.db.labels
		ns.Grid.Refresh()
		ns.Print("level labels " .. (ns.db.labels and "on" or "off"))
	elseif cmd == "rebuild" then
		ns.Index.Start(true)
		ns.Print("re-indexing mobs")
	else
		ns.Print("/hsd [toggle] | size <n> | alpha <0-1> | labels | rebuild")
	end
end
