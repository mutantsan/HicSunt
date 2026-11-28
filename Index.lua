-- Which hostile mobs spawn on which world map, from QuestieDB's NPC spawn data.
-- One pass over every NPC runs in the background after login (a few ms per frame). After that,
-- the squares of a map are worked out when the map is first looked at, and kept.

local _, ns = ...

local Index = {}
ns.Index = Index

local AMBIENT_FACTION = 188   -- FactionTemplate of critters
local BUDGET_MS = 6

Index.ready = false
Index.progress = 0
Index.byMap = {}      -- uiMapID -> { npcID, ... }
Index.gridCache = {}  -- "uiMapID:cols:rows" -> grid

local areaToMap = {}  -- areaID -> uiMapID or false
local zoneDB

local function QuestieReady()
	if not (QuestieLoader and Questie and Questie.started and LibQuestieDB and LibQuestieDB.Npc) then return nil end
	if not zoneDB then
		local ok, z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
		if ok then zoneDB = z end
	end
	return zoneDB
end

local function MapOf(area)
	local m = areaToMap[area]
	if m == nil then
		local ok, id = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, area)
		m = (ok and type(id) == "number" and id > 0) and id or false
		-- Dungeon spawns use instance coordinates: only draw them on the dungeon's own map
		if m and zoneDB.IsDungeonZone and zoneDB.IsDungeonZone(area) then
			local info = C_Map.GetMapInfo(m)
			if not (info and info.mapType == 4) then m = false end
		end
		areaToMap[area] = m
	end
	return m
end
Index.MapOf = MapOf

local function MyFaction()
	local f = UnitFactionGroup("player")
	return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- A mob worth showing: hostile or neutral to you, has a level, isn't a critter.
local function Wanted(N, id, faction)
	local lo, hi = N.minLevel(id), N.maxLevel(id)
	lo = (lo and lo > 0) and lo or hi
	if not lo or lo <= 0 or lo > 63 then return false end
	local f = N.friendlyToFaction(id)
	if f == "AH" or (f and f == faction) then return false end
	if N.factionID(id) == AMBIENT_FACTION then return false end
	return true
end

local function Build()
	local N = LibQuestieDB.Npc
	local ids = N.GetAllIds()
	local faction = MyFaction()
	local byMap = {}
	local total = #ids
	local t0 = debugprofilestop()
	for i = 1, total do
		local id = ids[i]
		if Wanted(N, id, faction) then
			local seen
			local spawns = N.spawns(id)
			if type(spawns) == "table" then
				for area in pairs(spawns) do
					local m = MapOf(area)
					if m then
						seen = seen or {}
						seen[m] = true
					end
				end
			end
			local wps = N.waypoints(id)
			if type(wps) == "table" then
				for area in pairs(wps) do
					local m = MapOf(area)
					if m then
						seen = seen or {}
						seen[m] = true
					end
				end
			end
			if seen then
				for m in pairs(seen) do
					local list = byMap[m]
					if not list then list = {}; byMap[m] = list end
					list[#list + 1] = id
				end
			end
		end
		if debugprofilestop() - t0 > BUDGET_MS then
			Index.progress = i / total
			coroutine.yield()
			t0 = debugprofilestop()
		end
	end
	Index.byMap = byMap
	Index.gridCache = {}
	Index.ready = true
	Index.progress = 1
end

local runner = CreateFrame("Frame")
runner:Hide()
local co
runner:SetScript("OnUpdate", function(self)
	if not co then
		if not QuestieReady() then return end -- waiting for Questie to start
		co = coroutine.create(Build)
	end
	local ok, err = coroutine.resume(co)
	if not ok then
		self:Hide(); co = nil
		geterrorhandler()(err)
		return
	end
	if coroutine.status(co) == "dead" then
		self:Hide(); co = nil
		ns.Grid.OnIndexReady()
	end
end)

function Index.Start(force)
	if co then return end
	if Index.ready and not force then return end
	Index.ready = false
	Index.progress = 0
	runner:Show()
end

-- The squares of one map ------------------------------------------------------------

-- grid.cells[idx] = { lo, hi, elite, rare, count, mobs = { {id, name, lo, hi, rank, count}, ... } }
-- idx = row * cols + col + 1, with col/row starting at 0 in the top left.
function Index.Grid(uiMap, cols, rows)
	if not Index.ready then return nil end
	local key = uiMap .. ":" .. cols .. ":" .. rows
	local grid = Index.gridCache[key]
	if grid then return grid end

	local N = LibQuestieDB.Npc
	local cells = {}
	local any = false
	local function Add(id, perCell, x, y)
		if not x or not y or x < 0 or y < 0 or x > 100 or y > 100 then return end
		local c = math.min(cols - 1, math.floor(x / 100 * cols))
		local r = math.min(rows - 1, math.floor(y / 100 * rows))
		local idx = r * cols + c + 1
		perCell[idx] = (perCell[idx] or 0) + 1
	end

	for _, id in ipairs(Index.byMap[uiMap] or {}) do
		local perCell = {}
		local spawns = N.spawns(id)
		if type(spawns) == "table" then
			for area, points in pairs(spawns) do
				if MapOf(area) == uiMap and type(points) == "table" then
					for _, p in ipairs(points) do Add(id, perCell, p[1], p[2]) end
				end
			end
		end
		local wps = N.waypoints(id)
		if type(wps) == "table" then
			for area, paths in pairs(wps) do
				if MapOf(area) == uiMap and type(paths) == "table" then
					for _, path in ipairs(paths) do
						if type(path) == "table" then
							-- A patrol path marks the squares it crosses, counted once per mob
							local marked = {}
							for _, p in ipairs(path) do
								local x, y = p[1], p[2]
								if x and y and x >= 0 and y >= 0 then
									local c = math.min(cols - 1, math.floor(x / 100 * cols))
									local r = math.min(rows - 1, math.floor(y / 100 * rows))
									local idx = r * cols + c + 1
									if not marked[idx] and not perCell[idx] then
										marked[idx] = true
										perCell[idx] = 1
									end
								end
							end
						end
					end
				end
			end
		end

		if next(perCell) then
			local lo, hi = N.minLevel(id), N.maxLevel(id)
			lo = (lo and lo > 0) and lo or hi
			hi = (hi and hi >= lo) and hi or lo
			local rank = N.rank(id) or 0
			local name = N.name(id) or ("NPC " .. id)
			for idx, count in pairs(perCell) do
				local cell = cells[idx]
				if not cell then cell = { count = 0, mobs = {} }; cells[idx] = cell end
				cell.mobs[#cell.mobs + 1] = { id, name, lo, hi, rank, count }
				cell.count = cell.count + count
				any = true
			end
		end
	end

	-- Summarize each square. Rares don't set its color (unless that's all there is): one
	-- level 40 rare shouldn't paint a level 20 area red.
	for _, cell in pairs(cells) do
		local lo, hi, rlo, rhi
		for _, m in ipairs(cell.mobs) do
			local rank = m[5]
			if rank == 2 or rank == 4 then
				cell.rare = true
				rlo = rlo and math.min(rlo, m[3]) or m[3]
				rhi = rhi and math.max(rhi, m[4]) or m[4]
			else
				if rank == 1 or rank == 3 then cell.elite = true end
				lo = lo and math.min(lo, m[3]) or m[3]
				hi = hi and math.max(hi, m[4]) or m[4]
			end
		end
		cell.lo, cell.hi = lo or rlo, hi or rhi
		-- The square's color follows what you'll mostly run into: the level that three
		-- quarters of its spawns are at or under. One high mob doesn't turn a square red.
		local pool, total = {}, 0
		for _, m in ipairs(cell.mobs) do
			if lo == nil or not (m[5] == 2 or m[5] == 4) then
				pool[#pool + 1] = m
				total = total + m[6]
			end
		end
		table.sort(pool, function(a, b) return a[4] < b[4] end)
		local acc = 0
		for _, m in ipairs(pool) do
			acc = acc + m[6]
			cell.level = m[4]
			if acc >= total * 0.75 then break end
		end
		cell.level = cell.level or cell.hi
		table.sort(cell.mobs, function(a, b)
			if a[4] ~= b[4] then return a[4] > b[4] end
			if a[6] ~= b[6] then return a[6] > b[6] end
			return a[2] < b[2]
		end)
	end

	grid = { cols = cols, rows = rows, cells = cells, empty = not any }
	Index.gridCache[key] = grid
	return grid
end
