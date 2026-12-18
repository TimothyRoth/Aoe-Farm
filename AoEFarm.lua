--[[
AoE Farm - a small helper for shield AoE farming (built for a protection paladin on WoW Forever).

What it does:
  * Shield tile: the equipped shield's durability in percent, a colour and a bar, plus how
    many fresh shields are left in the bags.
  * Shield swap: when the equipped shield is nearly worn out, the freshest shield from the bags
    is put on - by itself (can be switched off), or with a swap key picked in the window. In a
    fight, where the game may refuse an addon, the player's own key press does it.
  * Bag tile: free bag slots. Gold tile: gold per hour from a ledger of what was looted,
    repair bills taken off, and a clock that can stand while AFK.
  * Dungeon runs: how many of the five an hour are used, and what each run brought.
  * One warning line: swap or repair the shield, weapon nearly broken, bags full, not attacking.
  * Bag marks: the cheapest stacks in the bags carry their vendor value in a frame, everything
    else a vendor pays for carries it as a plain number, what a vendor pays nothing for
    carries a 0. A keep list takes items out of that; grey items can be sold at a merchant
    by themselves.
  * A Reset dungeon button for a minute after leaving a dungeon.

/aoe opens the window with the session numbers and the settings.
README.md describes all of it.
]]

local ADDON = ...
local VERSION = "1.2.13"

local OFFHAND, MAINHAND = 17, 16
local LAST_BAG = 5            -- bags 0-4 and WoW Forever's fifth bag slot; an empty index is skipped
local MAX_KEY_SWAPS = 6       -- shields the swap key can cycle through in one fight
local SESSION_GAP = 20 * 60   -- a session older than this at login is over
local RESET_SECONDS = 60
local ATTACK_GRACE = 3        -- seconds without auto-attack in a fight before the warning
local WEAPON_LOW = 0.10       -- weapon durability fraction for the warning
local FRESH_MARGIN = 10       -- between fights: change only for a shield this much fresher
local RECENT = 10 * 60        -- the window of the "last 10 minutes" rate
local BINDING = "CLICK AoEFarmSwapButton:LeftButton"

-- Layout, in UI units from the screen centre. The defaults put the three tiles at the left end
-- of the bottom icon row of the prot aura HUD (31 unit icons, 32 apart, bars 18.5 below).
local TILE, TILE_Y, BAR_DY = 31, -258.5, -18.5
local SHIELD_X, BAG_X, GOLD_X = -96, -128, -160
local ALERT_Y = -43

local DEFAULTS = {
	enabled = true,       -- the whole addon; off = nothing is shown, swapped, marked or counted
	showShield = true,    -- the three tiles
	showBags = true,
	showGold = true,
	autoSwap = true,      -- put on the freshest shield without being asked
	swapPct = 1,          -- ... once the worn one is down to this many percent, or less
	freshBetween = false, -- ... and between fights already earlier, so it does not run out in the next one
	betweenPct = 25,      -- ... namely once the worn one is down to this many percent
	stage = true,         -- in a fight: lay the fresh shield ready for the next key press
	markCheap = true,     -- mark the cheapest stacks in the bags
	markCount = 3,
	cheapStyle = "frame",   -- how the cheapest stacks are marked: frame, glow, pulse
	cheapColor = "graded",  -- ... and in which colour (graded: red, orange, yellow by rank)
	markZero = true,        -- mark what a vendor pays nothing for
	zeroStyle = "glow",
	zeroColor = "blue",
	markAll = true,         -- the vendor value on every other stack a vendor pays for, as a plain number
	allColor = "coin",      -- ... in the colour of its coin (gold, silver, copper), or one colour
	destroyX = true,        -- an x on the bag item under the mouse: a click asks, a second one destroys the stack
	fillDelete = true,      -- fill in the word the game wants typed before a rare item is destroyed
	xCorner = "TOPRIGHT",   -- the corner of the bag button the x sits in
	destroyQuick = false,   -- grey items and common ones a vendor pays nothing for go on the first click, without the question
	warnShield = true,    -- "SWAP SHIELD", "LAST SHIELD - REPAIR", "SHIELD BROKEN - REPAIR"
	warnWeapon = true,    -- "WEAPON NEARLY BROKEN"
	warnBags = true,      -- "BAGS FULL"
	warnBagsNear = true,  -- "BAGS NEARLY FULL" ...
	bagsNear = 2,         -- ... at this many free slots or fewer
	warnAttack = true,    -- "NOT ATTACKING" in a fight
	sound = true,         -- a sound with a new shield warning
	showReset = true,     -- a "Reset dungeon" button for a minute after leaving one
	resetSize = 200,      -- ... this large, in percent of a tile's height
	netRepair = true,     -- repair bills come off the gold per hour
	pauseAFK = false,     -- on: the session clock stands while AFK, and stood while logged out
	countRuns = true,     -- count dungeon runs against the five an hour
	runGold = true,       -- say what a dungeon run brought
	sellJunk = false,     -- sell grey items when a merchant window opens
	sellQuality = 0,      -- what selling takes along: 0 grey only, 1 up to white, 2 up to green, 3 up to blue
	autoRepair = false,   -- repair everything when a merchant window opens, from the player's own gold
	history = true,       -- keep a line on each of the last sessions
	always = false,       -- show the tiles without a shield on
	tellNew = true,       -- say in chat when another player's AoE Farm is newer than this one
	minimapButton = true,
	locked = true,
	x = 0, y = 0,
}

-- Item classes that are never marked as "cheapest": consumables, bags, reagents, ammunition,
-- quest items, keys. Shields and soulbound gear are left out as well (see Scan).
local SKIP_CLASS = { [0] = true, [1] = true, [5] = true, [6] = true, [12] = true, [13] = true }

local db, cdb                 -- AoEFarmDB (account), AoEFarmCharDB (character: the session)
local C = C_Container
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local floor, abs, max, min, format = math.floor, math.abs, math.max, math.min, string.format

local S = {                   -- what the last scan found
	worn = {},                -- the off-hand: id, link, icon, isShield, cur, max
	spares = {},              -- shields in the bags, freshest first: bag, slot, id, link, cur, max
	cheap = {},               -- cheapest stacks: bag, slot, link, count, value
	zero = {},                -- stacks a vendor pays nothing for: bag, slot
	priced = {},              -- every stack a vendor pays for: bag, slot, value
	free = 0,                 -- free slots in ordinary bags
	freeSlots = {},           -- ... and where they are: bag, slot, in bag order
	inert = {},               -- a few stacks a "use" does nothing with (cloth, junk): bag, slot
	junk = {},                -- grey stacks a merchant pays for: bag, slot, id, value
	bagValue = 0,             -- vendor value of everything in the bags
	wornValue = 0,            -- vendor value of everything worn
	complete = false,         -- every item's data was there
	weaponLow = false,
}
local inCombat, attacking, attackStopped = false, false, 0
local swap = { tries = 0, at = 0, last = 0, combatOff = false }   -- the running attempt to change shields
local Render, CheckShield, UpdateKeyList, RefreshWindow, MarkBags, SetMoveMode   -- defined further down

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffAoE Farm|r: " .. msg)
end

local function Plain(v)       -- a number the addon may calculate with
	if type(v) ~= "number" then return nil end
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

local function Money(copper, short)
	local neg = copper < 0
	local c = floor(abs(copper) + 0.5)
	local g, s, k = floor(c / 10000), floor(c % 10000 / 100), c % 100
	local out
	if g > 0 then
		out = format("%d|cffffd700g|r %d|cffc7c7cfs|r", g, s)
	elseif s > 0 then
		out = short and format("%d|cffc7c7cfs|r", s) or format("%d|cffc7c7cfs|r %d|cffeda55fc|r", s, k)
	else
		out = format("%d|cffeda55fc|r", k)
	end
	return neg and ("-" .. out) or out
end

local function Clock(seconds)
	seconds = max(0, floor(seconds))
	return format("%d:%02d:%02d", floor(seconds / 3600), floor(seconds % 3600 / 60), seconds % 60)
end

local function Level(cur, maxv)     -- colour for a durability
	local f = (maxv and maxv > 0) and cur / maxv or 0
	if f > 0.5 then return 0.35, 1, 0.35 end
	if f > 0.2 then return 1, 0.82, 0 end
	return 1, 0.15, 0.1
end

-- "Worn out": at or under the percentage from the settings, and never less than one point,
-- so the change comes before the shield breaks.
local function LowAt(maxv)
	return max(1, math.ceil((maxv or 0) * (tonumber(db.swapPct) or 1) / 100))
end
local function IsLow(item)
	return item.cur <= LowAt(item.max)
end

local function Percent(cur, maxv)   -- for the tile: 1 as long as anything is left
	if not (maxv and maxv > 0) then return cur end
	return cur > 0 and max(1, floor(cur / maxv * 100 + 0.5)) or 0
end

-- ---------------------------------------------------------------------------------------------
-- Errors and what the client refused: kept in the saved variables, so they can be read later.
-- ---------------------------------------------------------------------------------------------

local function Diag()
	db.diag = db.diag or {}
	return db.diag
end

local shownError
local function OnError(err)
	local d = Diag()
	d.errors = d.errors or {}
	if #d.errors < 20 then
		d.errors[#d.errors + 1] = date("%Y-%m-%d %H:%M:%S") .. " " .. tostring(err) .. "\n" .. (debugstack and debugstack(2, 6, 0) or "")
	end
	if not shownError then
		shownError = true
		Print("something went wrong (kept for the author in the saved variables): " .. tostring(err))
	end
end

local unpack = unpack or table.unpack
local function Safe(fn, ...)
	local n = select("#", ...)
	if n == 0 then return xpcall(fn, OnError) end
	local args = { ... }          -- plain Lua 5.1 xpcall passes no arguments on
	return xpcall(function() return fn(unpack(args, 1, n)) end, OnError)
end

-- ---------------------------------------------------------------------------------------------
-- Scan: bags and worn items
-- ---------------------------------------------------------------------------------------------

local function ScanWorn()
	local w = S.worn
	local id = GetInventoryItemID("player", OFFHAND)
	w.id, w.isShield, w.cur, w.max = id, false, nil, nil
	w.link = id and GetInventoryItemLink("player", OFFHAND)
	w.icon = id and GetInventoryItemTexture("player", OFFHAND)
	if id then
		local _, _, _, loc = GetItemInfoInstant(id)
		w.isShield = loc == "INVTYPE_SHIELD"
		local cur, maxv = GetInventoryItemDurability(OFFHAND)
		w.cur, w.max = Plain(cur), Plain(maxv)
	end

	local value, complete, counts = 0, true, {}
	for slot = 1, 19 do
		local link = GetInventoryItemLink("player", slot)
		local wornID = GetInventoryItemID("player", slot)
		if wornID then counts[wornID] = (counts[wornID] or 0) + 1 end
		if link then
			local name, _, _, _, _, _, _, _, _, _, price = GetItemInfo(link)
			if name then value = value + (price or 0) else complete = false end
		end
	end
	for bag = 1, LAST_BAG do            -- the bags themselves: one that is taken off is no loot
		local inv = C.ContainerIDToInventoryID and C.ContainerIDToInventoryID(bag)
		local bagID = inv and GetInventoryItemID("player", inv)
		if bagID then counts[bagID] = (counts[bagID] or 0) + 1 end
	end
	S.wornValue, S.wornCount = value, counts

	local cur, maxv = GetInventoryItemDurability(MAINHAND)
	cur, maxv = Plain(cur), Plain(maxv)
	S.weaponLow = cur and maxv and maxv > 0 and cur / maxv <= WEAPON_LOW or false
	return complete
end

-- The session and the merchant code further down hang on this table; the bag scan needs one of its functions.
local Loot = { open = {}, quietUntil = 0, ROWS = 12, KEEP_ROWS = 4, PAST = 5, RUNS = 5, HOUR = 3600, SAME_RUN = 30 * 60 }
function Loot.Sells(info, classID)  -- is that stack of a kind selling takes along?
	local q, top = info.quality, tonumber(db.sellQuality) or 0
	if type(q) ~= "number" or info.isBound then return false end
	return q == 0 or (q <= top and top <= 3 and not SKIP_CLASS[classID or -1])
end

local function ScanBags()
	local spares, cheap, freeSlots, zero, counts, inert, junk, priced = {}, {}, {}, {}, {}, {}, {}, {}
	local keep = db.keep or {}          -- item ids the player keeps: never marked, never sold
	local free, value, complete = 0, 0, true
	local spellOf = (C_Item and C_Item.GetItemSpell) or GetItemSpell
	for bag = 0, LAST_BAG do
		local slots = C.GetContainerNumSlots(bag) or 0
		if slots > 0 then
			local f, family = C.GetContainerNumFreeSlots(bag)
			local ordinary = (family or 0) == 0
			if ordinary then free = free + (f or 0) end
			for slot = 1, slots do
				local info = C.GetContainerItemInfo(bag, slot)
				local id = info and info.itemID
				if not id then
					if ordinary then freeSlots[#freeSlots + 1] = { bag = bag, slot = slot } end
				else
					local link, count = info.hyperlink, info.stackCount or 1
					counts[id] = (counts[id] or 0) + count
					local _, _, _, loc, _, classID = GetItemInfoInstant(id)
					local name, _, _, _, _, _, _, _, _, _, price = GetItemInfo(link or id)
					if not name then
						complete = false
					else
						local stack = info.hasNoValue and 0 or (price or 0) * count
						value = value + stack
						-- nothing to put on, drink, read, open or start a quest with
						if #inert < 4 and spellOf and (loc == nil or loc == "" or loc == "INVTYPE_NON_EQUIP_IGNORE") and classID ~= 0 and classID ~= 12
							and not info.hasLoot and not info.isReadable and not spellOf(id) then
							inert[#inert + 1] = { bag = bag, slot = slot }
						end
						if loc == "INVTYPE_SHIELD" then
							local cur, maxv = C.GetContainerItemDurability(bag, slot)
							cur, maxv = Plain(cur), Plain(maxv)
							-- Only shields that are bound to the player: one that would bind when
							-- put on, or a shield that just dropped, is never touched.
							if cur and maxv and maxv > 0 and info.isBound then
								spares[#spares + 1] = { bag = bag, slot = slot, id = id, link = link, icon = info.iconFileID, cur = cur, max = maxv }
							end
						elseif keep[id] then
							-- on the keep list: no mark
						elseif stack > 0 and not SKIP_CLASS[classID or -1]
							and not (info.isBound and (classID == 2 or classID == 4)) then
							cheap[#cheap + 1] = { bag = bag, slot = slot, id = id, link = link, icon = info.iconFileID, count = count, value = stack }
						elseif stack == 0 and classID ~= 12 and classID ~= 13 and id ~= 6948
							and not (info.isBound and (classID == 2 or classID == 4)) then
							-- worth nothing to a vendor (quest items, keys, the hearthstone and bound
							-- gear are left alone)
							local quest = C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
							if not (type(quest) == "table" and (quest.isQuestItem or quest.questID)) then
								zero[#zero + 1] = { bag = bag, slot = slot }
							end
						end
						-- what carries its price: whatever a vendor pays for, but for the keep list
						-- and the player's own (bound) shields
						if stack > 0 and not keep[id] and not (loc == "INVTYPE_SHIELD" and info.isBound) then
							priced[#priced + 1] = { bag = bag, slot = slot, value = stack }
						end
						-- what selling sells: grey and worth something, and up to the quality the
						-- player chose what is no food, potion, bag, reagent, quest item or key -
						-- never a bound item, never what is on the keep list
						if Loot.Sells(info, classID) and stack > 0 and not keep[id] then
							junk[#junk + 1] = { bag = bag, slot = slot, id = id, value = stack }
						end
					end
				end
			end
		end
	end
	table.sort(spares, function(a, b)
		if a.cur ~= b.cur then return a.cur > b.cur end
		if a.max ~= b.max then return a.max > b.max end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	table.sort(cheap, function(a, b)
		if a.value ~= b.value then return a.value < b.value end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	for i = #cheap, (db.markCount or 3) + 1, -1 do cheap[i] = nil end
	local fresh = 0                -- spares worth counting on: not at the swap threshold, not in the red
	for _, sp in ipairs(spares) do
		if not IsLow(sp) and sp.cur / sp.max > 0.2 then fresh = fresh + 1 end
	end
	S.fresh = fresh
	S.spares, S.cheap, S.zero, S.free, S.freeSlots, S.bagValue, S.bagCount = spares, cheap, zero, free, freeSlots, value, counts
	S.inert, S.junk, S.priced = inert, junk, priced
	return complete
end

-- ---------------------------------------------------------------------------------------------
-- Session: gold per hour from a ledger of what was looted
--
-- The ledger lives in the saved variables of the character: the coins that came in, and how
-- many of each item. So selling, repairing, banking or mailing changes nothing. A gain is found
-- by comparing what the character owns (bags and worn items together, so changing shields is
-- no gain) and its coins with the look before - and it only counts while no merchant, mailbox,
-- bank, trade or auction window is open.
--
-- Around the ledger: a repair bill paid at a merchant is taken off (its own switch), the clock
-- stands while the player is AFK (its own switch), and dungeon runs are counted - against the
-- five an hour the game allows, and for what each of them brought.
-- ---------------------------------------------------------------------------------------------

function Loot.Away()                -- with a merchant, the mail, the bank, a trade, the auction house
	return next(Loot.open) ~= nil or GetTime() < Loot.quietUntil
end

local function SessionActive()
	return cdb.session and cdb.session.coin ~= nil
end

local samples                      -- for the rate of the last minutes, see below

function Loot.Elapsed(s)            -- the session clock: it stands while AFK
	return max(0, ((db.pauseAFK and s.afk) or time()) - s.start - (s.away or 0))
end

function Loot.Total(s)              -- what the session brought: coins and loot, less the repairs
	return s.coin + (s.itemValue or 0) - (db.netRepair and s.repair or 0)
end

function Loot.Skip(s, seconds)      -- time that does not count: AFK, logged out
	if seconds <= 0 then return end
	s.away = (s.away or 0) + seconds
	for _, sample in ipairs(samples) do sample.t = sample.t + seconds end
end

function Loot.Afk()                 -- with every tick: does the clock stand?
	local s = cdb.session
	if not (s and s.coin) then return end
	local away = not inCombat and UnitIsAFK and UnitIsAFK("player")
	if issecretvalue and issecretvalue(away) then return end    -- the game keeps it to itself at times: leave the clock as it is
	local afk = db.pauseAFK and away and true or false
	if afk and not s.afk then
		s.afk = time()
	elseif s.afk and not afk then
		if db.pauseAFK then Loot.Skip(s, time() - s.afk) end
		s.afk = nil
	end
end

function Loot.Recount()             -- after a switch that changes what the session is worth
	local s = cdb.session
	if s and s.coin then s.now = Loot.Total(s) end
	for i = #samples, 1, -1 do samples[i] = nil end
end

-- A repair: at an open merchant window the bill for repairing everything went down.
function Loot.Repair()
	local cost = (Loot.open.MERCHANT_SHOW and GetRepairAllCost) and Plain(GetRepairAllCost()) or nil
	local before = Loot.bill
	Loot.bill = cost
	local s = cdb.session
	if cost and before and cost < before and s and s.coin and db.enabled then
		s.repair = (s.repair or 0) + (before - cost)
		s.now = Loot.Total(s)
	end
end

-- Dungeon runs. A run is counted when a dungeon is entered that is not the one just left:
-- another one, or the same after a reset or after half an hour outside. It stops counting an
-- hour after it was left. Kept for the character, also while the addon is switched off, so the
-- number is right when it is switched on.
function Loot.Runs()                -- how many count right now, and the seconds until one is free
	local runs, now = cdb.runs or {}, time()
	while runs[1] and runs[1].left and now - runs[1].left >= Loot.HOUR do table.remove(runs, 1) end
	local full = runs[#runs - Loot.RUNS + 1]            -- an hour after this one was left, one is free
	return #runs, full and full.left and (full.left + Loot.HOUR - now) or nil
end

function Loot.RunsText()            -- "3 of 5 dungeon runs this hour", and whether that is all of them
	local n, free = Loot.Runs()
	local text = format("%d of %d dungeon runs this hour", n, Loot.RUNS)
	if n >= Loot.RUNS then
		text = text .. (free and (", the next is free in " .. Clock(free)) or ", the next is free an hour after you leave")
	end
	return text, n >= Loot.RUNS
end

function Loot.Enter()               -- walked into a dungeon: a new run, or back into the last one?
	local now = time()
	local name, _, _, _, _, _, _, map
	if GetInstanceInfo then name, _, _, _, _, _, _, map = GetInstanceInfo() end
	local where = map or name or "?"
	-- the wings of one dungeon (Scarlet Monastery) share its map id; the map of the entrance tells them apart
	local wing = C_Map and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit("player")) or nil
	cdb.runs = cdb.runs or {}
	local last = cdb.runs[#cdb.runs]
	if last and last.where == where and (not (last.wing and wing) or last.wing == wing)
		and not last.reset and now - (last.left or now) < Loot.SAME_RUN then
		last.left = nil                 -- back inside the same one
		last.wing = last.wing or wing
		return
	end
	if last and not last.left then last.left = now end        -- never seen leaving
	local s = cdb.session
	local live = s and s.coin
	cdb.runs[#cdb.runs + 1] = { at = now, where = where, wing = wing, sess = live and s.start or nil,
		base = live and (s.coin + (s.itemValue or 0)) or 0 }
	if db.enabled and db.countRuns then Print(Loot.RunsText() .. ".") end
end

function Loot.Leave(quiet)          -- walked out: what the run brought
	local run = cdb.runs and cdb.runs[#cdb.runs]
	if not run or run.left then return end
	run.left = time()
	local s = cdb.session
	if not (s and s.coin) then return end
	local g = s.coin + (s.itemValue or 0) - (run.sess == s.start and run.base or 0)
	local d = run.left - run.at
	if g <= 0 then return end           -- walked in and out again: no run to speak of
	local sum = s.runs or { n = 0, g = 0, d = 0 }
	s.runs = sum
	if run.sid == s.start then          -- left once before (a corpse run): count it anew
		sum.g, sum.d = sum.g - run.g, sum.d - run.d
	else
		sum.n = sum.n + 1
	end
	run.g, run.d, run.sid = g, d, s.start
	sum.g, sum.d, sum.lastG, sum.lastD = sum.g + g, sum.d + d, g, d
	if db.enabled and db.runGold and not quiet then
		Print(format("that run: %s in %s", Money(g), Clock(d))
			.. (sum.n > 1 and format(" (%d runs, on average %s in %s).", sum.n, Money(sum.g / sum.n), Clock(sum.d / sum.n)) or "."))
	end
end

function Loot.WasReset()            -- the dungeons were reset: walking in again is a new run
	local run = cdb.runs and cdb.runs[#cdb.runs]
	if run and run.left then run.reset = true end
end

function Loot.RunLine()             -- for the loot page: on one line, and broken in two where that is too wide
	local sum = cdb.session and cdb.session.runs
	if not (sum and sum.n > 0) then return nil end
	if sum.n == 1 then return format("1 dungeon run: %s in %s", Money(sum.g, true), Clock(sum.d)) end
	local average = format("%d dungeon runs: on average %s in %s", sum.n, Money(sum.g / sum.n, true), Clock(sum.d / sum.n))
	local last = format("the last: %s in %s", Money(sum.lastG, true), Clock(sum.lastD))
	return average .. "   -   " .. last, average .. "\n" .. last
end

-- A small line of the Loot tab. It goes on one line if it is no wider than the card; if it is,
-- the text broken where it reads best is taken. `measure` is a font string without a width, so
-- it says how wide a text really is. Returns how many lines the text takes.
function Loot.Fit(fs, measure, whole, broken, width)
	local function Lines(text)
		local n = 0
		for part in (text .. "\n"):gmatch("(.-)\n") do
			measure:SetText(part)
			local w = Plain(measure:GetStringWidth())
			n = n + max(1, math.ceil((w or 0) / width))
		end
		return n
	end
	local text = whole
	if broken and Lines(whole) > 1 then text = broken end
	fs:SetText(text)
	return text == "" and 0 or Lines(text)
end
local function StartSession()
	cdb.session = { start = time(), seen = time(), xp = 0, coin = 0, items = {}, itemValue = 0, base = 0, now = 0 }
	for i = #samples, 1, -1 do samples[i] = nil end
end

-- A session that is over leaves one line behind: the last few are listed on the Loot tab.
function Loot.Past(s, elapsed)
	local looted = s.coin + (s.itemValue or 0)
	if not db.history or elapsed < 60 or looted <= 0 then return end       -- nothing worth a line
	local list = cdb.past
	if type(list) ~= "table" then list = {}; cdb.past = list end
	table.insert(list, 1, { start = s.start, time = elapsed, coin = s.coin, items = s.itemValue or 0, repair = s.repair or 0 })
	for i = #list, Loot.PAST + 1, -1 do list[i] = nil end
end
function Loot.Forget() cdb.past = nil end

function Loot.New()                 -- the player ends the session; the next fight starts a new one
	local s = cdb.session
	if s and s.coin then
		local total, elapsed, looted = Loot.Total(s), Loot.Elapsed(s), s.coin + (s.itemValue or 0)
		Loot.Past(s, elapsed)
		Print(format("session ended: %s, %s looted%s, %s per hour. The next fight starts a new one.",
			Clock(elapsed), Money(looted), total < looted and (" (" .. Money(total) .. " after repairs)") or "",
			Money(total / max(60, elapsed) * 3600, true)))
	else
		Print("no session running - the next fight starts one.")
	end
	cdb.session = nil
	for i = #samples, 1, -1 do samples[i] = nil end
end

function Loot.Items()               -- after a scan: which items are new
	local owned = {}
	for id, count in pairs(S.bagCount or {}) do owned[id] = count end
	for id, count in pairs(S.wornCount or {}) do owned[id] = (owned[id] or 0) + count end
	local before = Loot.owned
	Loot.owned = owned
	local s = cdb.session
	if not (before and s and s.coin and db.enabled) or Loot.Away() then return end
	for id, count in pairs(owned) do
		local gained = count - (before[id] or 0)
		if gained > 0 then s.items[id] = (s.items[id] or 0) + gained end
	end
end

function Loot.Coins()               -- when the money changes: coins that came in
	local money = Plain(GetMoney())
	local before = Loot.money
	Loot.money = money
	local s = cdb.session
	if not (money and before and s and s.coin and db.enabled) or Loot.Away() then return end
	if money > before then s.coin = s.coin + (money - before) end
end

function Loot.Value(s)              -- the items at vendor price, and whether every price was known
	local value, complete = 0, true
	for id, count in pairs(s.items) do
		local name, _, _, _, _, _, _, _, _, _, price = GetItemInfo(id)
		if name then value = value + (price or 0) * count else complete = false end
	end
	return value, complete
end

local function UpdateSession()
	Loot.Items()
	local s = cdb.session
	if not (s and s.coin and db.enabled) then return end
	s.seen = time()
	local value, complete = Loot.Value(s)
	if complete then s.itemValue = value end          -- else: the number waits for the item data
	s.now = Loot.Total(s)
end

-- What the gold per hour is made of: label, text, copper per hour.
function Loot.Lines()
	local s = cdb.session
	if not (s and s.coin) then return { { "Starts with your first fight", "" } } end
	local elapsed = max(60, Loot.Elapsed(s))
	local items = s.itemValue or 0
	local total = s.coin + items
	local function Line(label, value, share)
		local perHour = value / elapsed * 3600
		if share and total > 0 then label = label .. format("  (%d%%)", floor(value / total * 100 + 0.5)) end
		return { label, Money(perHour, true) .. " per hour", perHour }
	end
	local lines = { Line("Raw gold", s.coin, true), Line("Loot at vendor price", items, true) }
	local repair = db.netRepair and s.repair or 0
	if repair > 0 then
		lines[3] = Line("Repairs", -repair)
		lines[4] = Line("Left after repairs", total - repair)
	else
		lines[3] = Line("Total", total)
	end
	lines[#lines + 1] = { "Looted in " .. Clock(Loot.Elapsed(s)), Money(total, true) }
	return lines
end

-- The rate over the last ten minutes, from a sample a minute (kept in memory only).
samples = {}
local function Sample()
	local s = cdb.session
	if not (s and s.now) or s.afk then return end     -- no samples while the clock stands
	local now = time()
	local last = samples[#samples]
	if last and now - last.t < 60 then return end
	samples[#samples + 1] = { t = now, worth = s.now }
	while #samples > 1 and now - samples[2].t >= RECENT do table.remove(samples, 1) end
end

local function RecentRate()        -- copper per hour, or nil before two minutes of samples
	local s, first = cdb.session, samples[1]
	if not (s and s.now and first) then return nil end
	local elapsed = ((db.pauseAFK and s.afk) or time()) - first.t
	if elapsed < 120 then return nil end
	return (s.now - first.worth) / elapsed * 3600
end

local function Rate()              -- copper per hour, or nil without a session
	local s = cdb.session
	if not (s and s.base and s.now) then return nil end
	local elapsed = max(60, Loot.Elapsed(s))
	return (s.now - s.base) / elapsed * 3600
end

local lastXP, lastXPMax
local function TrackXP()
	local xp, xpMax = Plain(UnitXP("player")), Plain(UnitXPMax("player"))
	if not (xp and xpMax) then return end
	if lastXP and cdb.session then
		-- less experience than before means a level-up in between
		local gain = xp >= lastXP and xp - lastXP or (lastXPMax - lastXP) + xp
		if gain > 0 then cdb.session.xp = (cdb.session.xp or 0) + gain end
	end
	lastXP, lastXPMax = xp, xpMax
end

-- ---------------------------------------------------------------------------------------------
-- Shield swap
--
-- Outside a fight the addon simply puts the shield on. In a fight the client may refuse that
-- to an addon, so there are three ways, each used only until the client has refused it:
--   1. put it on directly;
--   2. lay it ready: move the fresh shield into the launch slot, an empty bag slot the secure
--      buttons point at. The next press of the swap key - or of any macro of the player's that
--      clicks AoEFarmAuto, an ability macro for example - puts it on;
--   3. the swap key's own list of shields, written before the fight - only while there is no
--      launch slot, so that no key press ever "uses" a slot a shield has left. An ability
--      macro goes through the same list, but only while no sound shield is on: the game's
--      own macro condition [noworn:Shields] decides that, at the moment of the press.
-- ---------------------------------------------------------------------------------------------

local launch                 -- { bag, slot }: this fight's launch slot; only changes out of combat
local stage = { at = 0, last = -10, moved = -10, tries = 0, off = false, listed = 0 }
local hasAbilityMacro = false

local function AtLaunch(item)
	return launch ~= nil and item.bag == launch.bag and item.slot == launch.slot
end

-- The shield lying ready in the launch slot, if it is fresher than the worn one.
local function Staged()
	if not launch then return nil end
	for _, sp in ipairs(S.spares) do
		if AtLaunch(sp) then return sp.cur > (S.worn.cur or 0) and sp or nil end
	end
	return nil
end

-- The shield to put on: the freshest in the bags, if it is better than the worn one.
-- `force` is the player asking; otherwise only once the worn shield is down to the threshold.
local function Wanted(force)
	local w = S.worn
	if not (w.isShield and w.cur) then return nil end
	local best = S.spares[1]
	if not best or best.cur <= w.cur then return nil end
	if force then return best end
	-- Between fights the change comes earlier, at a percentage of its own: a shield that is
	-- that far down may not last the next fight, and in a fight the game may refuse the change.
	-- (Without the automatic swap this only brings the SWAP SHIELD line up earlier.)
	if db.freshBetween and not inCombat and best.cur - w.cur >= FRESH_MARGIN
		and w.cur <= math.ceil((w.max or 0) * (tonumber(db.betweenPct) or 25) / 100) then
		return best
	end
	if not IsLow(w) then return nil end
	if not IsLow(best) or w.cur == 0 then return best end
	return nil
end

-- What one fight costs a shield: the largest loss in one of the last five fights.
local fightWear, wearFrom = 0, nil
local function PullWear()
	local most = 0
	for _, v in ipairs(cdb.wear or {}) do
		if v > most then most = v end
	end
	return most
end

local function TrackWear()          -- after every look at the worn shield
	local w = S.worn
	if inCombat and wearFrom and wearFrom.id == w.id and w.cur and w.cur < wearFrom.cur then
		fightWear = fightWear + (wearFrom.cur - w.cur)
	end
	wearFrom = (w.isShield and w.cur) and { id = w.id, cur = w.cur } or nil
	-- a broken shield on the arm: does the game's macro condition still call it worn?
	if w.isShield and w.cur == 0 and swap.wornOK and swap.brokenAsked ~= w.id then
		swap.brokenAsked = w.id                                -- once per shield
		local fine, worn = pcall(SecureCmdOptionParse, "[worn:" .. swap.kind .. "] 1")
		if fine then db.brokenWorn = worn and true or false end
	end
end

local function FightOver()
	if fightWear > 0 and not UnitIsDeadOrGhost("player") then
		cdb.wear = cdb.wear or {}
		table.insert(cdb.wear, fightWear)
		while #cdb.wear > 5 do table.remove(cdb.wear, 1) end
	end
	fightWear = 0
end

local function CursorBusy()
	return (GetCursorInfo and GetCursorInfo() ~= nil) or (SpellIsTargeting and SpellIsTargeting()) or false
end

local function HandsTied()          -- no moving of items right now
	return UnitIsDeadOrGhost("player") or CursorBusy()
		or (HasFullControl and not HasFullControl())      -- stunned, feared, charmed
		or (InRepairMode and InRepairMode()) or false     -- the merchant's repair cursor
end

local function SwapKey()
	return GetBindingKey and GetBindingKey(BINDING) or nil
end

local function DirectOff()          -- way 1 is refused in a fight
	return swap.combatOff or db.combatBlocked ~= nil
end

local function StageOff()           -- way 2 is refused in a fight
	return stage.off or db.stageBlocked ~= nil
end

local function CanStage()
	return db.stage and launch ~= nil and not StageOff()
end

local function Note(key)
	local d = Diag()
	d[key] = d[key] or {}
	return d[key]
end

local function Move(bag, slot, toBag, toSlot)
	C.PickupContainerItem(bag, slot)
	if CursorBusy() then C.PickupContainerItem(toBag, toSlot) end
	if CursorBusy() then ClearCursor() end
end

local function DirectFailed(why)
	if DirectOff() then return end
	swap.combatOff = true
	db.combatBlocked = why
	local n = Note("combatSwap")
	n.failed, n.why = (n.failed or 0) + 1, why
	if swap.quiet then swap.quiet = nil return end          -- found out again after a patch: nothing new to say
	local key = SwapKey()
	local how
	if key then
		how = (db.stage and not StageOff()) and ("From now on the fresh shield is placed ready and SWAP SHIELD shows: one press of " .. key .. " puts it on.")
			or ("Press " .. key .. " when SWAP SHIELD shows.")
	elseif swap.hasMacro then
		how = "Press your swap macro when SWAP SHIELD shows."
	else
		how = "When SWAP SHIELD shows, right-click the fresh shield in your bags. After the fight pick a swap key in /aoe > Shield swap: one press then does it."
	end
	Print("the game does not let an addon put a shield on in the middle of a fight. " .. how)
end

-- A press of the swap key or of a macro in a fight that put no shield on: noted with the
-- reason (AoEFarmDB.diag.key / .auto), and for the swap key said once in a while.
-- What a press runs: db.keyWay is the one in use, db.keyRefused says that none of them put a
-- shield on. Seen on WoW Forever 1.60.1 (2026-12-10), with the press coming from a macro that
-- clicks the button: macro text with "/use" or "/equip" does nothing in a fight, an item
-- button puts the shield on. So that is the first way; the macro texts are what is left to
-- try where it should fail. ("/equip" and an item button take a shield that differs from the
-- worn one by its link: of two identical spares the game picks one.)
-- The first way leaves macro text out altogether: the button becomes one of the game's own
-- "item" buttons for that bag slot. Such a button has no [combat] of its own, so its snippet
-- hands it the slot in a fight only and takes it away again on any press outside one.
swap.WAYS = { "%d %d", "/use [combat] %d %d", "/equip [combat] %d %d" }
function swap.Way() return (db.keyWay and swap.WAYS[db.keyWay]) and db.keyWay or 1 end
function swap.Kind() return swap.Way() == 1 and "item" or "macro" end
function swap.Line(bag, slot)
	return format(swap.WAYS[swap.Way()], bag, slot)
end
function swap.Ran(button)           -- what a press of that button has just run, "" for nothing
	if button:GetAttribute("type") == "item" then
		local item = button:GetAttribute("item")
		return item and ("item " .. item) or ""
	end
	return button:GetAttribute("macrotext") or ""
end
function swap.NextWay(quiet)        -- the way in use put nothing on
	local way = swap.Way()
	if way < #swap.WAYS then
		db.keyWay = way + 1
		if not quiet then Print("the game did nothing with that key press. From the next fight on the swap key tries another way.") end
	elseif not db.keyRefused then
		db.keyRefused = true
		if not quiet then Print("the game puts no shield on for a key press in a fight, whatever the way. In a fight only a right-click on the shield in your bags is left.") end
	end
	swap.dirty = true                   -- the buttons are written anew after the fight
end
function swap.Mark() return tostring(S.worn.id) .. ":" .. tostring(S.worn.cur) end
function swap.Refused(text)         -- what the game said within a second of such a press
	local p = swap.press
	if not (p and type(text) == "string" and GetTime() - p.at <= 1) then return end
	if not p.err then p.err = text elseif #p.err < 150 and not p.err:find(text, 1, true) then p.err = p.err .. " | " .. text end
end
function swap.Log(p, result)         -- the last twelve presses, one line each: "<list index> <what ran> -> <result> [<what the game said>]"
	local n = Note(p.who)
	n.log = n.log or {}
	n.log[#n.log + 1] = format("%s %s -> %s%s", tostring(p.idx or "-"), tostring(p.line), result, p.err and (" [" .. p.err .. "]") or "")
	if #n.log > 12 then table.remove(n.log, 1) end
end
function swap.PressFailed()
	local p = swap.press
	swap.press = nil
	local n = Note(p.who)
	if p.from ~= swap.Mark() then       -- another shield is on after all
		n.ok = (n.ok or 0) + 1
		swap.wayFails, db.keyRefused = 0, nil
		return swap.Log(p, "ok")
	end
	n.failed = (n.failed or 0) + 1
	n.err = p.err or n.err              -- the last thing the game said to a failed press
	local bag, slot = (p.line or ""):match("(%d+) (%d+)$")
	local info = bag and C.GetContainerItemInfo(tonumber(bag), tonumber(slot))
	local say
	if not p.line then
		n.why = "the click did not run"
		say = "the swap key was pressed, but the game did not run it."
	elseif p.line == "" then
		n.why = stage.listed == 0 and "no shield in the list" or "list used up"
		say = stage.listed == 0 and "the swap key has no fresh shield for this fight."
			or "the swap key has used up its fresh shields for this fight."
	elseif not info then
		n.why = "slot empty: " .. p.line
		say = "the swap key found the bag slot of its shield empty."
	else
		n.why = "not put on: " .. p.line .. " (item " .. tostring(info.itemID) .. ")"
		say = "the swap key was pressed, but the game did not put the shield on."
		-- twice without a success in between, and not while stunned or the like: this way does not work here
		if not HandsTied() then
			swap.wayFails = (swap.wayFails or 0) + 1
			if swap.wayFails >= 2 then
				swap.wayFails = 0
				swap.NextWay()
			end
		end
	end
	if p.err and p.line and p.line ~= "" then say = say .. " The game said: " .. p.err end
	swap.Log(p, n.why)
	if p.who == "key" and GetTime() - (swap.saidPress or -60) > 20 then
		swap.saidPress = GetTime()
		Print(say)
	end
end

local function Verify()
	if swap.at == 0 then return end          -- already settled by the equipment event
	if swap.press and GetTime() - swap.press.at < 0.8 then return end    -- a later press: its own check is coming
	swap.at = 0
	Safe(function()
		ScanWorn()
		if swap.press then swap.PressFailed() end
		-- Five tries without effect and never a success: the client refuses. (After a success,
		-- no effect means a stun or the like, and it is simply tried again.)
		if swap.wasCombat and swap.tries >= 5 and not Note("combatSwap").ok and Wanted(swap.force) then
			DirectFailed("no effect after " .. swap.tries .. " tries")
		end
		CheckShield()
		Render()
	end)
end

local function TrySwap(target, force)       -- way 1, and the only way needed outside a fight
	local now = GetTime()
	if now - swap.at < 0.8 then return end                    -- an attempt is still open
	if HandsTied() then return end
	local combat = InCombatLockdown() and true or false
	if combat and DirectOff() then return end
	if swap.tries >= 6 then                                   -- given up; once more after half a minute
		if now - swap.last < 30 then return end
		swap.tries = 0
	end
	local info = C.GetContainerItemInfo(target.bag, target.slot)
	if not info or info.itemID ~= target.id then return end   -- the bags changed; the next scan retries
	if info.isLocked or IsInventoryItemLocked(OFFHAND) then return end   -- still moving; the ticker retries
	swap.tries = swap.tries + 1
	swap.at, swap.last, swap.wasCombat, swap.force = now, now, combat, force
	C.PickupContainerItem(target.bag, target.slot)
	if CursorBusy() then EquipCursorItem(OFFHAND) end
	if CursorBusy() then ClearCursor() end
	C_Timer.After(0.9, Verify)
end

local function StageFailed(why)
	if StageOff() then return end
	stage.off = true
	db.stageBlocked = why
	local n = Note("stage")
	n.failed, n.why = (n.failed or 0) + 1, why
end

local function StageVerify()
	if stage.at == 0 then return end
	stage.at = 0
	Safe(function()
		local info = launch and C.GetContainerItemInfo(launch.bag, launch.slot)
		local n = Note("stage")
		if info and info.itemID == stage.id then
			n.ok = (n.ok or 0) + 1
			stage.tries = 0
		elseif stage.tries >= 3 and not n.ok then
			StageFailed("no effect after " .. stage.tries .. " tries")
		end
		CheckShield()
		Render()
	end)
end

local function Stage(target)                -- way 2: the fresh shield into the launch slot
	if not launch or AtLaunch(target) then return end         -- nowhere to put it, or it is there
	if Loot.open.MERCHANT_SHOW then return end                -- there a "use" would sell it
	local now = GetTime()
	if now - stage.at < 0.8 or now - stage.moved < 0.8 or stage.tries >= 3 or HandsTied() then return end
	-- Whatever lies in the launch slot changes places with the shield, so this needs no free slot.
	local there = C.GetContainerItemInfo(launch.bag, launch.slot)
	if there and there.isLocked then return end
	local info = C.GetContainerItemInfo(target.bag, target.slot)
	if not info or info.itemID ~= target.id or info.isLocked then return end
	stage.tries = stage.tries + 1
	stage.at, stage.last, stage.id = now, now, target.id
	Move(target.bag, target.slot, launch.bag, launch.slot)
	C_Timer.After(0.9, StageVerify)
end

-- In a fight the launch slot may only hold a shield that is waiting to be put on. Anything
-- else - the worn-out shield that just came off, or loot - is moved out at once, because the
-- secure buttons "use" whatever lies there. With full bags it changes places with a stack a
-- "use" does nothing with (cloth, junk), if there is one. At an open merchant window a "use"
-- sells: there even the shield that lies ready is taken out again, and nothing is harmless.
local function KeepLaunchClear()
	if not (launch and InCombatLockdown()) or StageOff() then return end
	local info = C.GetContainerItemInfo(launch.bag, launch.slot)
	local selling = Loot.open.MERCHANT_SHOW
	if not info or (Staged() and not selling) then return end
	local now = GetTime()
	if now - stage.moved < 0.8 or now - stage.at < 0.8 or info.isLocked or HandsTied() then return end
	local to = S.freeSlots[#S.freeSlots]
	if not to and not selling then
		for _, it in ipairs(S.inert) do
			if AtLaunch(it) then return end      -- what lies there is harmless already
			to = to or it
		end
	end
	if not to then return end                -- nothing of the kind: it stays until the fight ends
	stage.moved, stage.last = now, now
	Move(launch.bag, launch.slot, to.bag, to.slot)
end

-- Straight from the bag events: the moment something lands in the launch slot, look and clear.
local function LaunchWatch()
	-- also while the addon is switched off: the secure buttons stay written until the fight ends
	if not (launch and InCombatLockdown()) then return end
	if not C.GetContainerItemInfo(launch.bag, launch.slot) then return end
	ScanBags()
	ScanWorn()
	KeepLaunchClear()
end

CheckShield = function()
	KeepLaunchClear()
	if not db.enabled then return end
	local target = Wanted(swap.force)
	if not target then
		swap.tries, swap.force = 0, nil
		return
	end
	if not (db.autoSwap or swap.force) then return end
	if InCombatLockdown() and DirectOff() then
		if CanStage() and not Staged() then Stage(target) end
		return
	end
	TrySwap(target, swap.force)
end

local function SwapNow()            -- the player asks: /aoe swap, the window, the swap key outside a fight
	local w = S.worn
	if not w.isShield then return Print("no shield equipped.") end
	local target = Wanted(true)
	if not target then return Print("no fresher shield in the bags.") end
	swap.tries, swap.force = 0, true
	if InCombatLockdown() and DirectOff() then
		local key = SwapKey()
		if Loot.open.MERCHANT_SHOW then
			swap.force = nil
			return Print("close the merchant window first: with it open, a key press would sell the shield.")
		end
		if CanStage() then
			stage.tries = 0
			if not Staged() then Stage(target) end
			return Print("the fresh shield lies ready: " .. (key and ("press " .. key .. ".") or "right-click it in your bags (after the fight pick a swap key in /aoe > Shield swap)."))
		end
		swap.force = nil                -- nothing was set going: do not swap later unasked
		return Print(key and ("in a fight only the swap key can do it: " .. key .. ".")
			or "no swap key yet: right-click the fresh shield in your bags. After the fight pick a key in /aoe > Shield swap.")
	end
	TrySwap(target, true)
end

local function OnShieldChanged()    -- the off-hand item changed
	if swap.press then                  -- a key or macro press in a fight did it
		if GetTime() - swap.press.at < 3 then
			local n = Note(swap.press.who)
			n.ok = (n.ok or 0) + 1
			swap.wayFails, db.keyRefused = 0, nil
			swap.press.line = swap.press.line or "(at once)"
			swap.Log(swap.press, "ok")
		end
		swap.press = nil
	end
	if swap.at ~= 0 and swap.wasCombat then
		local n = Note("combatSwap")
		n.ok = (n.ok or 0) + 1
	elseif inCombat and GetTime() - stage.last < 60 and Note("stage").ok then
		local n = Note("stage")
		n.used = (n.used or 0) + 1
	end
	if swap.at ~= 0 or inCombat then swap.announce = true end   -- said after the next scan
	swap.at, swap.tries, swap.force = 0, 0, nil
	stage.tries = 0
end

local function Announce()
	swap.announce = nil
	local w = S.worn
	if not (w.isShield and w.cur) then return end
	Print(format("shield swapped: %s %d/%d - %d fresh in the bags.", w.link or "?", w.cur, w.max or 0, S.fresh or 0))
end

-- The secure buttons. Both run "/use [combat] <bag> <slot>" (or "/equip", see swap.WAYS), which the game allows in a fight
-- and which does nothing outside one (there a "use" could sell a shield to a merchant). What
-- they point at cannot be changed in a fight, so it is written before it.
--   AoEFarmSwapButton: the swap key. The launch slot, then the next shield of its list; a
--     press outside a fight goes to the plain swap instead.
--   AoEFarmAuto: for a macro that clicks it with every ability press. The launch slot; without
--     one, the next shield of the list - but only while no sound shield is on.
local function SecureButton(name)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyDown", "AnyUp")
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", "")
	b:SetAttribute("useOnKeyDown", true)   -- act on the press, whatever "cast on key down" says
	b:EnableMouse(false)
	b:SetSize(1, 1)
	b:SetAlpha(0)
	b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -400, 100)
	b:Show()
	return b
end
local keyHeader = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
local keyButton = SecureButton("AoEFarmSwapButton")
local autoButton = SecureButton("AoEFarmAuto")
SecureHandlerWrapScript(keyButton, "OnClick", keyHeader, [[
	if not down then return end
	local item = self:GetAttribute("type") == "item"
	if not PlayerInCombat() then                            -- a press outside a fight uses nothing, and nothing up
		if item then self:SetAttribute("item", nil) end
		return
	end
	local i = (self:GetAttribute("aoeidx") or 0) + 1
	self:SetAttribute("aoeidx", i)
	local line = self:GetAttribute("aoemt" .. i) or self:GetAttribute("aoelaunch") or ""
	if item then
		self:SetAttribute("item", line ~= "" and line or nil)
	else
		self:SetAttribute("macrotext", line)
	end
]])
-- The ability macro's button. Its snippet cannot see durability, but it can ask the game's own
-- macro conditions: [noworn:Shields] holds when no shield is on - and, where the game does not
-- count a broken shield as worn, when the shield has just broken. Then the press takes the
-- next shield of the list; the press after that only waits, so that the swap can arrive.
SecureHandlerWrapScript(autoButton, "OnClick", keyHeader, [[
	if not down then return end
	local line = self:GetAttribute("aoelaunch") or ""
	local test = self:GetAttribute("aoeworn")
	if line == "" and test and PlayerInCombat() then
		if not SecureCmdOptionParse(test) then
			self:SetAttribute("aoewait", nil)               -- a sound shield is on
		elseif self:GetAttribute("aoewait") then
			self:SetAttribute("aoewait", nil)
		else
			local i = (self:GetAttribute("aoeidx") or 0) + 1
			self:SetAttribute("aoeidx", i)
			self:SetAttribute("aoewait", 1)
			line = self:GetAttribute("aoemt" .. i) or ""
		end
	end
	if self:GetAttribute("type") == "item" then
		self:SetAttribute("item", (line ~= "" and PlayerInCombat()) and line or nil)
	else
		self:SetAttribute("macrotext", line)
	end
]])
function swap.WornTest()            -- "[noworn:Shields] 1", once the game has shown that it knows the word
	local w = S.worn
	local name = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
	swap.kind = swap.kind or (name and name(4, 6)) or nil      -- armor, shields: in the client's language
	if type(swap.kind) ~= "string" or swap.kind == "" or not SecureCmdOptionParse then return nil end
	if swap.wornOK == nil and w.isShield and w.cur and w.cur > 0 then   -- asked once: a sound shield must count as worn
		local fine, worn = pcall(SecureCmdOptionParse, "[worn:" .. swap.kind .. "] 1")
		swap.wornOK = fine and worn and true or false
	end
	return swap.wornOK and ("[noworn:" .. swap.kind .. "] 1") or nil
end

-- At an open merchant window a "use" sells what it points at. Nothing is laid ready while one
-- is open in a fight (Stage, KeepLaunchClear); should a press still point at something - full
-- bags, the key's own list - the merchant window is closed before the press acts.
function swap.Guard(list)
	if not (Loot.open.MERCHANT_SHOW and InCombatLockdown() and CloseMerchant) then return end
	if (launch and C.GetContainerItemInfo(launch.bag, launch.slot)) or (list and stage.listed > 0) then
		CloseMerchant()
		Print("closed the merchant window: with it open, the key press would have sold an item.")
	end
end
keyButton:SetScript("PreClick", function(_, _, down)
	if not (down and db) then return end
	if InCombatLockdown() then
		local n = Note("key")           -- noted step by step: the press arrived (pre), the click ran (pressed), what came of it
		n.pre = (n.pre or 0) + 1
		swap.press = { who = "key", at = GetTime(), from = swap.Mark() }
		Safe(swap.Guard, true)
	elseif db.enabled then Safe(SwapNow) end
end)
autoButton:SetScript("PreClick", function()
	if not db then return end
	swap.mark = swap.Mark()
	Safe(swap.Guard, false)
end)
autoButton:SetScript("PostClick", function(_, _, down)     -- noted: did the macro ever take a shield from the list?
	if not (down and db and InCombatLockdown()) then return end
	local i = autoButton:GetAttribute("aoeidx") or 0
	if i > (swap.autoSeen or 0) then
		swap.autoSeen = i
		local n = Note("auto")
		n.used = (n.used or 0) + 1
		swap.press = { who = "auto", line = swap.Ran(autoButton), at = GetTime(), from = swap.mark }
		swap.at, swap.wasCombat = GetTime(), false          -- so the change is announced
		C_Timer.After(0.9, Verify)
	end
end)
keyButton:SetScript("PostClick", function(_, _, down)
	if not (down and db and InCombatLockdown()) then return end
	local n = Note("key")               -- noted: the press, what it ran, and in Verify what came of it
	n.pressed = (n.pressed or 0) + 1
	n.listed, n.line = stage.listed, swap.Ran(keyButton)
	-- did the button's own snippet run? It counts the presses of a fight in "aoeidx".
	local idx = keyButton:GetAttribute("aoeidx") or 0
	if idx == (swap.keyIdx or 0) then n.nosnippet = (n.nosnippet or 0) + 1 end
	swap.keyIdx = idx
	if swap.press then swap.press.line, swap.press.idx = n.line, idx end   -- none: the shield is on already
	swap.at, swap.wasCombat = GetTime(), false   -- so the change is announced
	C_Timer.After(0.9, Verify)
end)

local keyListDirty = true
UpdateKeyList = function()
	if InCombatLockdown() then
		keyListDirty = true
		return
	end
	keyListDirty = false
	local w, n = S.worn, 0
	local on = db.enabled and w.isShield and w.cur

	-- the launch slot: the last free bag slot (loot fills the bags from the front), and only
	-- while a second one is free for whatever has to leave it again
	launch = nil
	if on and db.stage and not StageOff() and #S.freeSlots >= 2 then
		local f = S.freeSlots[#S.freeSlots]
		launch = { bag = f.bag, slot = f.slot }
	end
	local launchLine = launch and swap.Line(launch.bag, launch.slot) or nil
	local kind = swap.Kind()
	autoButton:SetAttribute("type", kind)
	keyButton:SetAttribute("type", kind)
	autoButton:SetAttribute("item", nil)
	keyButton:SetAttribute("item", nil)
	autoButton:SetAttribute("macrotext", "")
	autoButton:SetAttribute("aoelaunch", launchLine)
	keyButton:SetAttribute("aoelaunch", launchLine)

	-- the key's own list, one shield per press - only without a launch slot: a shield that is
	-- laid ready leaves its slot, loot may land there, and a press must never "use" loot
	if on and not launch then
		for _, sp in ipairs(S.spares) do
			if n < MAX_KEY_SWAPS and (not IsLow(sp) or (n == 0 and sp.cur > w.cur)) then
				n = n + 1
				keyButton:SetAttribute("aoemt" .. n, swap.Line(sp.bag, sp.slot))
			end
		end
	end
	stage.listed = n
	for i = n + 1, MAX_KEY_SWAPS do keyButton:SetAttribute("aoemt" .. i, nil) end
	keyButton:SetAttribute("aoeidx", 0)
	-- the first shield is written in at once: a press then finds it even where the game
	-- should not run the button's snippet (which goes on to the next one per press)
	keyButton:SetAttribute("macrotext", kind == "macro" and keyButton:GetAttribute("aoemt1") or "")
	swap.keyIdx = 0
	-- the ability macro's button: the same list, taken from only while no sound shield is on
	for i = 1, MAX_KEY_SWAPS do autoButton:SetAttribute("aoemt" .. i, keyButton:GetAttribute("aoemt" .. i)) end
	autoButton:SetAttribute("aoeworn", n > 0 and swap.WornTest() or nil)
	autoButton:SetAttribute("aoeidx", 0)
	autoButton:SetAttribute("aoewait", nil)
	swap.autoSeen = 0
end

-- The swap key, picked in the window. A key that already does something is never taken.
local function BindSwapKey(key)             -- nil takes the key away
	if InCombatLockdown() then
		Print("keys cannot be changed in a fight.")
		return false, "not in a fight"
	end
	if key then
		local used = GetBindingAction and GetBindingAction(key, true) or ""
		if used ~= "" and used ~= BINDING then
			local name = GetBindingName and GetBindingName(used) or used
			Print(key .. " already does \"" .. tostring(name) .. "\". Pick another key.")
			return false, key .. " is taken"
		end
	end
	for _, old in ipairs({ GetBindingKey(BINDING) }) do SetBinding(old) end
	if key then SetBinding(key, BINDING) end
	if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
	if key then Print(key .. " now puts on the freshest shield - in a fight as well.") end
	return true
end

-- Macros for the action bars. Made only when the player asks for one in the window.
local CLICK_AUTO = "/click AoEFarmAuto LeftButton 1"
local CLICK_SWAP = "/click AoEFarmSwapButton LeftButton 1"

local function FindAbilityMacros()          -- does a macro of the player's click AoEFarmAuto, or the swap button?
	hasAbilityMacro, swap.hasMacro = false, false
	if not GetMacroBody then return end
	for i = 1, (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 30) do
		local body = GetMacroBody(i)
		if body and body:find("AoEFarmAuto", 1, true) then hasAbilityMacro = true end
		if body and body:find("AoEFarmSwapButton", 1, true) then swap.hasMacro = true end
	end
end

local function MakeMacro(name, body)
	if InCombatLockdown() then return Print("macros cannot be made in a fight.") end
	local index = GetMacroIndexByName(name) or 0
	local ok
	if index > 0 then
		ok = pcall(EditMacro, index, name, "INV_MISC_QUESTIONMARK", body)
	else
		ok = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
	end
	index = GetMacroIndexByName(name) or 0
	if not ok or index == 0 then return Print("could not make the macro - is your macro list full?") end
	FindAbilityMacros()
	if PickupMacro and not CursorBusy() then
		PickupMacro(index)
		Print("the macro \"" .. name .. "\" hangs on your cursor: drop it on an action bar.")
	else
		Print("the macro \"" .. name .. "\" is in your macro list (/macro).")
	end
end

-- What the game refused in a fight is found out again by itself when the game has been
-- patched (at login, before the buttons are written). Quietly: the player was told once.
function swap.Retest(was, now)
	if db.wayV ~= 2 then                -- up to 1.2.6 the ways were numbered in another order
		db.wayV, db.keyWay, db.keyRefused = 2, nil, nil
		if db.diag and db.diag.key then db.diag.key.log = nil end
	end
	if not (was and now and was ~= now) then return end
	db.keyWay, db.keyRefused = nil, nil
	if db.combatBlocked then
		db.combatBlocked, swap.quiet = nil, true
		Diag().combatSwap = nil
	end
	-- laying ready: only where the game never named the function it blocked
	if db.stageBlocked and not tostring(db.stageBlocked):find("^blocked") then
		db.stageBlocked = nil
		Diag().stage = nil
	end
end

local function MakeSwapMacro()              -- a button: shows the worn shield, a click swaps
	MakeMacro("AoE Swap", "#showtooltip 17\n" .. CLICK_SWAP)
end

local function MakeAbilityMacro(spell)      -- the ability as always, and the ready shield with it
	spell = (spell or ""):match("^%s*(.-)%s*$")
	if spell == "" then return Print("type the name of the ability first.") end
	local lookup = (C_Spell and C_Spell.GetSpellInfo) or GetSpellInfo
	if lookup and not lookup(spell) then
		Print("careful: you do not seem to have an ability called \"" .. spell .. "\" - check the spelling.")
	end
	-- a macro name holds 16 characters: "AoE Blessing of M" may already belong to another ability
	local base = ("AoE " .. spell):sub(1, 16)
	local name = base
	for i = 2, 9 do
		local index = GetMacroIndexByName(name) or 0
		local old = index > 0 and GetMacroBody and GetMacroBody(index)
		if not old or old:find("/cast " .. spell .. "\n", 1, true) or old:sub(-#spell - 6) == "/cast " .. spell then break end
		name = base:sub(1, 15) .. i
	end
	MakeMacro(name, "#showtooltip " .. spell .. "\n" .. CLICK_AUTO .. "\n/cast " .. spell)
end

-- ---------------------------------------------------------------------------------------------
-- The tiles and the warning line
-- ---------------------------------------------------------------------------------------------

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"

local root = CreateFrame("Frame", "AoEFarmFrame", UIParent)
root:SetSize(1, 1)
root:SetFrameStrata("LOW")
root:SetMovable(true)
root:SetClampedToScreen(false)
root:Hide()

local function Text(parent, size, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFont(FONT, size, "OUTLINE")
	fs:SetShadowOffset(0, 0)
	return fs
end

local function MakeTile(x, icon)
	local f = CreateFrame("Frame", nil, root)
	f:SetSize(TILE, TILE)
	f:SetPoint("CENTER", root, "CENTER", x, TILE_Y)
	local edge = f:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	edge:SetColorTexture(0.03, 0.03, 0.03, 1)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 1, -1)
	f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	f.icon:SetTexCoord(0.16, 0.84, 0.16, 0.84)
	f.icon:SetVertexColor(0.6, 0.6, 0.6)
	if icon then f.icon:SetTexture(icon) end
	f.text = Text(f, 14)
	f.text:SetPoint("CENTER", 0, 0)
	f.corner = Text(f, 10)
	f.corner:SetPoint("BOTTOMRIGHT", 1, 1)
	-- a red pulse over the icon (under the number) while the tile needs attention
	local glow = f:CreateTexture(nil, "ARTWORK", nil, 2)
	glow:SetAllPoints(f.icon)
	glow:SetColorTexture(1, 0.1, 0.05, 0.45)
	glow:Hide()
	local pulse = glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.1)
	fade:SetDuration(0.5)
	f.Pulse = function(on)
		if on and not glow:IsShown() then
			glow:Show()
			pulse:Play()
		elseif not on and glow:IsShown() then
			pulse:Stop()
			glow:Hide()
		end
	end
	return f
end

local shieldTile = MakeTile(SHIELD_X)
local bagTile = MakeTile(BAG_X, "Interface\\Icons\\INV_Misc_Bag_08")
local goldTile = MakeTile(GOLD_X, "Interface\\Icons\\INV_Misc_Coin_01")
goldTile:EnableMouse(true)
goldTile:SetScript("OnMouseUp", function()
	if Loot.Open then Safe(Loot.Open) end
end)
goldTile:SetScript("OnEnter", function()
	if not (GameTooltip and db) then return end
	GameTooltip:SetOwner(goldTile, "ANCHOR_TOP")
	GameTooltip:AddLine("Gold per hour")
	for _, line in ipairs(Loot.Lines()) do
		GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
	end
	GameTooltip:AddLine("Click: what you looted", 0.05, 0.82, 0.62)
	GameTooltip:Show()
end)
goldTile:SetScript("OnLeave", function()
	if GameTooltip then GameTooltip:Hide() end
end)

do   -- the other two tiles: what the numbers mean on hover, the window on a click
	local function Hover(tile, title, lines)
		tile:EnableMouse(true)
		tile:SetScript("OnMouseUp", function()
			if Loot.Window then Safe(Loot.Window) end
		end)
		tile:SetScript("OnEnter", function()
			if not (GameTooltip and db) then return end
			GameTooltip:SetOwner(tile, "ANCHOR_TOP")
			GameTooltip:AddLine(title)
			lines()
			GameTooltip:AddLine("Click: the AoE Farm window", 0.05, 0.82, 0.62)
			GameTooltip:Show()
		end)
		tile:SetScript("OnLeave", function()
			if GameTooltip then GameTooltip:Hide() end
		end)
	end
	Hover(shieldTile, "Shield", function()
		local w = S.worn
		if w.isShield and w.cur and w.max then
			GameTooltip:AddLine(format("Durability %d%% (%d of %d)", Percent(w.cur, w.max), w.cur, w.max), 1, 1, 1)
			GameTooltip:AddLine(format("+%d: fresh shields in your bags (%d in all)", S.fresh or 0, #S.spares), 1, 1, 1)
		else
			GameTooltip:AddLine("No shield equipped", 1, 1, 1)
		end
	end)
	Hover(bagTile, "Bags", function()
		GameTooltip:AddLine(format("%d free slots", S.free), 1, 1, 1)
		GameTooltip:AddLine("Worth " .. Money(S.bagValue, true) .. " at a vendor", 1, 1, 1)
	end)
end

local barBack = CreateFrame("Frame", nil, root)
barBack:SetSize(TILE, 4)
barBack:SetPoint("CENTER", shieldTile, "CENTER", 0, BAR_DY)
do
	local edge = barBack:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	edge:SetColorTexture(0.03, 0.03, 0.03, 1)
end
local bar = CreateFrame("StatusBar", nil, barBack)
bar:SetPoint("TOPLEFT", 1, -1)
bar:SetPoint("BOTTOMRIGHT", -1, 1)
bar:SetStatusBarTexture(WHITE)
bar:SetMinMaxValues(0, 1)

-- The warning line has its own place on the screen (the middle, unless dragged in move mode),
-- so that moving the tiles does not take it along.
local alert
do
	local box = CreateFrame("Frame", nil, root)
	box:SetSize(320, 24)
	box:SetMovable(true)
	alert = Text(box, 16)
	alert:SetPoint("CENTER")
	alert:SetTextColor(1, 0.12, 0.06)
	alert.box = box
	alert.Place = function()
		box:ClearAllPoints()
		box:SetPoint("CENTER", UIParent, "CENTER", db.ax or 0, ALERT_Y + (db.ay or 0))
	end
end

local mover = CreateFrame("Frame", nil, root)
mover:SetPoint("TOPLEFT", root, "CENTER", GOLD_X - TILE / 2 - 3, TILE_Y + TILE / 2 + 3)
mover:SetPoint("BOTTOMRIGHT", root, "CENTER", SHIELD_X + TILE / 2 + 3, TILE_Y - TILE / 2 - 9)
mover:SetFrameLevel(root:GetFrameLevel() + 20)
mover:EnableMouse(true)
mover:RegisterForDrag("LeftButton")
do
	local tint = mover:CreateTexture(nil, "OVERLAY")
	tint:SetAllPoints()
	tint:SetColorTexture(0.2, 0.8, 1, 0.35)
	local text = Text(mover, 11)
	text:SetPoint("CENTER")
	text:SetText("drag me")
	local done = CreateFrame("Button", nil, mover)
	done:SetSize(64, 20)
	done:SetPoint("TOP", mover, "BOTTOM", 0, -4)
	local back = done:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.05, 0.82, 0.62, 1)
	local label = Text(done, 12)
	label:SetPoint("CENTER")
	label:SetText("Done")
	done:SetScript("OnClick", function() Safe(SetMoveMode, false) end)

	-- the warning line's own handle
	local grip = CreateFrame("Frame", nil, mover)
	grip:SetAllPoints(alert.box)
	grip:EnableMouse(true)
	grip:RegisterForDrag("LeftButton")
	local shade = grip:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints()
	shade:SetColorTexture(0.2, 0.8, 1, 0.25)
	grip:SetScript("OnDragStart", function() alert.box:StartMoving() end)
	grip:SetScript("OnDragStop", function()
		alert.box:StopMovingOrSizing()
		local x, y = alert.box:GetCenter()
		local ux, uy = UIParent:GetCenter()
		if x and ux then
			db.ax, db.ay = floor(x - ux + 0.5), floor(y - uy - ALERT_Y + 0.5)
		end
		if alert.box.SetUserPlaced then alert.box:SetUserPlaced(false) end
		alert.Place()
	end)
end
mover:Hide()

local function PlaceRoot()
	root:ClearAllPoints()
	root:SetPoint("CENTER", UIParent, "CENTER", db.x or 0, db.y or 0)
end

mover:SetScript("OnDragStart", function() root:StartMoving() end)
mover:SetScript("OnDragStop", function()
	root:StopMovingOrSizing()
	local x, y = root:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if x and ux then
		db.x, db.y = floor(x - ux + 0.5), floor(y - uy + 0.5)
	end
	if root.SetUserPlaced then root:SetUserPlaced(false) end   -- the place is kept in our own settings
	PlaceRoot()
end)

-- Reset dungeon: a button that pops up in the middle of the screen for a minute after walking
-- out of a dungeon. One click resets, without a question. It never shows inside, to a ghost, or
-- to someone who is in a group without leading it. It has a place and a size of its own: in
-- move mode it is dragged by itself, and the tiles can go elsewhere without it.
local RESET_W = 150
local reset = { till = 0, loginAt = 0, x = GOLD_X - TILE / 2 - 5 - 75, previewTill = 0 }   -- x: where it used to hang on the tiles
function reset.Scale()
	return max(50, min(400, tonumber(db and db.resetSize) or 200)) / 100
end
local resetButton = CreateFrame("Button", nil, UIParent)
resetButton:SetSize(RESET_W, TILE)
resetButton:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
resetButton:SetFrameStrata("HIGH")
resetButton:SetMovable(true)
resetButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
resetButton:Hide()
do
	local edge = resetButton:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	edge:SetColorTexture(0.03, 0.03, 0.03, 1)
	local fill = resetButton:CreateTexture(nil, "BORDER")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	fill:SetColorTexture(0.03, 0.5, 0.38, 1)
	resetButton.fill = fill
	local shine = resetButton:CreateTexture(nil, "ARTWORK")     -- a slow pulse, so it is seen
	shine:SetAllPoints(fill)
	shine:SetColorTexture(1, 1, 1, 0.22)
	local pulse = shine:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetDuration(0.6)
	resetButton:SetScript("OnHide", function() pulse:Stop() end)
	local label = Text(resetButton, 13)
	label:SetPoint("CENTER", 0, 1)
	label:SetText("RESET DUNGEON")
	label:SetTextColor(1, 1, 1)
	local count = Text(resetButton, 9)                          -- the dungeon runs of the hour
	count:SetPoint("CENTER", 0, -9)
	count:SetTextColor(1, 1, 1)
	resetButton.count = count
	resetButton:SetScript("OnShow", function()
		pulse:Play()
		local runs = db and cdb and db.enabled and db.countRuns and Loot.Runs() or nil
		label:SetPoint("CENTER", 0, runs and 5 or 1)
		count:SetText(runs and format("%d of %d runs this hour", runs, Loot.RUNS) or "")
	end)
	local time = resetButton:CreateTexture(nil, "OVERLAY")      -- runs out with the minute
	time:SetColorTexture(1, 1, 1, 0.9)
	time:SetHeight(2)
	time:SetPoint("BOTTOMLEFT", 1, 1)
	time:SetWidth(RESET_W - 2)
	resetButton.time = time

	resetButton.Place = function()      -- db.bx / db.by: from the middle of the screen, whatever the size
		local scale = reset.Scale()
		resetButton:SetScale(scale)
		resetButton:ClearAllPoints()
		resetButton:SetPoint("CENTER", UIParent, "CENTER", (db.bx or 0) / scale, (db.by or 0) / scale)
	end

	-- After its size was changed in the settings: what it looks like, for a few seconds. A
	-- picture only - it takes no click, and the real button is left alone.
	reset.Preview = function()
		resetButton.Place()
		if resetButton:IsShown() then return end        -- the button itself is there to look at
		local p = reset.preview
		if not p then
			p = CreateFrame("Frame", nil, UIParent)
			reset.preview = p
			p:SetFrameStrata("HIGH")
			local back = p:CreateTexture(nil, "BACKGROUND")
			back:SetAllPoints()
			back:SetColorTexture(0.03, 0.03, 0.03, 1)
			local front = p:CreateTexture(nil, "BORDER")
			front:SetPoint("TOPLEFT", 1, -1)
			front:SetPoint("BOTTOMRIGHT", -1, 1)
			front:SetColorTexture(0.03, 0.5, 0.38, 0.75)
			local name = Text(p, 13)
			name:SetPoint("CENTER", 0, 5)
			name:SetText("RESET DUNGEON")
			name:SetTextColor(1, 1, 1)
			local note = Text(p, 9)
			note:SetPoint("CENTER", 0, -9)
			note:SetText("this is its size")
			note:SetTextColor(1, 1, 1)
		end
		local scale = reset.Scale()
		p:SetScale(scale)
		p:SetSize(RESET_W, TILE)
		p:ClearAllPoints()
		p:SetPoint("CENTER", UIParent, "CENTER", (db.bx or 0) / scale, (db.by or 0) / scale)
		p:Show()
		reset.previewTill = GetTime() + 4
		C_Timer.After(4.1, function()
			if GetTime() >= reset.previewTill then p:Hide() end
		end)
	end

	-- in move mode: the button shows as a preview, under a handle of its own
	local ghost = CreateFrame("Frame", nil, mover)
	ghost:SetAllPoints(resetButton)
	ghost:EnableMouse(true)
	ghost:RegisterForDrag("LeftButton")
	local tint = ghost:CreateTexture(nil, "OVERLAY")
	tint:SetAllPoints()
	tint:SetColorTexture(0.2, 0.8, 1, 0.35)
	local text = Text(ghost, 11)
	text:SetPoint("CENTER")
	text:SetText("drag me")
	ghost:SetScript("OnDragStart", function() resetButton:StartMoving() end)
	ghost:SetScript("OnDragStop", function()
		resetButton:StopMovingOrSizing()
		local bx, by = resetButton:GetCenter()            -- in the button's own, scaled measure
		local ux, uy = UIParent:GetCenter()
		if bx and ux then
			local scale = reset.Scale()
			db.bx, db.by = floor(bx * scale - ux + 0.5), floor(by * scale - uy + 0.5)
		end
		resetButton.Place()
	end)
end

local function HideReset()
	reset.till = 0
	if db and db.locked == false then return end     -- move mode keeps it as a preview
	resetButton:Hide()
end

local function ResetDungeon()
	HideReset()
	if IsInInstance and IsInInstance() then return Print("that only works outside the dungeon.") end
	if UnitIsDeadOrGhost("player") then return Print("not as a ghost.") end
	if IsInGroup and IsInGroup() and not UnitIsGroupLeader("player") then return Print("only the leader of the group can reset.") end
	local n = Note("reset")
	n.clicked = (n.clicked or 0) + 1
	ResetInstances()                 -- the game says in chat what was reset
	-- alone a reset always takes; in a group it can fail, and the chat line of the game tells
	if not (IsInGroup and IsInGroup()) then Loot.WasReset() end
end

-- Walked out of a dungeon? Looked at when the world loads and with every tick, so it does not
-- hang on one event. What happened is noted for reading later.
local function TrackDungeon()
	local inside, kind = IsInInstance()
	local dungeon = (inside and (kind == "party" or kind == "raid")) and true or false
	if dungeon then
		if not cdb.inDungeon then
			local n = Note("reset")
			n.entered, n.kind = (n.entered or 0) + 1, kind
			if kind == "party" then Loot.Enter() end     -- raids do not count against the five an hour
		end
		cdb.inDungeon = true
		if reset.till > 0 then HideReset() end
	elseif cdb.inDungeon then
		cdb.inDungeon = nil
		local why
		if GetTime() - reset.loginAt < 5 then why = "login"
		elseif not (db.enabled and db.showReset) then why = "off"
		elseif UnitIsDeadOrGhost("player") then why = "ghost"
		elseif IsInGroup and IsInGroup() and not UnitIsGroupLeader("player") then why = "not leader" end
		local n = Note("reset")
		n.left, n.last = (n.left or 0) + 1, why or "shown"
		if not why then
			reset.till = GetTime() + RESET_SECONDS
			resetButton:Hide()                -- so that showing it writes the runs of the hour anew
			resetButton:Show()
			Print("you left the dungeon - click RESET DUNGEON, or type /aoe reset.")
		end
		local quiet = why == "login" or why == "ghost"     -- a ghost walks back in: the run goes on
		Loot.Leave(quiet)
		if db.enabled and db.countRuns and not quiet then
			local text, full = Loot.RunsText()
			if full then Print(text .. ".") end
		end
	end
end

resetButton:SetScript("OnClick", function(_, mouse)
	if db and db.locked == false then return end      -- in move mode it is only a preview
	if mouse == "RightButton" then HideReset() else Safe(ResetDungeon) end
end)
resetButton:SetScript("OnUpdate", function()
	local left = reset.till - GetTime()
	if left <= 0 then
		resetButton.time:SetWidth(RESET_W - 2)
		if not db or db.locked ~= false then resetButton:Hide() end
		return
	end
	resetButton.time:SetWidth(max(1, (RESET_W - 2) * left / RESET_SECONDS))
end)
resetButton:SetScript("OnEnter", function()
	resetButton.fill:SetColorTexture(0.05, 0.66, 0.5, 1)
	if GameTooltip then
		GameTooltip:SetOwner(resetButton, "ANCHOR_TOP")
		GameTooltip:AddLine("Reset dungeon")
		GameTooltip:AddLine("Click: reset your dungeons now, without a question.", 1, 1, 1)
		GameTooltip:AddLine("Right-click: not this time.", 1, 1, 1)
		GameTooltip:Show()
	end
end)
resetButton:SetScript("OnLeave", function()
	resetButton.fill:SetColorTexture(0.03, 0.5, 0.38, 1)
	if GameTooltip then GameTooltip:Hide() end
end)

local function AlertText()
	local w = S.worn
	if db.warnShield and w.isShield and w.cur then
		local target = Wanted(false)
		local refused = inCombat and DirectOff()
		if target and (not db.autoSwap or refused or swap.tries >= 6) then
			-- at a merchant a key press would sell: nothing lies ready until the window is closed
			if refused and Loot.open.MERCHANT_SHOW then return "SWAP SHIELD - CLOSE THE MERCHANT WINDOW" end
			local key = SwapKey()
			-- this fight the key points at nothing (laying ready was just refused, the list comes after it)
			if key and refused and not CanStage() and stage.listed == 0 then key = nil end
			if key then return "SWAP SHIELD - " .. key end
			if refused and hasAbilityMacro and (Staged() or (w.cur == 0 and db.brokenWorn == false and stage.listed > 0)) then
				return "SWAP SHIELD - PRESS YOUR MACRO"
			end
			-- no key, but the swap macro on a bar: the same press, by another name
			if swap.hasMacro and not (refused and not CanStage() and stage.listed == 0) then
				return "SWAP SHIELD - PRESS YOUR SWAP MACRO"
			end
			-- no key: in a fight none can be picked, but a right-click in the bags always works
			return inCombat and "SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS" or "SWAP SHIELD - PICK A KEY: /AOE"
		end
		if not target and IsLow(w) then
			return w.cur == 0 and "SHIELD BROKEN - REPAIR" or "LAST SHIELD - REPAIR"
		end
		local cost = PullWear()
		if not inCombat and cost > 0 then
			local left = w.cur
			for _, sp in ipairs(S.spares) do left = left + sp.cur end
			-- all shields together do not last a fight like the last ones
			if left < cost then return "SHIELDS LOW - REPAIR" end
		end
	end
	if db.warnWeapon and S.weaponLow then return "WEAPON NEARLY BROKEN" end
	if db.warnAttack and inCombat and not attacking and GetTime() - attackStopped >= ATTACK_GRACE
		and not UnitIsDeadOrGhost("player") then
		return "NOT ATTACKING"
	end
	if db.warnBags and S.free == 0 then return "BAGS FULL" end
	if db.warnBagsNear and S.free <= (tonumber(db.bagsNear) or 2) then
		return S.free == 0 and "BAGS FULL" or "BAGS NEARLY FULL"
	end
	return nil
end

local lastAlert, lastSound = nil, {}
local function ShowAlert()
	local text = db.enabled and AlertText() or nil
	alert:SetText(text or (db.locked == false and "WARNINGS SHOW HERE") or "")
	if text ~= lastAlert then
		lastAlert = text
		-- "shields low" comes back after every fight until the repair: its sound only now and then
		local quiet = text == "SHIELDS LOW - REPAIR" and 300 or 3
		if text and db.sound and PlaySound and text:find("SHIELD", 1, true) and GetTime() - (lastSound[text] or -999) > quiet then
			lastSound[text] = GetTime()
			pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
		end
	end
end

local function RenderGold()
	local rate = Rate()
	if not rate then
		goldTile.text:SetText("-")
		goldTile.text:SetTextColor(0.7, 0.7, 0.7)
		goldTile.corner:SetText("")
		return
	end
	goldTile.corner:SetText("/h")
	local gold = rate / 10000
	if gold <= -1 then
		goldTile.text:SetText(format("%dg", math.ceil(gold)))
		goldTile.text:SetTextColor(1, 0.15, 0.1)
	elseif gold >= 1000 then
		goldTile.text:SetText(format("%.1fk", gold / 1000))
		goldTile.text:SetTextColor(1, 0.82, 0)
	elseif gold >= 1 then
		goldTile.text:SetText(format("%dg", floor(gold)))
		goldTile.text:SetTextColor(1, 0.82, 0)
	else
		goldTile.text:SetText(format("%ds", floor(max(0, rate / 100))))
		goldTile.text:SetTextColor(0.78, 0.78, 0.81)
	end
end

Render = function()
	local w = S.worn
	local show = (db.enabled and (w.isShield or db.always)) or not db.locked    -- move mode always shows them
	root:SetShown(show and true or false)
	mover:SetShown(not db.locked)
	mover:SetFrameStrata(db.locked and "LOW" or "DIALOG")
	if not db.locked then resetButton:Show() elseif GetTime() > reset.till then resetButton:Hide() end
	if not show then return end

	-- The tiles that are switched on, from the right; a tile that is off leaves no gap.
	local x = SHIELD_X
	for i = 1, 3 do
		local tile = i == 1 and shieldTile or i == 2 and bagTile or goldTile
		local on = (i == 1 and db.showShield) or (i == 2 and db.showBags) or (i == 3 and db.showGold) or false
		tile:SetShown(on)
		if on then
			if tile.x ~= x then
				tile.x = x
				tile:ClearAllPoints()
				tile:SetPoint("CENTER", root, "CENTER", x, TILE_Y)
			end
			x = x - (TILE + 1)
		end
	end

	if w.isShield and w.cur and w.max then
		local r, g, b = Level(w.cur, w.max)
		shieldTile.icon:SetTexture(w.icon)
		shieldTile.icon:SetDesaturated(w.cur == 0)
		shieldTile.text:SetText(Percent(w.cur, w.max))
		shieldTile.text:SetTextColor(r, g, b)
		local fresh = S.fresh or 0
		shieldTile.corner:SetText("+" .. fresh)
		if fresh > 0 then shieldTile.corner:SetTextColor(1, 1, 1) else shieldTile.corner:SetTextColor(1, 0.15, 0.1) end
		bar:SetMinMaxValues(0, w.max)
		bar:SetValue(w.cur)
		bar:SetStatusBarColor(r, g, b)
		barBack:SetShown(db.showShield)
		shieldTile.Pulse(IsLow(w))
	else
		shieldTile.icon:SetTexture("Interface\\Icons\\INV_Shield_04")
		shieldTile.icon:SetDesaturated(true)
		shieldTile.text:SetText("")
		shieldTile.corner:SetText("")
		shieldTile.Pulse(false)
		barBack:Hide()
	end

	bagTile.text:SetText(S.free)
	if S.free <= 2 then bagTile.text:SetTextColor(1, 0.15, 0.1)
	elseif S.free <= 5 then bagTile.text:SetTextColor(1, 0.82, 0)
	else bagTile.text:SetTextColor(1, 1, 1) end
	bagTile.Pulse(S.free == 0)

	RenderGold()
	ShowAlert()
end

-- ---------------------------------------------------------------------------------------------
-- Bag marks: the cheapest stacks carry their vendor value, in a colour by rank; what a vendor
-- pays nothing for carries a 0. Look and colour of both can be chosen, so they do not clash
-- with the marks of other addons. Every other stack a vendor pays for carries its value as a
-- plain number, without frame or glow, in the colour of its coin or in one colour.
-- ---------------------------------------------------------------------------------------------

local marks = setmetatable({}, { __mode = "k" })   -- item button -> our overlay (nothing is written onto the button)
local MARK = {
	glow = "Interface\\Buttons\\UI-ActionButton-Border",
	colors = {
		red = { 1, 0.15, 0.1 }, orange = { 1, 0.5, 0.05 }, yellow = { 1, 0.85, 0.1 }, green = { 0.3, 1, 0.3 },
		blue = { 0.35, 0.75, 1 }, purple = { 0.75, 0.4, 1 }, white = { 1, 1, 1 },
	},
	coins = { { 10000, 1, 0.84, 0 }, { 100, 0.78, 0.78, 0.81 }, { 0, 0.93, 0.65, 0.37 } },   -- gold, silver, copper as in the money texts
	allColors = { { "coin", "By coin" }, { "white", "White" }, { "yellow", "Yellow" }, { "green", "Green" }, { "blue", "Blue" },
		{ "purple", "Purple" }, { "orange", "Orange" }, { "red", "Red" } },
	graded = { "red", "orange", "yellow" },
	styles = { { "frame", "Frame" }, { "glow", "Glow" }, { "pulse", "Pulsing glow" } },
	cheapColors = { { "graded", "Red to yellow" }, { "red", "Red" }, { "orange", "Orange" }, { "yellow", "Yellow" },
		{ "green", "Green" }, { "blue", "Blue" }, { "purple", "Purple" }, { "white", "White" } },
	zeroColors = { { "blue", "Blue" }, { "purple", "Purple" }, { "white", "White" }, { "green", "Green" },
		{ "yellow", "Yellow" }, { "orange", "Orange" }, { "red", "Red" } },
}
function MARK.Color(key, rank, value)
	if key == "graded" then key = MARK.graded[min(rank or 1, #MARK.graded)] end
	if key == "coin" then
		for _, c in ipairs(MARK.coins) do
			if (value or 0) >= c[1] then return c[2], c[3], c[4] end
		end
	end
	local c = MARK.colors[key] or (value and MARK.colors.white) or MARK.colors.red
	return c[1], c[2], c[3]
end
function MARK.Short(copper)         -- "39c", "45s", "3g": short enough for a bag button
	if copper >= 10000 then return floor(copper / 10000) .. "g" end
	if copper >= 100 then return floor(copper / 100) .. "s" end
	return copper .. "c"
end

local function GetMark(button)
	local m = marks[button]
	if m then return m end
	m = CreateFrame("Frame", nil, button)
	m:SetAllPoints(button)
	m:SetFrameLevel(button:GetFrameLevel() + 6)
	local edges = {}
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local t = m:CreateTexture(nil, "OVERLAY")
		if side == "TOP" or side == "BOTTOM" then
			t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(2)
		else
			t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(2)
		end
		edges[#edges + 1] = t
	end
	local glow = m:CreateTexture(nil, "OVERLAY")
	glow:SetTexture(MARK.glow)
	glow:SetBlendMode("ADD")
	glow:SetPoint("CENTER", 0, 0)
	local pulse = glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.25)
	fade:SetDuration(0.6)
	m.label = Text(m, 11)
	m.label:SetPoint("TOPLEFT", 2, -2)
	m.Set = function(style, r, g, b, text)
		local plain = style == "text"       -- the number alone
		local framed = not plain and style ~= "glow" and style ~= "pulse"
		for _, t in ipairs(edges) do
			t:SetColorTexture(r, g, b, 1)
			t:SetShown(framed)
		end
		glow:SetShown(not framed and not plain)
		glow:SetVertexColor(r, g, b)
		local w = button:GetWidth()
		w = (type(w) == "number" and w > 0) and w or 37
		glow:SetSize(w * 1.85, w * 1.85)
		if style == "pulse" then
			if not pulse:IsPlaying() then pulse:Play() end
		else
			pulse:Stop()
			glow:SetAlpha(1)
		end
		m.label:SetText(text or "")
		m.label:SetTextColor(r, g, b)
		m.style = style
	end
	marks[button] = m
	return m
end

local function WalkButtons(frame, depth, fn, deep)
	local kids = { frame:GetChildren() }
	for i = 1, #kids do
		local k = kids[i]
		if not (k.IsForbidden and k:IsForbidden()) then
			if k:IsObjectType("ItemButton") or (k.GetBagID and k:IsObjectType("Button")) then
				fn(k)
			elseif depth < (deep or 6) and k:IsShown() then
				WalkButtons(k, depth + 1, fn, deep)
			end
		end
	end
end

local markAt = {}              -- bag*1000+slot -> a cheap stack (with its rank), a priced one (without), or 0 for "worth nothing"
local function MarkButton(button)
	if not button:IsVisible() then return end
	local bag, slot = MARK.Slot(button)
	local what = bag and markAt[bag * 1000 + slot]
	if what == 0 then
		local m = GetMark(button)
		local r, g, b = MARK.Color(db.zeroColor)
		m.Set(db.zeroStyle, r, g, b, "0")
		m:Show()
	elseif what and what.rank then
		local m = GetMark(button)
		local r, g, b = MARK.Color(db.cheapColor, what.rank)
		m.Set(db.cheapStyle, r, g, b, MARK.Short(what.value))
		m:Show()
	elseif what then
		local m = GetMark(button)
		local r, g, b = MARK.Color(db.allColor, nil, what.value)
		m.Set("text", r, g, b, MARK.Short(what.value))
		m:Show()
	end
end

MarkBags = function()
	MARK.Watch()
	for _, m in pairs(marks) do m:Hide() end
	if not (db and db.enabled and (db.markCheap or db.markZero or db.markAll)) then return end
	for k in pairs(markAt) do markAt[k] = nil end
	if db.markAll then             -- first, so that a cheapest stack keeps its own mark
		for _, item in ipairs(S.priced) do markAt[item.bag * 1000 + item.slot] = item end
	end
	if db.markZero then
		for _, item in ipairs(S.zero) do markAt[item.bag * 1000 + item.slot] = 0 end
	end
	if db.markCheap then
		for i, item in ipairs(S.cheap) do
			item.rank = i
			markAt[item.bag * 1000 + item.slot] = item
		end
	end
	if not next(markAt) then return end
	local function Root(frame, deep)
		if frame and frame.IsVisible and frame:IsVisible() then WalkButtons(frame, 1, MarkButton, deep) end
	end
	Root(_G.EUI_MainBagFrame)
	Root(_G.EUI_ReagentBagFrame)
	Root(_G.ContainerFrameCombinedBags)
	for i = 1, 13 do Root(_G["ContainerFrame" .. i]) end
	MARK.Find()
	for frame in pairs(MARK.roots) do Root(frame, 12) end      -- the windows of other bag addons
end

local markQueued
local function MarkSoon()
	if markQueued then return end
	markQueued = true
	C_Timer.After(0.05, function()
		markQueued = false
		Safe(MarkBags)
	end)
end

local function HookBags()
	local eui = _G.EUI_MainBagFrame
	if eui then
		if type(eui.RefreshInventory) == "function" then pcall(hooksecurefunc, eui, "RefreshInventory", MarkSoon) end
		if eui.HookScript then pcall(eui.HookScript, eui, "OnShow", MarkSoon) end
	end
	if type(ContainerFrame_Update) == "function" then pcall(hooksecurefunc, "ContainerFrame_Update", MarkSoon) end
	if EventRegistry and EventRegistry.RegisterCallback then
		pcall(EventRegistry.RegisterCallback, EventRegistry, "ContainerFrame.OpenBag", MarkSoon, root)
	end
	-- the game's own question before a rare item is destroyed: after it has opened, the word goes in
	if type(StaticPopup_Show) == "function" then
		pcall(hooksecurefunc, "StaticPopup_Show", function(which) Safe(MARK.Fill, which) end)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Destroying from the bags. Two helpers, each with its own switch:
--  * The bag item under the mouse gets a small x in its corner. A click on it asks, a second
--    click on it destroys the stack: nothing to drag out of the bag, nothing to type. The x is
--    one frame of our own that goes where the mouse is; which button the mouse is on is asked
--    from the game a few times a second, so no bag button is hooked or written to.
--  * When the game's own question wants DELETE typed, the word is filled in.
-- DeleteCursorItem() works only inside a click or key press of the player (HasRestrictions in
-- the API documentation), so the stack is destroyed in the x's own click and nowhere else. Not
-- in a fight: there the game lets no addon pick an item up.
-- ---------------------------------------------------------------------------------------------

MARK.ARM, MARK.GAP = 6, 0.4    -- seconds the question stays open; a second click faster than this is a double click, no answer

function MARK.InBags(frame)         -- one of the bag windows known by name?
	if frame == _G.EUI_MainBagFrame or frame == _G.EUI_ReagentBagFrame or frame == _G.ContainerFrameCombinedBags then return true end
	for i = 1, 13 do
		if frame == _G["ContainerFrame" .. i] then return true end
	end
	return false
end

-- Other bag addons. Their windows are not known by name, but nearly all of them build their
-- buttons on the game's own bag button (ContainerFrameItemButtonTemplate), and the click of that
-- template uses the item at GetBagID() / GetID() - so on such a button these two are the slot it
-- shows, or the bag addon itself would use the wrong item. A button counts when it answers
-- GetSlotAndBagID (only the bag button's mixin has it: the bag bar's and the character's item
-- buttons do not) and, where both can be read, shows the icon of what lies in that slot.
MARK.known = setmetatable({}, { __mode = "k" })     -- the buttons seen in a bag window known by name
MARK.marks = marks                                  -- for the tests
MARK.rooted = setmetatable({}, { __mode = "k" })    -- button of another bag addon -> its window is noted
MARK.roots = setmetatable({}, { __mode = "k" })     -- the windows of other bag addons, found by their buttons
MARK.corners = { { "TOPRIGHT", "Top right" }, { "TOPLEFT", "Top left" }, { "BOTTOMRIGHT", "Bottom right" }, { "BOTTOMLEFT", "Bottom left" } }

function MARK.Slot(button)          -- bag and slot of a bag button; a third value for another bag addon's
	if button.IsForbidden and button:IsForbidden() then return nil end
	local own = type(button.GetBagID) == "function"
	if not (button.IsObjectType and (button:IsObjectType("ItemButton") or (own and button:IsObjectType("Button")))) then return nil end
	local parent = button:GetParent()
	local bag = Plain((own and button:GetBagID()) or (parent and parent:GetID()))
	local slot = Plain(button:GetID())
	if not (bag and slot and bag >= 0 and bag <= LAST_BAG and slot >= 1) then return nil end
	if MARK.known[button] then return bag, slot end
	local up = button
	for _ = 1, 8 do
		up = up.GetParent and up:GetParent()
		if not up or (up.IsForbidden and up:IsForbidden()) then break end
		if MARK.InBags(up) then MARK.known[button] = true; return bag, slot end
	end
	if not (own and type(button.GetSlotAndBagID) == "function") then return nil end
	local info = C.GetContainerItemInfo(bag, slot)
	local icon = button.icon or button.Icon
	local shows = Plain(type(icon) == "table" and icon.GetTexture and icon:GetTexture() or nil)
	local holds = info and Plain(info.iconFileID)
	if shows and holds and shows ~= holds then return nil end      -- it shows something else than that slot holds
	return bag, slot, true
end

function MARK.Root(button)          -- the window a bag button of another bag addon sits in: its marks are painted from now on
	if MARK.rooted[button] then return end
	MARK.rooted[button] = true
	local top = button
	for _ = 1, 15 do
		local up = top.GetParent and top:GetParent()
		if not up or up == UIParent or (up.IsForbidden and up:IsForbidden()) then break end
		top = up
	end
	if top == button or MARK.roots[top] then return end
	MARK.roots[top] = true
	if top.HookScript then pcall(top.HookScript, top, "OnShow", MarkSoon) end      -- opened: repaint our marks
	MarkSoon()
end

function MARK.Find()                -- now and then, outside a fight: are there bag buttons of another bag addon?
	local now = GetTime()
	if _G.EUI_MainBagFrame or not EnumerateFrames or InCombatLockdown() or now - (MARK.found or -60) < 30 then return end
	MARK.found = now
	local frame, n = EnumerateFrames(), 0
	while frame and n < 60000 do
		n = n + 1
		if not frame:IsForbidden() and frame:IsObjectType("ItemButton") and not MARK.known[frame] and not MARK.rooted[frame] then
			local _, _, other = MARK.Slot(frame)
			if other then MARK.Root(frame) end
		end
		frame = EnumerateFrames(frame)
	end
end

-- The stack a bag button stands for, if it may go: not a locked stack, nothing from the keep
-- list, not the hearthstone, not a spare shield (a shield that is bound to the player).
function MARK.Stack(button)
	local bag, slot, other = MARK.Slot(button)
	if not bag then return nil end
	if other then MARK.Root(button) end
	local info = C.GetContainerItemInfo(bag, slot)
	return info and MARK.Item(bag, slot, info, button)
end

function MARK.Item(bag, slot, info, button)
	local id, count = info.itemID, info.stackCount or 1
	if not id or info.isLocked or db.keep[id] or id == 6948 then return nil end
	local _, _, _, loc, _, classID = GetItemInfoInstant(id)
	if loc == "INVTYPE_SHIELD" and info.isBound then return nil end
	local name, _, _, _, _, _, _, _, _, _, price = GetItemInfo(info.hyperlink or id)
	local quest = C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
	local t = { button = button, bag = bag, slot = slot, id = id, count = count, link = info.hyperlink }
	t.quest = classID == 12 or (type(quest) == "table" and (quest.isQuestItem or quest.questID) and true) or false
	if name then t.value = info.hasNoValue and 0 or (price or 0) * count end      -- what a vendor pays for the stack
	-- what goes without the question, if the player chose so: grey, or common and worth nothing - no quest item, no key
	t.quick = not t.quest and classID ~= 13 and t.value ~= nil
		and (info.quality == 0 or (t.value == 0 and (info.quality or 9) <= 1)) or false
	return t
end

do
	local x = CreateFrame("Button", nil, UIParent)
	x:SetSize(13, 13)
	x:Hide()
	local back = x:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints(x)
	local cross = Text(x, 11)
	cross:SetPoint("CENTER", 0, 0)
	cross:SetText("x")
	-- the question: not a child of the x, or a scrolling bag window would cut it off
	local ask = CreateFrame("Frame", nil, UIParent)
	ask:SetFrameStrata("TOOLTIP")
	ask:SetClampedToScreen(true)
	ask:SetPoint("BOTTOMRIGHT", x, "TOPRIGHT", 0, 4)
	ask:Hide()
	local rim = ask:CreateTexture(nil, "BACKGROUND", nil, -1)
	rim:SetPoint("TOPLEFT", -1, 1)
	rim:SetPoint("BOTTOMRIGHT", 1, -1)
	local pane = ask:CreateTexture(nil, "BACKGROUND")
	pane:SetAllPoints(ask)
	pane:SetColorTexture(0.05, 0.055, 0.075, 1)
	local words = Text(ask, 11)
	words:SetPoint("TOPLEFT", 7, -6)
	words:SetJustifyH("LEFT")
	words:SetSpacing(3)
	MARK.x, MARK.ask, MARK.words = x, ask, words

	function MARK.Name(t)
		return (t.link or ("item " .. t.id)) .. (t.count > 1 and (" x" .. t.count) or "")
	end

	function MARK.Worth(t)              -- a line on what is thrown away with it
		local line = ""
		if t.value and t.value > 0 then line = "\n|cffc7c7cfWorth|r " .. Money(t.value) .. " |cffc7c7cfat a vendor.|r"
		elseif t.value == 0 then line = "\n|cffc7c7cfA vendor pays nothing for it.|r" end
		if t.quest then line = line .. "\n|cffff4026A quest item.|r" end
		return line
	end

	function MARK.Say()                 -- the x and its question, as things stand
		local t = MARK.at
		if not t then return end
		if MARK.armed then
			back:SetColorTexture(1, 0.12, 0.08, 1)
			rim:SetColorTexture(1, 0.15, 0.1, 1)
			words:SetText("Destroy " .. MARK.Name(t) .. "?" .. MARK.Worth(t) .. "\n|cffff4026Click the x again and it is gone for good.|r\n|cff8c94a3Move the mouse away to keep it.|r")
		else
			back:SetColorTexture(0.5, 0.07, 0.05, 0.92)
			rim:SetColorTexture(0, 0, 0, 1)
			words:SetText("Destroy " .. MARK.Name(t) .. MARK.Worth(t) .. "\n|cff8c94a3"
				.. ((db.destroyQuick and t.quick) and "Click the x: it is gone at once." or "Click the x: it asks first.") .. "|r")
		end
		ask:SetSize((Plain(words:GetStringWidth()) or 200) + 14, (Plain(words:GetStringHeight()) or 30) + 12)
		ask:SetShown((MARK.armed or MARK.over) and true or false)
	end

	function MARK.Off()                 -- no x, no question
		if not MARK.at then return end
		MARK.at, MARK.armed, MARK.over = nil, nil, nil
		ask:Hide()
		x:Hide()
		x:SetParent(UIParent)
	end

	function MARK.Hover()               -- a few times a second: is the mouse on an item in the bags?
		if not (db and db.enabled and db.destroyX) or InCombatLockdown() or CursorBusy() then return MARK.Off() end
		local foci = GetMouseFoci and GetMouseFoci()
		local focus = foci and foci[1] or nil
		if not GetMouseFoci and GetMouseFocus then focus = GetMouseFocus() end
		local at = MARK.at
		local late = at and MARK.armed and GetTime() - MARK.armed > MARK.ARM
		if late then MARK.armed = nil end           -- no answer: the question is withdrawn
		local t
		if focus == x then                          -- on the x itself: it stays, as long as the stack under it does
			t = at and MARK.Stack(at.button)
		elseif focus then
			t = MARK.Stack(focus)
		end
		if not t then return MARK.Off() end
		if at and at.button == t.button and at.bag == t.bag and at.slot == t.slot and at.id == t.id and at.count == t.count then
			if late then MARK.Say() end
			return
		end
		MARK.at, MARK.armed = t, nil                -- another stack: the x goes there, and nothing is asked yet
		local corner = db.xCorner
		if corner ~= "TOPLEFT" and corner ~= "BOTTOMRIGHT" and corner ~= "BOTTOMLEFT" then corner = "TOPRIGHT" end
		x:SetParent(t.button)
		x:ClearAllPoints()
		x:SetPoint(corner, t.button, corner, 0, 0)
		x:SetFrameLevel((Plain(t.button:GetFrameLevel()) or 1) + 8)
		x:Show()
		MARK.Say()
		local d = Note("destroy")
		d.shown = (d.shown or 0) + 1                -- for the author: the x found a bag button
	end

	function MARK.No(t, why)            -- nothing was destroyed, and why
		local d = Note("destroy")
		MARK.tried = nil
		d.failed, d.why = (d.failed or 0) + 1, why
		Print("did not destroy " .. MARK.Name(t) .. ": " .. why .. ".")
	end

	function MARK.Count(id)             -- how many of that item the bags hold
		local n = 0
		for bag = 0, LAST_BAG do
			for slot = 1, C.GetContainerNumSlots(bag) or 0 do
				local info = C.GetContainerItemInfo(bag, slot)
				if info and info.itemID == id then n = n + (info.stackCount or 1) end
			end
		end
		return n
	end

	-- The answer was given: the slot is looked at once more, and the stack handed back if it may go.
	function MARK.Answer(t)
		if InCombatLockdown() then return MARK.No(t, "not in a fight - there the game lets only you move an item") end
		if CursorBusy() then return MARK.No(t, "your cursor holds something") end
		local info = C.GetContainerItemInfo(t.bag, t.slot)
		if not info or info.itemID ~= t.id or (info.stackCount or 1) ~= t.count or not MARK.Item(t.bag, t.slot, info) then
			return MARK.No(t, "that bag slot has changed")
		end
		t.had = MARK.Count(t.id)
		MARK.tried = GetTime()
		return t
	end

	-- The x in the bags. The first click asks, the second is the answer; what goes without a
	-- question (the player's choice) goes on the first.
	function MARK.Click()
		local t = MARK.at
		if not t then return nil end
		local now = GetTime()
		if not MARK.armed and not (db.destroyQuick and t.quick) then
			local d = Note("destroy")
			d.asked = (d.asked or 0) + 1
			MARK.armed = now
			MARK.Say()
			return nil
		end
		if MARK.armed and now - MARK.armed < MARK.GAP then return nil end
		MARK.armed = nil
		return MARK.Answer(t)
	end

	-- The x of a row under "Cheapest in the bags" on the Overview: the same question and answer.
	function MARK.RowAsk(b)
		local row = b.row
		if not (db.enabled and db.destroyX and row and row.id and row.bag) then return nil end
		local info = C.GetContainerItemInfo(row.bag, row.slot)
		local t = info and info.itemID == row.id and (info.stackCount or 1) == row.count and MARK.Item(row.bag, row.slot, info)
		if not t then return nil end
		local now, a = GetTime(), MARK.rowAsked
		local same = a and a.bag == t.bag and a.slot == t.slot and a.id == t.id and a.count == t.count and now - a.at <= MARK.ARM
		if not same and not (db.destroyQuick and t.quick) then
			if InCombatLockdown() then return MARK.No(t, "not in a fight - there the game lets only you move an item") end
			local d = Note("destroy")
			d.asked = (d.asked or 0) + 1
			t.at = now
			MARK.rowAsked = t
			RefreshWindow()
			C_Timer.After(MARK.ARM + 0.1, function() Safe(RefreshWindow) end)    -- unanswered: the row is as before
			return nil
		end
		if same and now - a.at < MARK.GAP then return nil end
		MARK.rowAsked = nil
		t = MARK.Answer(t)
		RefreshWindow()
		return t
	end

	function MARK.RowAsks(row)          -- is this the row a question is open for?
		local a = MARK.rowAsked
		if a and GetTime() - a.at > MARK.ARM then MARK.rowAsked, a = nil, nil end
		return a and a.bag == row.bag and a.slot == row.slot and a.id == row.id and a.count == row.count or false
	end

	-- After a click's own two calls: what came of it. The game may take a moment, so the bags
	-- are looked at a few times before anything is said.
	function MARK.After(t, kind, id)
		local d = Note("destroy")
		MARK.Off()
		if not (kind == "item" and id == t.id) then
			if kind ~= nil then ClearCursor() end       -- whatever came up goes back
			return MARK.No(t, "the game did not let it be picked up")
		end
		d.hand = t.hand                                 -- for the author: still in the hand right after DeleteCursorItem()?
		local looks = 0
		local function Look()
			looks = looks + 1
			if MARK.Count(t.id) <= t.had - t.count then
				MARK.tried = nil
				d.ok = (d.ok or 0) + 1
				-- what is thrown away was no income: it comes off what the session looted
				local ses = cdb.session
				local looted = ses and ses.items and ses.items[t.id]
				if looted then
					ses.items[t.id] = looted > t.count and looted - t.count or nil
					local value, complete = Loot.Value(ses)
					if complete then ses.itemValue = value end
					Loot.Recount()
				end
				return Print("destroyed " .. MARK.Name(t) .. ".")
			end
			if looks < 5 then
				return C_Timer.After(0.3, function() Safe(Look) end)
			end
			local held, heldID = GetCursorInfo()
			if held == "item" and heldID == t.id then ClearCursor() end     -- still in the hand: back to its place
			MARK.No(t, "the game refused")
		end
		C_Timer.After(0.2, function() Safe(Look) end)
	end

	x:RegisterForClicks("LeftButtonUp")
	-- Picking the stack up and destroying it stay in the click's own handler, with nothing wrapped
	-- around them and the x still showing: that is how the game takes DeleteCursorItem() (seen on
	-- 2026-12-12; called inside Safe(), after hiding the x, the game blocked it every time). The
	-- same lines stand in both click handlers on purpose.
	x:SetScript("OnClick", function()
		local fine, t = Safe(MARK.Click)
		if not (fine and t) then return end
		local d = Note("destroy")
		d.err, d.blocked = nil, nil
		C.PickupContainerItem(t.bag, t.slot)
		local kind, id = GetCursorInfo()
		if kind == "item" and id == t.id then
			DeleteCursorItem()
			t.hand = GetCursorInfo() ~= nil
		end
		Safe(MARK.After, t, kind, id)
	end)
	function MARK.RowClick(b)           -- set as the OnClick of a row's x, so the game calls it straight
		local fine, t = Safe(MARK.RowAsk, b)
		if not (fine and t) then return end
		local d = Note("destroy")
		d.err, d.blocked = nil, nil
		C.PickupContainerItem(t.bag, t.slot)
		local kind, id = GetCursorInfo()
		if kind == "item" and id == t.id then
			DeleteCursorItem()
			t.hand = GetCursorInfo() ~= nil
		end
		Safe(MARK.After, t, kind, id)
	end
	x:SetScript("OnEnter", function() MARK.over = true; Safe(MARK.Say) end)
	x:SetScript("OnLeave", function() MARK.over = nil; Safe(MARK.Say) end)
	x:SetScript("OnHide", function() ask:Hide() end)

	local watch, since = CreateFrame("Frame"), 0
	MARK.watch = watch
	watch:Hide()
	watch:SetScript("OnUpdate", function(_, elapsed)
		since = since + (Plain(elapsed) or 0.05)
		if since < 0.05 then return end
		since = 0
		Safe(MARK.Hover)
	end)
	function MARK.Watch()               -- the mouse is only followed while the switch is on
		local on = db and db.enabled and db.destroyX and true or false
		watch:SetShown(on)
		if not on then MARK.Off() end
	end
end

-- The game asks for a typed word before a rare or better item is destroyed. Once that question
-- is open, the word is put in; the click on Yes (or the Enter key) stays the player's.
function MARK.Fill(which)
	if not (db and db.enabled and db.fillDelete) then return end
	if which ~= "DELETE_GOOD_ITEM" and which ~= "DELETE_GOOD_QUEST_ITEM" then return end
	local word = DELETE_ITEM_CONFIRM_STRING
	local dialog = type(StaticPopup_FindVisible) == "function" and StaticPopup_FindVisible(which)
	if type(word) ~= "string" or not dialog or (dialog.IsForbidden and dialog:IsForbidden()) then return end
	local box = dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
		or (dialog.GetName and dialog:GetName() and _G[dialog:GetName() .. "EditBox"])
	if not (box and box.SetText) then return end
	box:SetText(word)
	local d = Note("destroy")
	d.filled = (d.filled or 0) + 1
end

-- ---------------------------------------------------------------------------------------------
-- A newer version
--
-- An addon cannot look at the internet. What it can do is tell the AoE Farm of other players
-- its version, unseen, over the guild and the group. Whoever hears a higher number than its
-- own knows that a newer version is out, keeps that, and says so in chat with every login and
-- reload until it is installed. Whoever hears a lower number answers with its own.
-- ---------------------------------------------------------------------------------------------

local news = { PREFIX = "AoEFarm", URL = "curseforge.com/wow/addons/aoe-farm", GIT = "github.com/TimothyRoth/Aoe-Farm/releases/latest",
	KEEP = 14 * 24 * 3600,
	sent = {}, answer = {}, size = 0 }

function news.Parse(text)           -- "1.2.8" -> 1002008; nil for anything that is no version
	if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or #text > 11 then return nil end
	local a, b, c = text:match("^(%d%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
	return a and (tonumber(a) * 1000000 + tonumber(b) * 1000 + tonumber(c)) or nil
end

function news.Newer()               -- the newer version heard of, or nil
	local known, mine = news.Parse(db.newest), news.Parse(VERSION)
	if known and mine and known > mine and time() - (tonumber(db.newestAt) or 0) < news.KEEP then return db.newest end
	return nil
end

function news.Label()               -- for the window's header
	local newer = db.tellNew and news.Newer()
	return newer and (VERSION .. "   |cffffd200" .. newer .. " is out - click|r") or VERSION
end

function news.Tell()
	local newer = db.enabled and db.tellNew and news.Newer()
	if not newer then return end
	news.told = newer
	Print(format("version %s is out, you have %s. Get it with the CurseForge app, at |cffffd200%s|r or at |cffffd200%s|r - /aoe update shows the links to copy.",
		newer, VERSION, news.URL, news.GIT))
end

function news.Send(channel, answer)  -- an answer is always sent; the rest at most every ten seconds
	local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
	local now = GetTime()
	if not send or (not answer and news.sent[channel] and now - news.sent[channel] < 10) then return end
	news.sent[channel] = now
	local fine, result = pcall(send, news.PREFIX, VERSION, channel)   -- where the game allows no such message, nothing is sent
	Note("news")[channel] = fine and Plain(result) or tostring(result)   -- 0 is "sent"
end

function news.Broadcast()
	if not (db.enabled and db.tellNew) then return end
	if IsInGuild and IsInGuild() then news.Send("GUILD") end
	if not IsInGroup then return end
	if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then news.Send("INSTANCE_CHAT") end
	if IsInRaid and IsInRaid(LE_PARTY_CATEGORY_HOME) then
		news.Send("RAID")
	elseif IsInGroup(LE_PARTY_CATEGORY_HOME) then
		news.Send("PARTY")
	end
end

function news.Heard(prefix, text, channel)
	if not (db.enabled and db.tellNew) then return end
	if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(channel)) then return end
	if prefix ~= news.PREFIX then return end
	local theirs, mine = news.Parse(text), news.Parse(VERSION)
	if not (theirs and mine) then return end
	local n = Note("news")
	n.heard = (n.heard or 0) + 1
	if theirs < mine then               -- an older one: answer a little later, unless someone else has by then
		if (channel == "GUILD" or channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT") and not news.answer[channel] then
			news.answer[channel] = true
			C_Timer.After(1 + math.random() * 4, function()
				if news.answer[channel] then
					news.answer[channel] = nil
					Safe(news.Send, channel, true)
				end
			end)
		end
		return
	end
	news.answer[channel] = nil          -- one as new as this one has spoken: no answer needed
	if theirs == mine then return end
	local known = news.Newer()
	if not known or theirs >= news.Parse(known) then db.newest, db.newestAt = text, time() end
	if news.told ~= db.newest then news.Tell() end
end

function news.Login()
	if not news.Newer() then db.newest, db.newestAt = nil, nil end   -- installed by now, or heard too long ago
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, news.PREFIX) end
	news.size = GetNumGroupMembers and Plain(GetNumGroupMembers()) or 0
	C_Timer.After(8, function()             -- once the chat is there, after the game's own lines
		Safe(news.Tell)
		Safe(news.Broadcast)
	end)
end

-- ---------------------------------------------------------------------------------------------
-- The window: an overview of the session, and the settings
-- ---------------------------------------------------------------------------------------------

local window
local AR, AG, AB = 0.05, 0.82, 0.62            -- the accent colour
local WIN_W, PAD, HEAD_H, TABS_H = 440, 12, 40, 28
local INNER = WIN_W - 2 * PAD
local COL_W = (INNER - 40) / 2                 -- two columns inside a card
local MAX_SHIELD_ROWS, MAX_CHEAP_ROWS = 5, 8
local ICON = "Interface\\Icons\\INV_Shield_04"
local SetEnabledFromBox                        -- defined with the on/off switch, further down

local function Fill(frame, layer, r, g, b, a)
	local t = frame:CreateTexture(nil, layer)
	t:SetAllPoints()
	t:SetColorTexture(r, g, b, a or 1)
	return t
end

local function Outline(frame, r, g, b, a)
	local edges = {}
	for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local t = frame:CreateTexture(nil, "BORDER")
		t:SetColorTexture(r, g, b, a or 1)
		if i <= 2 then
			t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
		else
			t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
		end
		edges[i] = t
	end
	return edges
end

local function Tint(edges, r, g, b)
	for i = 1, 4 do edges[i]:SetColorTexture(r, g, b, 1) end
end

local function WText(parent, size, r, g, b)    -- window text: no outline, a soft shadow
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT, size, "")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.9)
	fs:SetTextColor(r or 0.92, g or 0.93, b or 0.95)
	fs:SetJustifyH("LEFT")
	return fs
end

local function OneLine(fs, width)
	fs:SetWidth(width)
	fs:SetWordWrap(false)
	return fs
end

local function Click()
	if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
		pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end
end

local function Card(parent, title)
	local c = CreateFrame("Frame", nil, parent)
	c:SetWidth(INNER)
	Fill(c, "BACKGROUND", 0.085, 0.095, 0.125, 1)
	Outline(c, 0.16, 0.18, 0.23, 1)
	local stripe = c:CreateTexture(nil, "ARTWORK")
	stripe:SetColorTexture(AR, AG, AB, 1)
	stripe:SetSize(2, 10)
	stripe:SetPoint("TOPLEFT", 10, -10)
	c.title = WText(c, 10, 0.62, 0.66, 0.72)
	c.title:SetPoint("LEFT", stripe, "RIGHT", 6, 0)
	c.title:SetText(title)
	return c
end

local function FlatButton(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 20)
	Fill(b, "BACKGROUND", 0.13, 0.15, 0.19, 1)
	local edges = Outline(b, 0.24, 0.27, 0.33, 1)
	b.label = WText(b, 11)
	b.label:SetPoint("CENTER", 0, 0)
	b.label:SetText(label)
	b.Fit = function(pad)               -- fonts differ: a button is never narrower than its text
		b:SetWidth(math.max(width, (b.label:GetStringWidth() or 0) + (pad or 18)))
	end
	b.Fit()
	b.edges = edges
	b:SetScript("OnEnter", function() Tint(edges, AR, AG, AB); b.label:SetTextColor(AR, AG, AB) end)
	b:SetScript("OnLeave", function() Tint(edges, 0.24, 0.27, 0.33); b.label:SetTextColor(0.92, 0.93, 0.95) end)
	b:SetScript("OnClick", function() Click(); Safe(onClick) end)
	return b
end

-- A switch: label on the left, a sliding knob on the right.
local function Toggle(parent, label, key, onChange, width)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 22)
	b.label = WText(b, 12)
	b.label:SetPoint("LEFT", 0, 0)
	b.label:SetText(label)
	local track = b:CreateTexture(nil, "BACKGROUND")
	track:SetSize(30, 14)
	track:SetPoint("RIGHT", 0, 0)
	local knob = b:CreateTexture(nil, "ARTWORK")
	knob:SetSize(10, 10)
	local hover = false
	b.Refresh = function()
		local on = db[key] and true or false
		knob:ClearAllPoints()
		if on then
			knob:SetPoint("RIGHT", track, "RIGHT", -2, 0)
			knob:SetColorTexture(1, 1, 1, 1)
			track:SetColorTexture(AR, AG, AB, 1)
		else
			knob:SetPoint("LEFT", track, "LEFT", 2, 0)
			knob:SetColorTexture(0.55, 0.58, 0.64, 1)
			track:SetColorTexture(0.17, 0.19, 0.24, 1)
		end
		if hover then b.label:SetTextColor(1, 1, 1)
		elseif on then b.label:SetTextColor(0.92, 0.93, 0.95)
		else b.label:SetTextColor(0.55, 0.58, 0.64) end
	end
	b:SetScript("OnEnter", function() hover = true; b.Refresh() end)
	b:SetScript("OnLeave", function() hover = false; b.Refresh() end)
	b:SetScript("OnClick", function()
		db[key] = not db[key]
		Click()
		b.Refresh()
		if window then window.RefreshWidgets() end       -- what depends on this switch dims or lights up
		Safe(function()
			if onChange then onChange() end
			Render()
		end)
	end)
	return b
end

-- A number with - and + beside it.
local function Stepper(parent, label, key, low, high, onChange, width, unit, step)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 22)
	f.label = WText(f, 12)
	f.label:SetPoint("LEFT", 0, 0)
	f.label:SetText(label)
	local function Step(by)
		db[key] = max(low, min(high, (tonumber(db[key]) or low) + by))
		f.Refresh()
		if onChange then onChange() end
		Render()
	end
	local plus = FlatButton(f, "+", 20, function() Step(step or 1) end)
	plus:SetPoint("RIGHT", 0, 0)
	f.value = WText(f, 12, AR, AG, AB)
	f.value:SetWidth(unit and 36 or 28)
	f.value:SetJustifyH("CENTER")
	f.value:SetPoint("RIGHT", plus, "LEFT", 0, 0)
	local minus = FlatButton(f, "-", 20, function() Step(-(step or 1)) end)
	minus:SetPoint("RIGHT", f.value, "LEFT", 0, 0)
	f.Refresh = function() f.value:SetText(tostring(db[key]) .. (unit or "")) end
	return f
end

-- One of several: the button shows the current one, a click takes the next (right-click the one before).
local function Choice(parent, label, key, options, onChange, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 22)
	f.label = WText(f, 12)
	f.label:SetPoint("LEFT", 0, 0)
	f.label:SetText(label)
	local b = FlatButton(f, "", 112)
	b:SetPoint("RIGHT", 0, 0)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local swatch = b:CreateTexture(nil, "ARTWORK")
	swatch:SetSize(8, 8)
	swatch:SetPoint("LEFT", 6, 0)
	local function Index()
		for i, o in ipairs(options) do
			if o[1] == db[key] then return i end
		end
		return 1
	end
	f.Refresh = function()
		local o = options[Index()]
		b.label:SetText(o[2])
		b.Fit(30)                         -- the colour swatch sits left of the text
		local c = MARK.colors[o[1]]
		swatch:SetShown(c ~= nil)
		if c then swatch:SetColorTexture(c[1], c[2], c[3], 1) end
	end
	b:SetScript("OnClick", function(_, mouse)
		Click()
		local i = Index() + (mouse == "RightButton" and -1 or 1)
		if i > #options then i = 1 elseif i < 1 then i = #options end
		db[key] = options[i][1]
		f.Refresh()
		Safe(function() if onChange then onChange() end end)
	end)
	b:HookScript("OnEnter", function()
		if not GameTooltip then return end
		GameTooltip:SetOwner(b, "ANCHOR_TOP")
		GameTooltip:AddLine("Click: the next one", 1, 1, 1)
		GameTooltip:AddLine("Right-click: the one before", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function()
		if GameTooltip then GameTooltip:Hide() end
	end)
	return f
end

-- A line to type in.
local function Input(parent, width, text)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(width, 20)
	Fill(e, "BACKGROUND", 0.04, 0.045, 0.06, 1)
	local edges = Outline(e, 0.24, 0.27, 0.33, 1)
	e:SetAutoFocus(false)
	e:SetFont(STANDARD_TEXT_FONT, 11, "")
	e:SetTextColor(0.92, 0.93, 0.95)
	e:SetTextInsets(6, 6, 0, 0)
	e:SetMaxLetters(40)
	e:SetText(text or "")
	e:SetScript("OnEscapePressed", function() e:ClearFocus() end)
	e:SetScript("OnEnterPressed", function() e:ClearFocus() end)
	e:SetScript("OnEditFocusGained", function() Tint(edges, AR, AG, AB) end)
	e:SetScript("OnEditFocusLost", function() Tint(edges, 0.24, 0.27, 0.33) end)
	return e
end

-- The swap key: shows it; a click, then a key or mouse button, sets it. Right-click takes it away.
local MODIFIER = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1, UNKNOWN = 1 }
local function KeyPick(parent, width)
	local b = FlatButton(parent, "", width)
	local listening, note = false, nil
	b.Refresh = function()
		if note then
			b.label:SetText(note)
			b.label:SetTextColor(1, 0.25, 0.15)
		elseif listening then
			b.label:SetText("press a key ...")
			b.label:SetTextColor(AR, AG, AB)
		else
			local key = SwapKey()
			b.label:SetText(key or "click, then press a key")
			if key then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(1, 0.25, 0.15) end
		end
		b.Fit()
	end
	b.Stop = function()
		if not listening then return end
		listening = false
		b:EnableKeyboard(false)
		b:EnableMouseWheel(false)
		b.Refresh()
	end
	local function Take(key)
		if key ~= "ESCAPE" then
			local _, done, why = Safe(BindSwapKey, (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
				.. (IsShiftKeyDown() and "SHIFT-" or "") .. key)
			if not done and why then           -- refused: say so in the box for a moment
				note = why
				C_Timer.After(2.5, function() note = nil; b.Refresh() end)
			end
		end
		b.Stop()
		b.Refresh()
	end
	b:EnableKeyboard(false)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function(_, mouse)
		Click()
		if listening then
			local extra = ({ MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" })[mouse]
			if extra then return Take(extra) end
			return b.Stop()
		end
		if mouse == "RightButton" then
			Safe(BindSwapKey, nil)
			return b.Refresh()
		end
		if mouse ~= "LeftButton" then return end
		if InCombatLockdown() then return Print("keys cannot be changed in a fight.") end
		listening = true
		b:EnableKeyboard(true)
		b:EnableMouseWheel(true)
		b.Refresh()
	end)
	b:SetScript("OnKeyDown", function(_, key)
		if listening and not MODIFIER[key] then Take(key) end
	end)
	b:SetScript("OnMouseWheel", function(_, delta)
		if listening then Take(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
	end)
	b:SetScript("OnEnter", function()
		Tint(b.edges, AR, AG, AB)
		if not GameTooltip then return end
		GameTooltip:SetOwner(b, "ANCHOR_TOP")
		GameTooltip:AddLine("Swap key")
		GameTooltip:AddLine("Click, then press a free key or a mouse button (3, 4, 5, wheel).", 1, 1, 1)
		GameTooltip:AddLine("Right-click: remove the key.", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		Tint(b.edges, 0.24, 0.27, 0.33)
		b.Refresh()
		if GameTooltip then GameTooltip:Hide() end
	end)
	b:SetScript("OnHide", b.Stop)
	return b
end

local function DefaultAbility()                -- Consecration, in the client's language
	local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(26573)) or (GetSpellInfo and GetSpellInfo(26573))
	return type(name) == "string" and name ~= "" and name or "Consecration"
end

local function Stat(parent, caption)           -- a big number with a small caption under it
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(INNER / 3, 44)
	f.value = WText(f, 20, 1, 1, 1)
	f.value:SetPoint("TOP", 0, 0)
	f.value:SetJustifyH("CENTER")
	f.caption = WText(f, 10, 0.55, 0.58, 0.64)
	f.caption:SetPoint("TOP", f.value, "BOTTOM", 0, -5)
	f.caption:SetJustifyH("CENTER")
	f.caption:SetText(caption)
	return f
end

local function SmallIcon(parent, size)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(size, size)
	Fill(holder, "BACKGROUND", 0, 0, 0, 1)
	holder.tex = holder:CreateTexture(nil, "ARTWORK")
	holder.tex:SetPoint("TOPLEFT", 1, -1)
	holder.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	holder.tex:SetTexCoord(0.1, 0.9, 0.1, 0.9)
	return holder
end

local function ShieldRow(card, index)
	local row = CreateFrame("Frame", nil, card)
	row:SetSize(INNER - 20, 24)
	row:SetPoint("TOPLEFT", 10, -28 - (index - 1) * 24)
	row.icon = SmallIcon(row, 18)
	row.icon:SetPoint("LEFT", 0, 0)
	row.name = OneLine(WText(row, 12), 162)
	row.name:SetPoint("LEFT", 24, 0)
	row.tag = WText(row, 9, AR, AG, AB)
	row.tag:SetPoint("LEFT", 190, 0)
	local back = CreateFrame("Frame", nil, row)
	back:SetSize(92, 10)                  -- ends well before "100 / 100", which the longer bar covered
	back:SetPoint("LEFT", 226, 0)
	Fill(back, "BACKGROUND", 0.03, 0.035, 0.05, 1)
	row.bar = CreateFrame("StatusBar", nil, back)
	row.bar:SetPoint("TOPLEFT", 1, -1)
	row.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	row.bar:SetStatusBarTexture(WHITE)
	row.value = WText(row, 12)
	row.value:SetPoint("RIGHT", 0, 0)
	row.value:SetJustifyH("RIGHT")
	return row
end

local function CheapRow(card, index)
	local row = CreateFrame("Frame", nil, card)
	row:SetSize(INNER - 20, 20)
	row:SetPoint("TOPLEFT", 10, -28 - (index - 1) * 20)
	row.rank = WText(row, 12, 1, 0.3, 0.2)
	row.rank:SetPoint("LEFT", 0, 0)
	row.rank:SetText(index)
	row.icon = SmallIcon(row, 16)
	row.icon:SetPoint("LEFT", 16, 0)
	row.name = OneLine(WText(row, 12), 270)
	row.name:SetPoint("LEFT", 38, 0)
	row.value = WText(row, 12)
	row.value:SetPoint("RIGHT", 0, 0)
	row.value:SetJustifyH("RIGHT")
	return row
end

Loot.QUALITIES = { { 0, "Grey only" }, { 1, "Up to white" }, { 2, "Up to green" }, { 3, "Up to blue" } }
local function Rescan()            -- settings that change what a scan returns
	local bagsOK = ScanBags()
	local wornOK = ScanWorn()
	S.complete = bagsOK and wornOK
	UpdateKeyList()
	CheckShield()
	MarkSoon()
end

function Loot.Keep(id, on)          -- the keep list: never marked, never sold as junk, never under the x
	db.keep[id] = on and true or nil
	local name, link = GetItemInfo(id)
	Print((link or name or ("item " .. id)) .. (on and " is on the keep list: never marked, never sold as junk, no x to destroy it."
		or " is off the keep list."))
	Rescan()
	RefreshWindow()
end

-- Repairing: everything, from the player's own gold, when a merchant window opens (its own
-- switch, off to begin with). If the gold does not reach while stacks are being sold, it is
-- tried once more when they are sold.
function Loot.Mend(again)
	if not (db.enabled and db.autoRepair and Loot.open.MERCHANT_SHOW) then return end
	if not (CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost and RepairAllItems) then return end
	local cost, can = GetRepairAllCost()
	cost = Plain(cost)
	if not cost or cost <= 0 then return end
	local money = Plain(GetMoney())
	if can and money and money >= cost then
		RepairAllItems()
		Print("repaired everything for " .. Money(cost) .. ".")
	elseif Loot.selling and not again then
		Loot.mendLater = true
	else
		Print("not repaired: it costs " .. Money(cost) .. (money and (", you have " .. Money(money)) or "") .. ".")
	end
end

-- Selling: grey items that a merchant pays for - and, if the player chose a quality, what else
-- is of that quality or below (Loot.Sells) - one stack at a time. By itself when a merchant
-- window opens (its own switch, off to begin with), or on the player's click.
function Loot.SellJunk(auto)
	if Loot.selling then return end
	if not Loot.open.MERCHANT_SHOW then return Print("that needs an open merchant window.") end
	if InCombatLockdown() then
		if not auto then Print("not in a fight.") end
		return
	end
	ScanBags()
	local queue, sold, worth = {}, 0, 0
	for _, it in ipairs(S.junk) do queue[#queue + 1] = it end
	if #queue == 0 then
		if not auto then Print("no junk in the bags.") end
		return
	end
	local function Next()
		local it = table.remove(queue)
		if not it or not Loot.open.MERCHANT_SHOW or InCombatLockdown() or HandsTied() then
			Loot.selling = nil
			if sold > 0 then
				Print(format("sold %d %s%s for %s.", sold, (tonumber(db.sellQuality) or 0) > 0 and "" or "junk ",
					sold == 1 and "stack" or "stacks", Money(worth)))
			end
			if Loot.mendLater then
				Loot.mendLater = nil
				C_Timer.After(0.3, function() Safe(Loot.Mend, true) end)      -- once the gold has arrived
			end
			return
		end
		local info = C.GetContainerItemInfo(it.bag, it.slot)
		local _, _, _, _, _, classID = GetItemInfoInstant(it.id)
		if info and info.itemID == it.id and Loot.Sells(info, classID) and not info.isLocked and not db.keep[it.id] then
			C.UseContainerItem(it.bag, it.slot)
			sold, worth = sold + 1, worth + it.value
		end
		C_Timer.After(0.15, function() Safe(Next) end)
	end
	Loot.selling = true
	Next()
end

local minimapIcons
local function ApplyMinimap()
	if type(db.minimap) ~= "table" then db.minimap = {} end
	db.minimap.hide = not db.minimapButton or nil
	if not minimapIcons then return end
	if db.minimapButton then minimapIcons:Show(ADDON) else minimapIcons:Hide(ADDON) end
end

-- Where to get the newest version: a small box with the two links in it, the first one marked,
-- so Ctrl+C takes it along (text in the chat can be neither clicked nor copied).
function news.Show()
	local box = news.box
	if not box then
		box = CreateFrame("Frame", "AoEFarmUpdate", UIParent)
		news.box = box
		box:SetSize(440, 190)
		box:SetPoint("CENTER", 0, 140)
		box:SetFrameStrata("DIALOG")
		box:EnableMouse(true)
		Fill(box, "BACKGROUND", 0.07, 0.08, 0.1, 0.97)
		Outline(box, 0, 0, 0, 1)
		box.title = WText(box, 13, 1, 1, 1)
		box.title:SetPoint("TOPLEFT", 14, -13)
		local function Link(label, url, y)      -- a line that holds a link and keeps holding it
			local caption = WText(box, 10, 0.45, 0.48, 0.54)
			caption:SetPoint("TOPLEFT", 14, y)
			caption:SetText(label)
			local e = Input(box, 412, "")
			e:SetMaxLetters(0)
			e:SetPoint("TOPLEFT", 14, y - 14)
			e.url = "https://" .. url
			e:SetScript("OnTextChanged", function(_, typed)
				if typed then
					e:SetText(e.url)
					e:HighlightText()
				end
			end)
			e:HookScript("OnEditFocusGained", function() e:HighlightText() end)
			e:HookScript("OnEditFocusLost", function() e:HighlightText(0, 0) end)
			e:SetScript("OnEscapePressed", function() box:Hide() end)
			e:SetScript("OnEnterPressed", function() box:Hide() end)
			return e
		end
		box.link = Link("CURSEFORGE", news.URL, -38)
		box.git = Link("GITHUB", news.GIT, -80)
		box.note = WText(box, 11, 0.62, 0.65, 0.71)
		box.note:SetPoint("TOPLEFT", 14, -124)
		box.note:SetWidth(412)
		box.note:SetText("Click a link, Ctrl+C copies it. The CurseForge app updates the addon by itself. By hand: download the zip and unpack it over the old AoEFarm folder in Interface/AddOns. Your settings are kept.")
		local close = FlatButton(box, "Close", 70, function() box:Hide() end)
		close:SetPoint("BOTTOMRIGHT", -14, 10)
		if UISpecialFrames then table.insert(UISpecialFrames, "AoEFarmUpdate") end
	end
	local newer = news.Newer()
	box.title:SetText(newer and format("AoE Farm %s is out - you have %s. Get it here:", newer, VERSION)
		or format("You have AoE Farm %s. The newest version is always here:", VERSION))
	box.link:SetText(box.link.url)
	box.git:SetText(box.git.url)
	box:Show()
	box.link:SetFocus()
	box.link:HighlightText()
end

local function BuildWindow()
	local f = CreateFrame("Frame", "AoEFarmWindow", UIParent)
	f:SetSize(WIN_W, 500)
	-- Hung up by its top edge, so the tabs stay put when a page is taller or shorter; right of
	-- the middle, so the tiles and the warning line stay in view while the switches are tried.
	f.Place = function()
		f:ClearAllPoints()
		if db.wx and db.wy then
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.wx, db.wy)
		else
			f:SetPoint("TOP", UIParent, "CENTER", 480, 400)
		end
	end
	f.Place()
	f:SetFrameStrata("DIALOG")
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		local left, top = f:GetLeft(), f:GetTop()
		if left and top then db.wx, db.wy = floor(left + 0.5), floor(top + 0.5) end
		if f.SetUserPlaced then f:SetUserPlaced(false) end
		f.Place()
	end)
	f:SetClampedToScreen(true)
	Fill(f, "BACKGROUND", 0.05, 0.055, 0.075, 0.97)
	Outline(f, 0, 0, 0, 1)
	f.widgets = {}
	local function Keep(w) f.widgets[#f.widgets + 1] = w; return w end

	-- header: icon, name, the master switch, close
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(HEAD_H)
	Fill(head, "BACKGROUND", 0.075, 0.085, 0.11, 1)
	local line = head:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(AR, AG, AB, 1)
	line:SetHeight(2)
	line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
	local icon = SmallIcon(head, 24)
	icon:SetPoint("LEFT", 10, 1)
	icon.tex:SetTexture(ICON)
	local title = WText(head, 16, 1, 1, 1)
	title:SetPoint("LEFT", icon, "RIGHT", 9, 0)
	title:SetText("AoE Farm")
	local version = WText(head, 10, 0.45, 0.48, 0.54)
	version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 6, 1)
	version:SetText(VERSION)
	f.version = version
	local get = CreateFrame("Button", nil, head)        -- a click on the version: where to get the newest
	get:SetAllPoints(version)
	get:SetScript("OnClick", function() Click(); Safe(news.Show) end)
	local close = FlatButton(head, "x", 22, function() f:Hide() end)
	close:SetPoint("RIGHT", -9, 1)
	local master = Keep(Toggle(head, "", "enabled", SetEnabledFromBox, 78))
	master:SetPoint("RIGHT", close, "LEFT", -12, 0)
	local masterRefresh = master.Refresh
	master.Refresh = function()
		master.label:SetText(db.enabled and "ON" or "OFF")
		masterRefresh()
		if db.enabled then master.label:SetTextColor(AR, AG, AB) else master.label:SetTextColor(1, 0.25, 0.15) end
	end

	-- tabs
	local pages, tabs = {}, {}
	local function ShowPage(which)
		f.page = which
		for name, page in pairs(pages) do page:SetShown(name == which) end
		for name, tab in pairs(tabs) do
			tab.under:SetShown(name == which)
			if name == which then tab.label:SetTextColor(1, 1, 1) else tab.label:SetTextColor(0.5, 0.53, 0.59) end
		end
		Safe(RefreshWindow)
	end
	local function Tab(name, label, x)
		local t = CreateFrame("Button", nil, f)
		t:SetSize(84, TABS_H)
		t:SetPoint("TOPLEFT", x, -HEAD_H - 1)
		t.label = WText(t, 12)
		t.label:SetPoint("CENTER", 0, 0)
		t.label:SetText(label)
		t.under = t:CreateTexture(nil, "ARTWORK")
		t.under:SetColorTexture(AR, AG, AB, 1)
		t.under:SetHeight(2)
		t.under:SetPoint("BOTTOMLEFT", 10, 2); t.under:SetPoint("BOTTOMRIGHT", -10, 2)
		t:SetScript("OnClick", function() Click(); ShowPage(name) end)
		t:SetScript("OnEnter", function() t.label:SetTextColor(1, 1, 1) end)
		t:SetScript("OnLeave", function()
			if f.page ~= name then t.label:SetTextColor(0.5, 0.53, 0.59) end
		end)
		tabs[name] = t
		local page = CreateFrame("Frame", nil, f)
		page:SetPoint("TOPLEFT", PAD, -HEAD_H - TABS_H - 8)
		page:SetSize(INNER, 10)
		pages[name] = page
		return page
	end
	local overview = Tab("overview", "Overview", PAD - 10)
	local loot = Tab("loot", "Loot", PAD + 74)
	local swapPage = Tab("swap", "Shield swap", PAD + 158)
	local bagsPage = Tab("bags", "Bags", PAD + 242)
	local settings = Tab("settings", "Settings", PAD + 326)
	local function Tip(frame, ...)                 -- a tooltip of plain lines
		local lines = { ... }
		frame:SetScript("OnEnter", function()
			if not GameTooltip then return end
			GameTooltip:SetOwner(frame, "ANCHOR_TOP")
			for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
			GameTooltip:Show()
		end)
		frame:SetScript("OnLeave", function()
			if GameTooltip then GameTooltip:Hide() end
		end)
	end

	-- overview: the session
	local sc = Card(overview, "SESSION")
	sc:SetHeight(120)
	sc:SetPoint("TOPLEFT", 0, 0)
	local newSession = FlatButton(sc, "New session", 92, function() Loot.New(); Render(); RefreshWindow() end)
	newSession:SetPoint("TOPRIGHT", -8, -6)
	f.rate = Stat(sc, "PER HOUR")
	f.rate:SetPoint("TOPLEFT", 0, -34)
	f.earned = Stat(sc, "LOOTED")
	f.earned:SetPoint("TOPLEFT", INNER / 3, -34)
	f.time = Stat(sc, "TIME")
	f.time:SetPoint("TOPLEFT", INNER / 3 * 2, -34)
	f.sessionCard = sc
	f.sub = WText(sc, 11, 0.55, 0.58, 0.64)        -- two lines, a third for the dungeon runs
	f.sub:SetWidth(INNER - 20)
	f.sub:SetSpacing(3)
	f.sub:SetPoint("BOTTOMLEFT", 10, 8)

	-- loot: what the gold per hour is made of, and the list of what was looted
	local lc = Card(loot, "LOOTED THIS SESSION")
	lc:SetPoint("TOPLEFT", 0, 0)
	local newLoot = FlatButton(lc, "New session", 92, function() Loot.New(); Render(); RefreshWindow() end)
	newLoot:SetPoint("TOPRIGHT", -8, -6)
	f.lootCoin = Stat(lc, "RAW GOLD")
	f.lootCoin:SetPoint("TOPLEFT", 0, -34)
	f.lootItems = Stat(lc, "LOOT AT VENDOR PRICE")
	f.lootItems:SetPoint("TOPLEFT", INNER / 3, -34)
	f.lootTotal = Stat(lc, "TOTAL")
	f.lootTotal:SetPoint("TOPLEFT", INNER / 3 * 2, -34)
	-- two small lines that take a second line each when they are wider than the card (Loot.Fit)
	f.lootSub = WText(lc, 11, 0.55, 0.58, 0.64)
	f.lootSub:SetPoint("TOPLEFT", 10, -86)
	f.lootRuns = WText(lc, 11, 0.55, 0.58, 0.64)                           -- what the dungeon runs brought
	f.lootRuns:SetPoint("TOPLEFT", 10, -104)
	for _, line in ipairs({ f.lootSub, f.lootRuns }) do
		line:SetWidth(INNER - 20)
		line:SetJustifyH("LEFT")
		line:SetJustifyV("TOP")
		line:SetSpacing(3)
	end
	f.lootMeasure = WText(lc, 11)                  -- never shown: it only says how wide a text is
	f.lootMeasure:SetPoint("TOPLEFT", 10, -86)
	f.lootMeasure:Hide()
	f.lootRows = {}
	for i = 1, Loot.ROWS do
		local row = CheapRow(lc, i)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 10, -108 - (i - 1) * 20)
		row.rank:SetText("")
		f.lootRows[i] = row
	end
	f.lootMore = OneLine(WText(lc, 11, 0.55, 0.58, 0.64), INNER - 20)
	f.lootAt = 0                                   -- the list scrolls with the mouse wheel
	lc:EnableMouseWheel(true)
	lc:SetScript("OnMouseWheel", function(_, delta)
		f.lootAt = max(0, (f.lootAt or 0) - delta * 3)
		Safe(RefreshWindow)
	end)
	f.lootCard = lc
	local pc = Card(loot, "EARLIER SESSIONS")
	pc:SetPoint("TOPLEFT", lc, "BOTTOMLEFT", 0, -8)
	local forget = FlatButton(pc, "Forget them", 92, function() Loot.Forget(); RefreshWindow() end)
	forget:SetPoint("TOPRIGHT", -8, -6)
	f.pastRows = {}
	for i = 1, Loot.PAST do
		local line = OneLine(WText(pc, 12), INNER - 20)
		line:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 18)
		f.pastRows[i] = line
	end
	f.pastCard = pc

	-- overview: the shields
	local hc = Card(overview, "SHIELDS")
	hc:SetPoint("TOPLEFT", sc, "BOTTOMLEFT", 0, -8)
	local swapNow = FlatButton(hc, "Swap now", 92, SwapNow)
	swapNow:SetPoint("TOPRIGHT", -8, -6)
	f.shieldRows = {}
	for i = 1, MAX_SHIELD_ROWS do f.shieldRows[i] = ShieldRow(hc, i) end
	f.shieldNote = WText(hc, 11, 0.55, 0.58, 0.64)
	f.shieldNote:SetWidth(INNER - 20)
	f.shieldNote:SetJustifyV("TOP")
	f.shieldNote:SetSpacing(3)
	f.shieldCard = hc

	-- overview: what to throw away first
	local cc = Card(overview, "CHEAPEST IN THE BAGS")
	cc:SetPoint("TOPLEFT", hc, "BOTTOMLEFT", 0, -8)
	local hint = WText(cc, 10, 0.45, 0.48, 0.54)
	hint:SetPoint("TOPRIGHT", -10, -10)
	hint:SetText("click a row to keep it, its x to destroy it")
	f.cheapRows = {}
	for i = 1, MAX_CHEAP_ROWS do
		local row = CheapRow(cc, i)
		row:EnableMouse(true)
		row:SetScript("OnMouseUp", function()
			if row.id then Click(); Safe(Loot.Keep, row.id, true) end
		end)
		Tip(row, "Click: keep it", "It goes on the keep list (Bags tab): never marked, never sold as junk.")
		-- the x of the bags, here on the row: the same question, the same two clicks
		local x = CreateFrame("Button", nil, row)
		x:SetSize(14, 14)
		x:SetPoint("RIGHT", 0, 0)
		x.back = x:CreateTexture(nil, "BACKGROUND")
		x.back:SetAllPoints(x)
		x.mark = WText(x, 11)
		x.mark:SetPoint("CENTER", 0, 0)
		x.mark:SetText("x")
		x.row = row
		x:RegisterForClicks("LeftButtonUp")
		x:SetScript("OnClick", MARK.RowClick)      -- the game calls it straight: see there
		Tip(x, "Destroy this stack", "Click: it asks. Click again: the stack is gone for good. Not in a fight.")
		row.x = x
		f.cheapRows[i] = row
	end
	f.cheapNone = WText(cc, 12, 0.55, 0.58, 0.64)
	f.cheapNone:SetPoint("TOPLEFT", 10, -30)
	f.cheapNone:SetText("Nothing with a vendor price.")
	f.cheapCard = cc

	-- settings
	local L, R = 10, 10 + COL_W + 20
	local function Rows(card, n) card:SetHeight(28 + n * 24 + 8) end
	local function At(widget, card, x, row)
		widget:SetPoint("TOPLEFT", card, "TOPLEFT", x, -28 - (row - 1) * 24)
		return Keep(widget)
	end

	local tiles = Card(settings, "TILES")
	tiles:SetPoint("TOPLEFT", 0, 0)
	Rows(tiles, 3)
	At(Toggle(tiles, "Shield durability", "showShield", nil, COL_W), tiles, L, 1)
	At(Toggle(tiles, "Free bag slots", "showBags", nil, COL_W), tiles, R, 1)
	At(Toggle(tiles, "Gold per hour", "showGold", nil, COL_W), tiles, L, 2)
	At(Toggle(tiles, "Show without a shield", "always", nil, COL_W), tiles, R, 2)
	local move = FlatButton(tiles, "Move the tiles", 110, function() SetMoveMode(true) end)
	move:SetPoint("TOPLEFT", tiles, "TOPLEFT", L, -28 - 2 * 24 - 1)
	local resetPos = FlatButton(tiles, "Reset position", 110, function()
		db.x, db.y, db.bx, db.by, db.ax, db.ay = 0, 0, 0, 0, 0, 0
		PlaceRoot(); resetButton.Place(); alert.Place()
	end)
	resetPos:SetPoint("TOPLEFT", tiles, "TOPLEFT", R, -28 - 2 * 24 - 1)

	-- the page of its own for the shield swap: when, and what a fight needs
	local shield = Card(swapPage, "WHEN TO SWAP")
	shield:SetPoint("TOPLEFT", 0, 0)
	Rows(shield, 4)
	f.autoToggle = At(Toggle(shield, "Swap to the freshest shield automatically", "autoSwap", CheckShield, INNER - 20), shield, L, 1)
	At(Stepper(shield, "... when the equipped shield is down to", "swapPct", 1, 30, Rescan, INNER - 20, "%"), shield, L, 2)
	At(Toggle(shield, "Swap earlier between fights", "freshBetween", CheckShield, INNER - 20), shield, L, 3)
	At(Stepper(shield, "... between fights already at", "betweenPct", 5, 95, CheckShield, INNER - 20, "%", 5), shield, L, 4).needs = "freshBetween"

	-- the game may refuse an addon in a fight; a key press of the player it allows
	local fight = Card(swapPage, "IN THE MIDDLE OF A FIGHT")
	fight:SetPoint("TOPLEFT", shield, "BOTTOMLEFT", 0, -8)
	fight:SetHeight(28 + 4 * 24 + 66)
	local function Label(text, row)
		local t = WText(fight, 12, 0.92, 0.93, 0.95)
		t:SetPoint("TOPLEFT", fight, "TOPLEFT", L, -28 - (row - 1) * 24 - 4)
		t:SetText(text)
	end
	local function Right(widget, row)
		widget:SetPoint("TOPRIGHT", fight, "TOPRIGHT", -10, -28 - (row - 1) * 24 - 1)
		return widget
	end
	Label("Swap key (works in a fight)", 1)
	f.keyPick = Keep(Right(KeyPick(fight, 170), 1))
	f.stageToggle = At(Toggle(fight, "Place the fresh shield ready for your key press", "stage", Rescan, INNER - 20), fight, L, 2)
	Label("Macro: ability + swap", 3)
	local make = Right(FlatButton(fight, "Make macro", 84, function() MakeAbilityMacro(f.ability:GetText()) end), 3)
	f.ability = Input(fight, 150, DefaultAbility())
	f.ability:SetPoint("RIGHT", make, "LEFT", -6, 0)
	Label("Macro: swap button for the action bar", 4)
	Right(FlatButton(fight, "Make macro", 84, MakeSwapMacro), 4)
	f.fightNote = WText(fight, 11, 0.55, 0.58, 0.64)
	f.fightNote:SetWidth(INNER - 20)
	f.fightNote:SetJustifyH("LEFT")
	f.fightNote:SetJustifyV("TOP")
	f.fightNote:SetSpacing(3)
	f.fightNote:SetPoint("TOPLEFT", fight, "TOPLEFT", L, -28 - 4 * 24 - 8)
	f.StopKeyPick = f.keyPick.Stop
	f.swapHeight = shield:GetHeight() + fight:GetHeight() + 8

	-- the page for the bags: the marks, the keep list, the junk
	local bags = Card(bagsPage, "BAG MARKS")
	bags:SetPoint("TOPLEFT", 0, 0)
	Rows(bags, 6)
	At(Toggle(bags, "Mark the cheapest stacks with their vendor value", "markCheap", MarkSoon, INNER - 20), bags, L, 1)
	At(Stepper(bags, "How many stacks to mark and to list", "markCount", 1, MAX_CHEAP_ROWS, Rescan, INNER - 20), bags, L, 2)
	At(Choice(bags, "Look", "cheapStyle", MARK.styles, MarkSoon, COL_W), bags, L, 3).needs = "markCheap"
	At(Choice(bags, "Colour", "cheapColor", MARK.cheapColors, MarkSoon, COL_W), bags, R, 3).needs = "markCheap"
	At(Toggle(bags, "Mark what has no vendor price with a 0", "markZero", MarkSoon, INNER - 20), bags, L, 4)
	At(Choice(bags, "Look", "zeroStyle", MARK.styles, MarkSoon, COL_W), bags, L, 5).needs = "markZero"
	At(Choice(bags, "Colour", "zeroColor", MARK.zeroColors, MarkSoon, COL_W), bags, R, 5).needs = "markZero"
	At(Toggle(bags, "Price on all that sells", "markAll", MarkSoon, COL_W + 12), bags, L, 6)   -- a little wider: room for a wide font
	At(Choice(bags, "Colour", "allColor", MARK.allColors, MarkSoon, COL_W), bags, R, 6).needs = "markAll"

	local toss = Card(bagsPage, "DESTROYING ITEMS")
	toss:SetPoint("TOPLEFT", bags, "BOTTOMLEFT", 0, -8)
	toss:SetHeight(28 + 4 * 24 + 24)
	At(Toggle(toss, "Destroy from the bags: an x on the item you point at", "destroyX", function() MarkSoon(); RefreshWindow() end, INNER - 20), toss, L, 1)
	At(Choice(toss, "Its corner", "xCorner", MARK.corners, MARK.Off, COL_W), toss, L, 2).needs = "destroyX"
	At(Toggle(toss, "No question for grey items and worthless ones", "destroyQuick", MARK.Off, INNER - 20), toss, L, 3).needs = "destroyX"
	At(Toggle(toss, "Fill in DELETE when the game wants it typed", "fillDelete", nil, INNER - 20), toss, L, 4)
	local tossNote = OneLine(WText(toss, 11, 0.55, 0.58, 0.64), INNER - 20)
	tossNote:SetPoint("TOPLEFT", toss, "TOPLEFT", L, -28 - 4 * 24 - 3)
	tossNote:SetText("No x on: the keep list, hearthstone, spare shields, in a fight.")

	local keep = Card(bagsPage, "KEEP LIST")
	keep:SetPoint("TOPLEFT", toss, "BOTTOMLEFT", 0, -8)
	local keepLabel = WText(keep, 12)
	keepLabel:SetPoint("TOPLEFT", L, -32)
	keepLabel:SetText("Never marked, sold or destroyed")
	local function Dropped()                       -- an item from the bags, dropped on the box
		local kind, id = GetCursorInfo()
		if kind ~= "item" or not id then return Print("pick an item up from your bags and drop it on this box.") end
		ClearCursor()                              -- it goes back to where it was
		Loot.Keep(id, true)
	end
	local drop = FlatButton(keep, "drop an item here", 150, Dropped)
	drop:SetPoint("TOPRIGHT", -10, -29)
	drop:SetScript("OnReceiveDrag", function() Safe(Dropped) end)
	f.keepRows = {}
	for i = 1, Loot.KEEP_ROWS do
		local row = CheapRow(keep, i)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 10, -56 - (i - 1) * 20)
		row.rank:SetText("")
		row.value:SetText("take off")
		row.value:SetTextColor(0.45, 0.48, 0.54)
		row:EnableMouse(true)
		row:SetScript("OnMouseUp", function()
			if row.id then Click(); Safe(Loot.Keep, row.id, false) end
		end)
		Tip(row, "Click: take it off the keep list")
		f.keepRows[i] = row
	end
	f.keepNote = WText(keep, 11, 0.55, 0.58, 0.64)
	f.keepNote:SetWidth(INNER - 20)
	f.keepNote:SetJustifyV("TOP")
	f.keepNote:SetSpacing(3)
	f.keepAt = 0                                   -- the list scrolls with the mouse wheel
	keep:EnableMouseWheel(true)
	keep:SetScript("OnMouseWheel", function(_, delta)
		f.keepAt = max(0, (f.keepAt or 0) - delta * 2)
		Safe(RefreshWindow)
	end)
	f.keepCard, f.keepDrop = keep, drop

	local merchant = Card(bagsPage, "AT THE MERCHANT")
	merchant:SetPoint("TOPLEFT", keep, "BOTTOMLEFT", 0, -8)
	merchant:SetHeight(28 + 3 * 24 + 24)
	At(Toggle(merchant, "Sell junk when a merchant window opens", "sellJunk", nil, INNER - 20), merchant, L, 1)
	At(Choice(merchant, "Junk is", "sellQuality", Loot.QUALITIES, function() Rescan(); RefreshWindow() end, COL_W), merchant, L, 2)
	local sell = FlatButton(merchant, "Sell junk now", 110, function() Loot.SellJunk() end)
	sell:SetPoint("TOPRIGHT", merchant, "TOPRIGHT", -10, -28 - 24 - 1)
	At(Toggle(merchant, "Repair everything when a merchant window opens", "autoRepair", nil, INNER - 20), merchant, L, 3)
	f.junkNote = OneLine(WText(merchant, 11, 0.55, 0.58, 0.64), INNER - 20)
	f.junkNote:SetPoint("TOPLEFT", merchant, "TOPLEFT", L, -28 - 3 * 24 - 3)
	f.bagsHeight = bags:GetHeight() + toss:GetHeight() + merchant:GetHeight() + 3 * 8

	local session = Card(settings, "SESSION AND DUNGEON RUNS")
	session:SetPoint("TOPLEFT", tiles, "BOTTOMLEFT", 0, -8)
	Rows(session, 5)
	At(Toggle(session, "Take repair bills off the gold per hour", "netRepair", Loot.Recount, INNER - 20), session, L, 1)
	At(Toggle(session, "Stop the session clock while you are AFK or logged out", "pauseAFK", Loot.Afk, INNER - 20), session, L, 2)
	At(Toggle(session, "Count dungeon runs (the game allows 5 an hour)", "countRuns", nil, INNER - 20), session, L, 3)
	At(Toggle(session, "Say what each dungeon run brought", "runGold", nil, INNER - 20), session, L, 4)
	At(Toggle(session, "Keep a line on each of the last 5 sessions (Loot tab)", "history", nil, INNER - 20), session, L, 5)

	local warn = Card(settings, "WARNINGS")
	warn:SetPoint("TOPLEFT", session, "BOTTOMLEFT", 0, -8)
	Rows(warn, 4)
	At(Toggle(warn, "Shield: swap / repair", "warnShield", nil, COL_W), warn, L, 1)
	At(Toggle(warn, "Weapon nearly broken", "warnWeapon", nil, COL_W), warn, R, 1)
	At(Toggle(warn, "Bags full", "warnBags", nil, COL_W), warn, L, 2)
	At(Toggle(warn, "Not attacking", "warnAttack", nil, COL_W), warn, R, 2)
	At(Toggle(warn, "Shield warning sound", "sound", nil, COL_W), warn, L, 3).needs = "warnShield"
	At(Toggle(warn, "Bags nearly full", "warnBagsNear", nil, COL_W), warn, L, 4)
	At(Stepper(warn, "... at free slots", "bagsNear", 1, 10, nil, COL_W), warn, R, 4).needs = "warnBagsNear"

	local general = Card(settings, "GENERAL")
	general:SetPoint("TOPLEFT", warn, "BOTTOMLEFT", 0, -8)
	Rows(general, 5)
	local resetNow = FlatButton(general, "Reset dungeon now", 130, ResetDungeon)
	resetNow:SetPoint("TOPLEFT", general, "TOPLEFT", L, -28 - 4 * 24 - 1)
	At(Toggle(general, "Minimap button", "minimapButton", ApplyMinimap, COL_W), general, L, 1)
	At(Toggle(general, "\"Reset dungeon\" button when you leave a dungeon", "showReset", nil, INNER - 20), general, L, 2)
	At(Stepper(general, "... its size", "resetSize", 50, 400, reset.Preview, INNER - 20, "%", 25), general, L, 3).needs = "showReset"
	At(Toggle(general, "Say in chat when a newer version is out", "tellNew", function()
		version:SetText(news.Label())
		if db.tellNew then news.Tell(); news.Broadcast() end
	end, INNER - 20), general, L, 4)
	local getNew = FlatButton(general, "Get the newest version", 150, news.Show)
	getNew:SetPoint("LEFT", resetNow, "RIGHT", 8, 0)
	local slash = WText(general, 11, 0.45, 0.48, 0.54)
	slash:SetPoint("TOPLEFT", general, "TOPLEFT", R, -32)
	slash:SetText("/aoe help: all chat commands")
	f.settingsHeight = tiles:GetHeight() + session:GetHeight() + warn:GetHeight() + general:GetHeight() + 3 * 8

	f.RefreshWidgets = function()
		for _, w in ipairs(f.widgets) do
			w.Refresh()
			if w.needs then w:SetAlpha(db[w.needs] and 1 or 0.4) end     -- dim: its switch is off
		end
	end
	f:SetScript("OnShow", function()
		version:SetText(news.Label())
		f.RefreshWidgets()
		Safe(RefreshWindow)
	end)
	f:Hide()
	if UISpecialFrames then table.insert(UISpecialFrames, "AoEFarmWindow") end
	f.ShowPage = ShowPage
	window = f
	ShowPage("overview")
	return f
end

RefreshWindow = function()
	local f = window
	if not (f and f:IsShown()) then return end
	local chrome = HEAD_H + TABS_H + 8 + PAD
	if f.page == "loot" then
		local s = cdb.session
		local list, n, subLines = {}, 0, 1
		if s and s.coin then
			local items = s.itemValue or 0
			local repair = db.netRepair and s.repair or 0
			local elapsed = Loot.Elapsed(s)
			local hourly = 3600 / max(60, elapsed)
			f.lootCoin.value:SetText(Money(s.coin, true))
			f.lootItems.value:SetText(Money(items, true))
			f.lootTotal.value:SetText(Money(s.coin + items - repair, true))
			f.lootTotal.caption:SetText(repair > 0 and "AFTER REPAIRS" or "TOTAL")
			local parts = format("Per hour: %s gold + %s loot%s", Money(s.coin * hourly, true), Money(items * hourly, true),
				repair > 0 and (" - " .. Money(repair * hourly, true) .. " repairs") or "")
			local sum = format("= %s   (%s)", Money((s.coin + items - repair) * hourly, true), Clock(elapsed))
			subLines = Loot.Fit(f.lootSub, f.lootMeasure, parts .. " " .. sum, parts .. "\n" .. sum, INNER - 20)
			for id, count in pairs(s.items) do
				local name, link, _, _, _, _, _, _, _, icon, price = GetItemInfo(id)
				list[#list + 1] = { link = link or name or ("item " .. id), icon = icon, count = count,
					value = name and (price or 0) * count or 0 }
			end
			table.sort(list, function(a, b)
				if a.value ~= b.value then return a.value > b.value end
				return a.link < b.link
			end)
		else
			f.lootCoin.value:SetText("-"); f.lootItems.value:SetText("-"); f.lootTotal.value:SetText("-")
			f.lootTotal.caption:SetText("TOTAL")
			f.lootSub:SetText(db.enabled and "Starts with your first fight." or "AoE Farm is switched off.")
		end
		local runLine, runBroken
		if db.runGold and s and s.coin then runLine, runBroken = Loot.RunLine() end
		local runLines = Loot.Fit(f.lootRuns, f.lootMeasure, runLine or "", runBroken, INNER - 20)
		local runsAt = 86 + 18 + (subLines - 1) * 14   -- a second line of the same text is 14 further down
		f.lootRuns:ClearAllPoints()
		f.lootRuns:SetPoint("TOPLEFT", f.lootCard, "TOPLEFT", 10, -runsAt)
		local top = runsAt + (runLine and (18 + (runLines - 1) * 14) or 0) + 4     -- where the list begins: 108, or more
		local first = max(0, min(f.lootAt or 0, #list - Loot.ROWS))     -- scrolled this far
		f.lootAt = first
		for i = 1, Loot.ROWS do
			local item, row = list[first + i], f.lootRows[i]
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 10, -top - (i - 1) * 20)
			if item then
				n = i
				row.icon.tex:SetTexture(item.icon)
				row.name:SetText(item.link .. (item.count > 1 and ("  x" .. item.count) or ""))
				row.value:SetText(Money(item.value))
				row:Show()
			else
				row:Hide()
			end
		end
		f.lootMore:ClearAllPoints()
		f.lootMore:SetPoint("TOPLEFT", f.lootCard, "TOPLEFT", 10, -top - n * 20 - 2)
		if #list > Loot.ROWS then
			f.lootMore:SetText(format("%d - %d of %d kinds, most valuable first. Mouse wheel: the rest.", first + 1, first + n, #list))
		elseif n == 0 then
			f.lootMore:SetText((s and s.coin) and "No items looted yet." or "")
		else
			f.lootMore:SetText("At vendor price. Selling or banking it changes nothing.")
		end
		local cardH = top + n * 20 + 24
		f.lootCard:SetHeight(cardH)
		local past, lines = db.history and cdb.past or nil, 0       -- the sessions before this one
		for i = 1, Loot.PAST do
			local p, line = type(past) == "table" and past[i] or nil, f.pastRows[i]
			if p then
				lines = i
				local total = p.coin + p.items - (db.netRepair and p.repair or 0)
				line:SetText(format("%s   |cff8c94a3%s|r   %s   |cff8c94a3%s per hour|r", date("%d %b %H:%M", p.start),
					Clock(p.time), Money(total, true), Money(total / max(60, p.time) * 3600, true)))
			end
			line:SetShown(p ~= nil)
		end
		f.pastCard:SetShown(lines > 0)
		f.pastCard:SetHeight(30 + lines * 18 + 8)
		f:SetHeight(chrome + cardH + (lines > 0 and (8 + 30 + lines * 18 + 8) or 0))
		return
	end
	if f.page == "swap" then
		local text
		-- what the player presses: the key, or - without a key - the swap macro on their bars
		local macroOnly = swap.hasMacro and not SwapKey()
		local press = macroOnly and "your swap macro" or "your swap key"
		if DirectOff() then
			if db.stage and not StageOff() then
				text = "The game does not let an addon equip a shield in a fight. AoE Farm places the fresh one ready, SWAP SHIELD shows, and " .. press .. " or an ability macro equips it."
			else
				text = "The game does not let an addon equip a shield in a fight. When SWAP SHIELD shows, " .. press .. " puts on the next fresh shield."
				if not (SwapKey() or swap.hasMacro) then text = text .. " |cffff4026You have no swap key yet: pick one above.|r" end
				if db.brokenWorn == false then text = text .. " An ability macro does it by itself once the shield is broken." end
			end
		elseif db.diag and db.diag.combatSwap and db.diag.combatSwap.ok then
			text = "The game lets AoE Farm swap shields in a fight by itself. " .. (macroOnly and "The macros are" or "The key and the macros are") .. " only a backup."
		else
			text = "Not tried in a fight yet. AoE Farm first swaps by itself; if the game refuses that, " .. press .. " or an ability macro does it"
				.. ((SwapKey() or swap.hasMacro) and "." or " - so pick a key now.")
		end
		if macroOnly then text = text .. " You have the swap macro and no key: that is enough, a key is not needed." end
		f.fightNote:SetText(text)
		-- the switches say what they do once the game has refused something
		f.autoToggle.label:SetText(DirectOff() and "Swap automatically outside a fight, warn in one" or "Swap to the freshest shield automatically")
		f.stageToggle:SetAlpha(StageOff() and 0.4 or 1)
		f:SetHeight(chrome + (tonumber(f.swapHeight) or 340))
		return
	end
	if f.page == "settings" then
		f:SetHeight(chrome + (tonumber(f.settingsHeight) or 500))
		return
	end
	if f.page == "bags" then
		local list = {}
		for id in pairs(db.keep) do
			local name, link, _, _, _, _, _, _, _, icon = GetItemInfo(id)
			list[#list + 1] = { id = id, name = name or "", link = link or name or ("item " .. id), icon = icon }
		end
		table.sort(list, function(a, b)
			if a.name ~= b.name then return a.name < b.name end
			return a.id < b.id
		end)
		local first = max(0, min(f.keepAt or 0, #list - Loot.KEEP_ROWS))
		f.keepAt = first
		local n = 0
		for i = 1, Loot.KEEP_ROWS do
			local item, row = list[first + i], f.keepRows[i]
			row.id = item and item.id or nil
			if item then
				n = i
				row.icon.tex:SetTexture(item.icon)
				row.name:SetText(item.link)
				row:Show()
			else
				row:Hide()
			end
		end
		f.keepNote:ClearAllPoints()
		f.keepNote:SetPoint("TOPLEFT", f.keepCard, "TOPLEFT", 10, -56 - n * 20 - 2)
		if #list == 0 then
			f.keepNote:SetText("Nothing on it yet. Drop an item from your bags on the box, or click a stack under \"Cheapest in the bags\" on the Overview.")
		elseif #list > Loot.KEEP_ROWS then
			f.keepNote:SetText(format("%d - %d of %d. Mouse wheel: the rest. Click one to take it off the list.", first + 1, first + n, #list))
		else
			f.keepNote:SetText("Click one to take it off the list.")
		end
		local keepH = 56 + n * 20 + 2 + (#list == 0 and 30 or 14) + 8
		f.keepCard:SetHeight(keepH)
		local worth = 0
		for _, it in ipairs(S.junk) do worth = worth + it.value end
		f.junkNote:SetText((#S.junk > 0 and format("%d junk %s in the bags, worth %s.", #S.junk, #S.junk == 1 and "stack" or "stacks", Money(worth, true))
			or "No junk in the bags.") .. "  Never sold: bound items, the keep list.")
		f:SetHeight(chrome + (tonumber(f.bagsHeight) or 250) + keepH + 8)
		return
	end

	-- the session
	local s = cdb.session
	local sessionH = 120
	f.earned.caption:SetText("LOOTED")
	f.time.caption:SetText("TIME")
	if not db.enabled then
		f.rate.value:SetText("off"); f.earned.value:SetText("-"); f.time.value:SetText("-")
		f.rate.value:SetTextColor(1, 0.25, 0.15)
		f.sub:SetText("AoE Farm is switched off: nothing is shown, swapped, marked or counted.")
	else
		f.rate.value:SetTextColor(1, 1, 1)
		local line = format("%d bag slots free   -   bags worth %s at a vendor", S.free, Money(S.bagValue, true))
		local above                                  -- the first of the two lines
		if s and s.base and s.now then
			local elapsed = Loot.Elapsed(s)
			if db.netRepair and (s.repair or 0) > 0 then f.earned.caption:SetText("AFTER REPAIRS") end
			if db.pauseAFK and s.afk then f.time.caption:SetText("TIME - PAUSED, AFK") end
			f.rate.value:SetText(Money(Rate() or 0, true))
			local recent = RecentRate()
			if recent then above = "Last 10 min: " .. Money(recent, true) .. " per hour" end
			f.earned.value:SetText(Money(s.now - s.base, true))
			f.time.value:SetText(Clock(elapsed))
			local level = Plain(UnitLevel("player"))
			local cap = GetMaxPlayerLevel and Plain(GetMaxPlayerLevel())
			if (s.xp or 0) > 0 and not (level and cap and level >= cap) then
				above = (above and (above .. "   -   ") or "") .. format("%dk XP per hour", floor(s.xp / max(60, elapsed) * 3.6))
			end
		else
			f.rate.value:SetText("-"); f.earned.value:SetText("-"); f.time.value:SetText("-")
			above = "Starts with your first fight."
		end
		if db.countRuns then                         -- a third line: the dungeon runs of the hour
			local text, full = Loot.RunsText()
			line = line .. "\n" .. (full and ("|cffff4026" .. text .. "|r") or text)
			sessionH = 138
		end
		f.sub:SetText(above and (above .. "\n" .. line) or line)
	end
	f.sessionCard:SetHeight(sessionH)

	-- the shields: the worn one first, then the bags, freshest first
	local w = S.worn
	local n = 0
	local function Row(link, icon, cur, maxv, worn)
		n = n + 1
		local row = f.shieldRows[n]
		row.icon.tex:SetTexture(icon or ICON)
		row.name:SetText(link or "?")
		row.tag:SetText(worn and "ON" or "")
		local r, g, b = Level(cur, maxv)
		row.bar:SetMinMaxValues(0, maxv > 0 and maxv or 1)
		row.bar:SetValue(cur)
		row.bar:SetStatusBarColor(r, g, b)
		row.value:SetText(format("%d / %d", cur, maxv))
		row.value:SetTextColor(r, g, b)
		row:Show()
	end
	if w.isShield and w.cur then Row(w.link, w.icon, w.cur, w.max or 0, true) end
	for _, sp in ipairs(S.spares) do
		if n >= MAX_SHIELD_ROWS then break end
		Row(sp.link, sp.icon, sp.cur, sp.max, false)
	end
	for i = n + 1, MAX_SHIELD_ROWS do f.shieldRows[i]:Hide() end
	local note
	if n == 0 then
		note = "No shield equipped and none in the bags."
	elseif DirectOff() then
		local key = SwapKey()
		local press = key and ("|cffffffff" .. key .. "|r") or (swap.hasMacro and "your swap macro") or "your swap key (|cffff4026pick one under Shield swap|r)"
		if db.stage and not StageOff() then
			note = "In a fight the fresh shield is placed ready and " .. press .. " puts it on."
		else
			note = "In a fight " .. press .. " puts the next shield on."
		end
	elseif db.diag and db.diag.combatSwap and db.diag.combatSwap.ok then
		note = "Swaps shields by itself, in a fight as well."
	elseif not db.autoSwap then
		note = "Automatic swap is off: SWAP SHIELD shows when it is time." .. ((SwapKey() or swap.hasMacro) and "" or "  |cffff4026Pick a swap key under Shield swap|r.")
	else
		note = "Swaps shields by itself." .. ((SwapKey() or swap.hasMacro) and "" or "  For the middle of a fight, |cffff4026pick a swap key under Shield swap|r.")
	end
	local cost = PullWear()
	if n > 0 and cost > 0 then note = format("A fight costs a shield up to %d durability.  ", cost) .. note end
	local more = #S.spares + ((w.isShield and w.cur) and 1 or 0) - n
	if more > 0 then note = format("... and %d more in the bags.  ", more) .. note end
	f.shieldNote:ClearAllPoints()
	f.shieldNote:SetPoint("TOPLEFT", f.shieldCard, "TOPLEFT", 10, -28 - n * 24 - 4)
	f.shieldNote:SetText(note)
	local noteH = f.shieldNote:GetStringHeight()   -- two lines as a rule, three when all is said
	noteH = (type(noteH) == "number" and noteH > 32) and math.ceil(noteH) or 32
	local shieldH = 28 + n * 24 + 4 + noteH + 6
	f.shieldCard:SetHeight(shieldH)

	-- the cheapest stacks
	local m = 0
	for i, item in ipairs(S.cheap) do
		if i > MAX_CHEAP_ROWS then break end
		m = i
		local row = f.cheapRows[i]
		row.id, row.bag, row.slot, row.count = item.id, item.bag, item.slot, item.count
		local canX = (db.enabled and db.destroyX) and true or false
		local asks = canX and MARK.RowAsks(row)
		row.icon.tex:SetTexture(item.icon)
		row.name:SetWidth(asks and 190 or (canX and 250 or 270))
		row.name:SetText((item.link or "?") .. (item.count > 1 and ("  x" .. item.count) or ""))
		row.value:ClearAllPoints()
		row.value:SetPoint("RIGHT", canX and -20 or 0, 0)
		row.value:SetText(asks and "|cffff4026destroy? click x again|r" or Money(item.value))
		row.x:SetShown(canX)
		if asks then row.x.back:SetColorTexture(1, 0.12, 0.08, 1) else row.x.back:SetColorTexture(0.5, 0.07, 0.05, 0.92) end
		row:Show()
	end
	for i = m + 1, MAX_CHEAP_ROWS do f.cheapRows[i]:Hide() end
	f.cheapNone:SetShown(m == 0)
	local cheapH = 28 + max(1, m) * 20 + 8
	f.cheapCard:SetHeight(cheapH)

	f:SetHeight(chrome + sessionH + 8 + shieldH + 8 + cheapH)
end

local function ToggleWindow()
	if not window then BuildWindow() end
	window:SetShown(not window:IsShown())
end

Loot.Window = function()           -- a click on the shield or the bag tile: the overview
	if not window then BuildWindow() end
	if window:IsShown() and window.page == "overview" then return window:Hide() end
	window:Show()
	window.ShowPage("overview")
end

Loot.Open = function()             -- a click on the gold tile: the loot page
	if not window then BuildWindow() end
	if window:IsShown() and window.page == "loot" then return window:Hide() end
	window:Show()
	window.ShowPage("loot")
end

Loot.Bags = function()             -- /aoe keep: the page with the keep list
	if not window then BuildWindow() end
	window:Show()
	window.ShowPage("bags")
end

-- Move mode: the window steps aside, the tiles get a handle to drag and a Done button.
local reopenAfterMove
SetMoveMode = function(on)
	db.locked = not on
	if on then
		reopenAfterMove = window and window:IsShown() or false
		if window then window:Hide() end
		Print("drag the tiles, the warning line and the reset button where you want them, then click Done.")
	elseif reopenAfterMove then
		reopenAfterMove = false
		window:Show()
	end
	Render()
end

-- The minimap button (through the libraries other addons bring along; without them, no button).
local function SetupMinimap()
	local broker = LibStub and LibStub("LibDataBroker-1.1", true)
	local icons = broker and LibStub("LibDBIcon-1.0", true)
	if not icons then return end
	if type(db.minimap) ~= "table" then db.minimap = {} end
	db.minimap.hide = not db.minimapButton or nil
	local object = broker:NewDataObject(ADDON, {
		type = "launcher",
		text = "AoE Farm",
		icon = ICON,
		OnClick = function(_, button)
			if button == "RightButton" then AoEFarm_Toggle() else ToggleWindow() end
		end,
		OnTooltipShow = function(tooltip)
			tooltip:AddLine("AoE Farm " .. VERSION)
			tooltip:AddLine("Left-click: the window", 1, 1, 1)
			tooltip:AddLine("Right-click: the whole addon on or off", 1, 1, 1)
		end,
	})
	if object then
		icons:Register(ADDON, object, db.minimap)
		minimapIcons = icons
	end
end

-- ---------------------------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------------------------

local scanQueued
local FullScan

-- The whole addon on or off: /aoe on, /aoe off, the first box in the window, or a key.
local function SetEnabled(on, quiet)
	db.enabled = on and true or false
	if not quiet then
		Print(db.enabled and "on." or "off - /aoe on brings it back.")
	end
	swap.tries, swap.force = 0, nil
	FullScan()
	if window then window.RefreshWidgets() end
end
SetEnabledFromBox = function() SetEnabled(db.enabled) end
function AoEFarm_Toggle()
	if db then Safe(SetEnabled, not db.enabled) end
end

FullScan = function()
	scanQueued = false
	local bagsOK = ScanBags()
	local wornOK = ScanWorn()
	S.complete = bagsOK and wornOK
	UpdateSession()
	UpdateKeyList()
	if swap.announce then Announce() end
	CheckShield()
	Render()
	RefreshWindow()
	MarkSoon()
end

local function ScanSoon()
	if scanQueued or not db then return end
	scanQueued = true
	C_Timer.After(0.15, function() Safe(FullScan) end)
end

local function Tick()
	if not db then return end
	if cdb.session then cdb.session.seen = time() end
	Loot.StillOpen()
	Loot.Afk()
	if Loot.open.MERCHANT_SHOW then Loot.Repair() end
	Sample()
	CheckShield()
	TrackDungeon()
	if resetButton:IsShown() and db.locked and (GetTime() > reset.till or not (db.enabled and db.showReset)) then HideReset() end
	if root:IsShown() then
		RenderGold()
		ShowAlert()
	end
	RefreshWindow()
end

local events = {}

events.CHAT_MSG_ADDON = function(prefix, text, channel) news.Heard(prefix, text, channel) end
events.GROUP_ROSTER_UPDATE = function()     -- someone joined: they may have another version
	local size = GetNumGroupMembers and Plain(GetNumGroupMembers()) or 0
	if size > news.size then news.Broadcast() end
	news.size = size
end

function events.PLAYER_LOGIN()
	AoEFarmDB = AoEFarmDB or {}
	AoEFarmCharDB = AoEFarmCharDB or {}
	db, cdb = AoEFarmDB, AoEFarmCharDB
	for k, v in pairs(DEFAULTS) do
		if db[k] == nil then db[k] = v end
	end
	if (tonumber(db.v) or 1) < 2 then      -- the earlier change between fights used to be on from the start
		db.freshBetween = false
	end
	if (tonumber(db.v) or 1) < 3 then      -- so did the clock that stands while AFK: waiting is part of the hour
		db.pauseAFK = false
	end
	if (tonumber(db.v) or 1) < 4 then      -- the reset button used to hang on the tiles, left of them:
		if (tonumber(db.rx) or 0) ~= 0 or (tonumber(db.ry) or 0) ~= 0 then   -- one that was dragged stays where it was put
			db.bx = (db.x or 0) + reset.x + (tonumber(db.rx) or 0)
			db.by = (db.y or 0) + TILE_Y + (tonumber(db.ry) or 0)
		end
		db.rx, db.ry = nil, nil
	end
	db.v = 4
	if type(db.keep) ~= "table" then db.keep = {} end
	if type(INSTANCE_RESET_SUCCESS) == "string" then      -- "%s has been reset.", as a pattern
		Loot.resetText = "^" .. INSTANCE_RESET_SUCCESS:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%d%%%$s", ".+"):gsub("%%s", ".+") .. "$"
	end
	local d = Diag()
	if d.version ~= VERSION then d.errors = nil end        -- those were another version's
	d.version = VERSION
	local build = GetBuildInfo and table.concat({ GetBuildInfo() }, " ", 1, 2) or nil
	swap.Retest(d.build, build)
	d.build = build
	local old = cdb.session
	if old and (not old.coin or time() - (old.seen or 0) > SESSION_GAP) then    -- over: it ended when it was last seen
		if old.coin then Loot.Past(old, max(0, ((db.pauseAFK and old.afk) or old.seen or old.start) - old.start - (old.away or 0))) end
		cdb.session = nil
	end
	if cdb.session then                     -- the time logged out is no time farmed
		local s = cdb.session
		if db.pauseAFK then Loot.Skip(s, time() - (s.afk or s.seen or time())) end
		s.afk = nil
	end
	Loot.quietUntil = GetTime() + 5         -- the first looks after logging in are no loot
	Loot.Coins()
	inCombat = InCombatLockdown() and true or false
	attacking = IsCurrentSpell and IsCurrentSpell(6603) and true or false   -- auto-attack, after a reload
	attackStopped = GetTime()
	FindAbilityMacros()
	PlaceRoot()
	alert.Place()
	resetButton.Place()
	reset.loginAt = GetTime()
	HookBags()
	pcall(SetupMinimap)
	TrackXP()
	news.Login()
	C_Timer.NewTicker(0.5, function() Safe(Tick) end)   -- first, so an error in the first look does not stop it
	Safe(FullScan)
	if not db.greeted then
		db.greeted = true
		Print("type /aoe for the window and the settings.")
	end
	C_Timer.After(8, function()             -- once the key bindings are certainly there
		local known = db.diag and db.diag.combatSwap and db.diag.combatSwap.ok
		if db.enabled and S.worn.isShield and not SwapKey() and not hasAbilityMacro and not swap.hasMacro and not known then
			Print("no swap key yet - pick one in /aoe > Shield swap. It is what puts the fresh shield on if the game refuses the automatic swap in the middle of a fight.")
		end
	end)
end

events.BAG_UPDATE_DELAYED = ScanSoon
events.GET_ITEM_INFO_RECEIVED = function() if not S.complete then ScanSoon() end end
events.PLAYER_MONEY = function() Loot.Coins(); Loot.Repair(); ScanSoon() end
events.CHAT_MSG_SYSTEM = function(text)     -- "<dungeon> has been reset.": the next entry is a new run
	if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or not Loot.resetText then return end
	local fine, hit = pcall(string.find, text, Loot.resetText)
	if fine and hit then Loot.WasReset() end
end
-- A window that is open keeps the ledger shut, so it must never stay noted as open by mistake.
-- The mailbox and the bank do not say that they were closed on every client (MAIL_CLOSED and
-- BANKFRAME_CLOSED stay away on newer ones). So there are three more ways out: the game's word
-- that an interaction ended, asking it with every tick whether the mailbox or the bank is still
-- in use, and a loading screen, which none of these windows survives.
Loot.KINDS = { MERCHANT_SHOW = { "Merchant" }, MAIL_SHOW = { "MailInfo" }, AUCTION_HOUSE_SHOW = { "Auctioneer" },
	BANKFRAME_OPENED = { "Banker", "CharacterBanker", "AccountBanker" } }

function Loot.Closed(show, how)     -- that window is shut: what comes in counts again, after a moment
	if how and not Loot.open[show] then return end
	local n = Note("windows")           -- which word closed it, counted: to be read later
	how = how or "closed"
	n[show .. " " .. how] = (n[show .. " " .. how] or 0) + 1
	Loot.open[show] = nil
	if show == "MERCHANT_SHOW" then Loot.bill = nil end
	Loot.quietUntil = max(Loot.quietUntil, GetTime() + 2)
	ScanSoon()
end

function Loot.StillOpen()           -- with every tick: are the mailbox and the bank still in use?
	local at = C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType
	local kinds = Enum and Enum.PlayerInteractionType
	if not (at and kinds) then return end
	for _, show in ipairs({ "MAIL_SHOW", "BANKFRAME_OPENED" }) do
		local since = Loot.open[show]
		if since and GetTime() - since >= 1 then
			local asked, still = false, false
			for _, name in ipairs(Loot.KINDS[show]) do
				if kinds[name] then
					local fine, answer = pcall(at, kinds[name])
					if fine and not (issecretvalue and issecretvalue(answer)) then
						asked = true
						if answer then still = true end
					else
						still = true            -- no answer is no reason to open the ledger
					end
				end
			end
			if asked and not still then Loot.Closed(show, "asked") end
		end
	end
end

events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind)
	local kinds = Enum and Enum.PlayerInteractionType
	if not kinds or kind == nil or (issecretvalue and issecretvalue(kind)) then return end
	for show, names in pairs(Loot.KINDS) do
		for _, name in ipairs(names) do
			if kinds[name] == kind then Loot.Closed(show, "hidden") end
		end
	end
end

do
	for show, closed in pairs({ MERCHANT_SHOW = "MERCHANT_CLOSED", MAIL_SHOW = "MAIL_CLOSED", BANKFRAME_OPENED = "BANKFRAME_CLOSED",
		TRADE_SHOW = "TRADE_CLOSED", AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED" }) do
		events[show] = function()
			FullScan()                          -- what was looted up to now still counts
			Loot.open[show] = GetTime()         -- since when
			if show == "MERCHANT_SHOW" then
				Loot.bill = nil
				Loot.Repair()                   -- the repair bill as it stands
				CheckShield()                   -- in a fight: nothing may lie ready for a key press here
				Loot.mendLater = nil
				if db.enabled and db.sellJunk then Loot.SellJunk(true) end
				Loot.Mend()
			end
		end
		events[closed] = function() Loot.Closed(show) end
	end
end
events.PLAYER_ENTERING_WORLD = function()
	for show in pairs(Loot.open) do Loot.Closed(show, "loading screen") end
	Loot.quietUntil = max(Loot.quietUntil, GetTime() + 5)   -- bags that fill in after a loading screen are no loot
	TrackDungeon()
end
events.PLAYER_XP_UPDATE = TrackXP
events.PLAYER_LEVEL_UP = TrackXP
events.UPDATE_BINDINGS = function() Render(); RefreshWindow() end
events.UPDATE_MACROS = function() FindAbilityMacros() end
events.BAG_UPDATE = function(bag) if launch and bag == launch.bag then LaunchWatch() end end
events.ITEM_LOCK_CHANGED = function() LaunchWatch() end

function events.UPDATE_INVENTORY_DURABILITY()
	Loot.Repair()
	ScanWorn()
	TrackWear()
	if not inCombat then ScanSoon() end   -- a repair changes the shields in the bags as well
	CheckShield()
	Render()
end

function events.PLAYER_EQUIPMENT_CHANGED(slot)
	if slot == OFFHAND then
		wearFrom = nil                      -- another shield: its durability is no wear of the last one
		ScanWorn()
		TrackWear()
		OnShieldChanged()
		LaunchWatch()
	end
	ScanSoon()
end

function events.PLAYER_REGEN_DISABLED()
	inCombat = true
	attackStopped = GetTime()
	fightWear = 0
	stage.tries = 0
	if window and window.StopKeyPick then window.StopKeyPick() end
	-- The last look before the fight: the secure buttons can still be written during this event.
	ScanBags()
	ScanWorn()
	UpdateKeyList()
	TrackWear()
	if db.enabled and not SessionActive() then StartSession() end
	Render()
end

function events.PLAYER_REGEN_ENABLED()
	inCombat = false
	swap.tries = 0
	FightOver()
	if keyListDirty or swap.dirty then
		swap.dirty = nil
		UpdateKeyList()
	end
	ScanSoon()
end

function events.PLAYER_ENTER_COMBAT()
	attacking = true
end

function events.PLAYER_LEAVE_COMBAT()
	attacking = false
	attackStopped = GetTime()
end

local function OnBlocked(addon, func)
	if addon ~= ADDON then return end
	local d, now = Diag(), GetTime()
	func = tostring(func)
	if MARK.tried and now - MARK.tried <= 2 then                      -- from the click on the x just now: only noted
		Note("destroy").blocked = func
		return
	end
	swap.Refused("addon action blocked: " .. func)
	if now - stage.last <= 1.5 and stage.last >= swap.last then       -- from laying a shield ready
		Note("stage").blocked = func
		StageFailed("blocked: " .. func)
	elseif now - swap.last <= 1.5 then                                -- from putting a shield on
		Note("combatSwap").blocked = func
		DirectFailed("blocked: " .. func)
	else                                                              -- from something else: only noted
		d.blocked = d.blocked or {}
		if #d.blocked < 10 then d.blocked[#d.blocked + 1] = func end
		return
	end
	CheckShield()
	Render()
end
events.ADDON_ACTION_BLOCKED = OnBlocked
events.ADDON_ACTION_FORBIDDEN = OnBlocked
events.MACRO_ACTION_BLOCKED = function(func) swap.Refused("macro action blocked: " .. tostring(func)) end
events.MACRO_ACTION_FORBIDDEN = function(func) swap.Refused("macro action forbidden: " .. tostring(func)) end
events.UI_ERROR_MESSAGE = function(_, message)
	if MARK.tried and GetTime() - MARK.tried <= 2 and type(message) == "string" and not (issecretvalue and issecretvalue(message)) then
		Note("destroy").err = message                   -- what the game said to the click on the x
	end
	swap.Refused(message)
end

function events.PLAYER_LOGOUT()
	if cdb and cdb.session then cdb.session.seen = time() end
end

local driver = CreateFrame("Frame")
do
	for name in pairs(events) do
		pcall(driver.RegisterEvent, driver, name)
	end
end
driver:SetScript("OnEvent", function(_, event, ...)
	if db or event == "PLAYER_LOGIN" then Safe(events[event], ...) end
end)

-- ---------------------------------------------------------------------------------------------
-- Commands and the key binding's name
-- ---------------------------------------------------------------------------------------------

BINDING_HEADER_AOEFARM = "AoE Farm"
BINDING_NAME_AOEFARM_TOGGLE = "AoE Farm on/off"
_G["BINDING_NAME_" .. BINDING] = "Put on the freshest shield"

SLASH_AOEFARM1, SLASH_AOEFARM2 = "/aoe", "/aoefarm"
SlashCmdList.AOEFARM = function(msg)
	if not db then return end
	local raw = (msg or ""):match("^%s*(.-)%s*$")
	msg = raw:lower()
	if msg == "" then
		ToggleWindow()
	elseif msg == "on" or msg == "off" then
		Safe(SetEnabled, msg == "on")
	elseif msg == "toggle" then
		AoEFarm_Toggle()
	elseif msg == "swap" then
		Safe(SwapNow)
	elseif msg == "reset" then
		Safe(ResetDungeon)
	elseif msg == "new" then
		Loot.New()
		Render()
		RefreshWindow()
	elseif msg == "auto" then
		db.autoSwap = not db.autoSwap
		Print("automatic shield swap " .. (db.autoSwap and "on." or "off."))
		Safe(function() CheckShield(); Render() end)
		if window then window.RefreshWidgets() end
	elseif msg:find("^macro") then
		local spell = raw:sub(6):match("^%s*(.-)%s*$")
		if spell == "" then Safe(MakeSwapMacro) else Safe(MakeAbilityMacro, spell) end
	elseif msg == "sell" then
		Safe(Loot.SellJunk)
	elseif msg:find("^keep") then
		local what = raw:sub(5):match("^%s*(.-)%s*$")
		local id = tonumber(what:match("item:(%d+)")) or (what ~= "" and GetItemInfoInstant(what)) or nil
		if id then
			Safe(Loot.Keep, id, not db.keep[id])
		else
			if what ~= "" then Print("no item of that name: shift-click it from your bags into the chat line behind /aoe keep.") end
			Safe(Loot.Bags)
		end
	elseif msg == "move" then
		Safe(SetMoveMode, db.locked)
	elseif msg == "update" then
		Safe(news.Show)
	else
		for _, line in ipairs({
			"/aoe - the window with the settings",
			"/aoe on, /aoe off, /aoe toggle - the whole addon",
			"/aoe swap - put on the freshest shield now",
			"/aoe auto - automatic swap on/off",
			"/aoe macro - a swap button for the action bar",
			"/aoe macro Consecration - that ability, and the swap with the same press",
			"/aoe new - end the session; the next fight starts a new one",
			"/aoe reset - reset the dungeon",
			"/aoe sell - at a merchant: sell the grey items (or up to the quality chosen on the Bags tab)",
			"/aoe keep - the keep list; /aoe keep [item] puts an item on it or takes it off",
			"/aoe move - drag the tiles, the warning line and the reset button",
			"/aoe update - where to get the newest version: the links, to copy",
		}) do Print(line) end
	end
end

-- For the tests.
AoEFarm = { S = S, swap = swap, stage = stage, Wanted = Wanted, Staged = Staged, Launch = function() return launch end,
	Money = Money, Rate = Rate, RecentRate = RecentRate, PullWear = PullWear, AlertText = AlertText, BindSwapKey = BindSwapKey,
	MakeSwapMacro = MakeSwapMacro, MakeAbilityMacro = MakeAbilityMacro, ResetButton = resetButton, ResetState = reset, AlertBox = alert.box, LootLines = Loot.Lines, Loot = Loot, MARK = MARK, GoldText = function() return goldTile.text:GetText(), goldTile.corner:GetText() end }
