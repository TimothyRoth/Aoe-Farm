-- Behaviour tests against a fake of the WoW API. Run with: python3 tests/run.py
-- The fake models bags, worn items, durability, money, combat and the secure swap button -
-- enough to drive the addon through whole situations and look at what it did.

local unpack = unpack or table.unpack
local loadstring = loadstring or load
local failed, passed = 0, 0
local function ok(cond, name)
	if cond then passed = passed + 1; print("ok   " .. name)
	else failed = failed + 1; print("FAIL " .. name) end
end
local function eq(a, b, name)
	ok(a == b, name .. (a == b and "" or ("  (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")")))
end

-- ---- the world -----------------------------------------------------------------------------
local ITEMS = {   -- id -> name, equipLoc, classID, price, bindType, quality (1 unless given)
	[100] = { "Crest of Retribution", "INVTYPE_SHIELD", 4, 30000, 1 },
	[101] = { "Barrier Shield", "INVTYPE_SHIELD", 4, 25000, 1 },
	[102] = { "Unbound Shield", "INVTYPE_SHIELD", 4, 20000, 2 },
	[103] = { "Dented Buckler", "INVTYPE_SHIELD", 4, 100, 0 },
	[200] = { "Linen Cloth", "", 7, 13, 0 },
	[201] = { "Broken Fang", "", 15, 80, 0, 0 },
	[208] = { "Cracked Bone", "", 15, 50, 0, 0 },
	[202] = { "Healing Potion", "", 0, 5, 0 },
	[203] = { "Quest Thing", "", 12, 0, 0 },
	[204] = { "Green Sword", "INVTYPE_WEAPON", 2, 9000, 2, 2 },
	[209] = { "Plain Dagger", "INVTYPE_WEAPON", 2, 300, 0 },
	[210] = { "Blue Ring", "INVTYPE_FINGER", 4, 5000, 2, 3 },
	[211] = { "Purple Blade", "INVTYPE_WEAPON", 2, 90000, 2, 4 },
	[6948] = { "Hearthstone", "", 15, 0, 0 },
	[205] = { "My Ret Mace", "INVTYPE_2HWEAPON", 2, 40, 1 },
	[206] = { "Runecloth", "", 7, 400, 0 },
	[207] = { "Odd Trinket Shard", "", 15, 0, 0 },
	[300] = { "Hammer", "INVTYPE_WEAPON", 2, 5000, 1 },
}
local W
local function Reset()
	W = {
		now = 1000, clock = 500000, money = 100000, combat = false, dead = false,
		bags = { [0] = { size = 8, items = {} }, [1] = { size = 6, items = {} } },
		worn = { [16] = { id = 300, cur = 90, max = 90 }, [17] = { id = 100, cur = 50, max = 100 } },
		cursor = nil, timers = {}, chat = {}, cached = {},
		brokenCounts = true, wornUnknown = false, blockUse = false, blockEquipLine = false, blockItem = false, outside = 0,
		blockPickup = false, blockEquip = false, equipDoesNothing = false, moveDoesNothing = false, uncached = {},
		used = {}, macros = {}, bound = {}, stunned = false, sounds = 0,
		inside = false, resets = 0, grouped = false, leader = false,
		merchant = false, afk = false, repairCost = 0, sold = {}, map = 189,
		deleted = {}, noDelete = false, focus = nil, popup = nil, noRepair = false, repaired = 0,
	}
end
Reset()
local function Put(bag, slot, id, count, extra)
	local it = { id = id, count = count or 1, bound = false }
	for k, v in pairs(extra or {}) do it[k] = v end
	W.bags[bag].items[slot] = it
end
local function Link(id) return "[" .. ITEMS[id][1] .. "]#" .. id end
local function IdOf(link) return type(link) == "number" and link or tonumber(link:match("#(%d+)$") or link:match("item:(%d+)")) end

-- ---- widgets -------------------------------------------------------------------------------
local frames, byName = {}, {}
local Widget = {}
local ABSENT = { GetBagID = true, GetSlotAndBagID = true, icon = true, Icon = true, bagID = true }   -- what only some buttons have
Widget.__index = function(t, k)
	local m = Widget[k]
	if m then return m end
	if ABSENT[k] then return nil end
	return function() end      -- any other widget call does nothing
end
local function NewWidget(kind, name, parent)
	local w = setmetatable({ kind = kind, shown = true, parent = parent or false, kids = {}, attr = {}, scripts = {}, events = {}, id = 0 }, Widget)
	if parent and parent.kids then parent.kids[#parent.kids + 1] = w end
	if name then _G[name] = w; byName[name] = w end
	frames[#frames + 1] = w
	return w
end
function Widget:CreateTexture() return NewWidget("Texture", nil, nil) end
function Widget:CreateFontString() return NewWidget("FontString", nil, nil) end
function Widget:CreateAnimationGroup() return NewWidget("AnimationGroup", nil, nil) end
function Widget:CreateAnimation() return NewWidget("Animation", nil, nil) end
function Widget:SetHeight(h) self.height = h end
function Widget:SetWidth(w) self.width = w end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:SetScale(s) self.scale = s end
function Widget:GetHeight() return self.height or 0 end
function Widget:SetSize(w, h) self.width, self.height = w, h end
function Widget:Show()
	local was = self.shown
	self.shown = true
	if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide() self.shown = false end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
	local f = self
	while f do
		if not f.shown then return false end
		f = f.parent
	end
	return true
end
function Widget:GetParent() return self.parent or nil end
function Widget:SetParent(p) self.parent = p or false end
function Widget:GetChildren() return unpack(self.kids) end
function Widget:GetFrameLevel() return 1 end
function Widget:SetID(id) self.id = id end
function Widget:GetID() return self.id end
function Widget:IsObjectType(t) return self.kind == t end
function Widget:SetText(t) self.text = t end
function Widget:SetTextColor(r, g, b) self.color = { r, g, b } end
function Widget:GetText() return self.text end
function Widget:GetStringHeight() return 200 end
function Widget:GetStringWidth() return #(self.text or "") * (W.wide or 5) end   -- a font of W.wide units per letter
function Widget:GetCenter() return 100, 100 end
function Widget:SetAttribute(k, v)
	if self.secure and W.combat and not self.inSnippet then error("SetAttribute in combat on a secure frame") end
	self.attr[k] = v
end
function Widget:GetAttribute(k) return self.attr[k] end
function Widget:SetScript(k, fn) self.scripts[k] = fn end
function Widget:HookScript(k, fn) self.scripts["hook" .. k] = fn end
function Widget:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Widget:SetPoint(...) self.point = { ... } end

UIParent = NewWidget("Frame", "UIParent")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) W.chat[#W.chat + 1] = m end }
function CreateFrame(kind, name, parent, template)
	local w = NewWidget(kind, name, parent)
	if template and template:find("Secure") then w.secure = true end
	return w
end
function SecureHandlerWrapScript(frame, script, header, pre)
	frame.snippet = assert(loadstring("local self, button, down = ...\n" .. pre))
end
function PlayerInCombat() return W.combat end
function GetItemSubClassInfo(class, sub) return (class == 4 and sub == 6) and "Shields" or "Other" end
function SecureCmdOptionParse(text)  -- "[worn:Shields] 1" and "[noworn:Shields] 1", as the game answers them
	local no, kind, rest = text:match("^%[(n?o?)worn:([^%]]+)%]%s*(.*)$")
	assert(kind, "a macro condition the fake does not know: " .. text)
	local it = W.worn[17]
	local worn = kind == "Shields" and it ~= nil and it.max ~= nil and (it.cur > 0 or W.brokenCounts)
	if W.wornUnknown then worn = false end          -- a client that does not know the word
	if (no == "no") ~= (worn and true or false) then return rest end
	return nil
end
function GetItemSpell(id) return id == 202 and "Drink" or nil end
local HOOKS = {}                       -- post-hooks on the game's own functions, by name
function hooksecurefunc(what, fn) if type(what) == "string" then HOOKS[what] = fn end end
function StaticPopup_Show() end        -- the game's question windows: only the one that is open matters here
function StaticPopup_FindVisible(which) return W.popup and W.popup.which == which and W.popup or nil end
DELETE_ITEM_CONFIRM_STRING = "DELETE"
function GetMouseFoci() return { W.focus } end
UISpecialFrames = {}
SlashCmdList = {}
STANDARD_TEXT_FONT = "font"

local function Fire(event, ...)
	for _, f in ipairs(frames) do
		if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
	end
end
local function Advance(seconds)        -- run the timers that fall due
	local target = W.now + seconds
	while true do
		local best
		for i, t in ipairs(W.timers) do
			if t.at <= target and (not best or t.at < W.timers[best].at) then best = i end
		end
		if not best then break end
		local t = W.timers[best]
		W.now = t.at
		if t.every then t.at = t.at + t.every else table.remove(W.timers, best) end
		t.fn()
	end
	W.clock = W.clock + (target - W.now)
	W.now = target
end
C_Timer = {
	After = function(d, fn) W.timers[#W.timers + 1] = { at = W.now + d, fn = fn } end,
	NewTicker = function(d, fn) W.timers[#W.timers + 1] = { at = W.now + d, fn = fn, every = d } end,
}
function GetTime() return W.now end
function time() return math.floor(W.clock + (W.now - 1000)) end
function date() return "date" end
function debugstack() return "" end

-- ---- game API ------------------------------------------------------------------------------
function GetItemInfoInstant(id)
	id = IdOf(id)
	local it = id and ITEMS[id]
	if not it then return nil end
	return id, "type", "sub", it[2], 1, it[3], 0
end
function GetItemInfo(link)
	local id = IdOf(link)
	if W.uncached[id] then return nil end
	local it = ITEMS[id]
	return it[1], Link(id), 1, 1, 1, "type", "sub", 20, it[2], 1, it[4], it[3], 0, it[5]
end
C_Container = {
	GetContainerNumSlots = function(bag) return W.bags[bag] and W.bags[bag].size or 0 end,
	GetContainerNumFreeSlots = function(bag)
		local b, n = W.bags[bag], 0
		for s = 1, b.size do if not b.items[s] then n = n + 1 end end
		return n, 0
	end,
	GetContainerItemInfo = function(bag, slot)
		local it = W.bags[bag] and W.bags[bag].items[slot]
		if not it then return nil end
		return { itemID = it.id, stackCount = it.count, hyperlink = Link(it.id), isBound = it.bound, iconFileID = 134400,
			isLocked = it.locked, hasNoValue = ITEMS[it.id][4] == 0, quality = ITEMS[it.id][6] or 1 }
	end,
	UseContainerItem = function(bag, slot)  -- with a merchant window open: sold
		local it = W.bags[bag] and W.bags[bag].items[slot]
		if not it then return end
		if not W.merchant then W.used[#W.used + 1] = it.id; return end
		W.bags[bag].items[slot] = nil
		W.sold[#W.sold + 1] = it.id
		W.money = W.money + ITEMS[it.id][4] * it.count
		Fire("PLAYER_MONEY"); Fire("BAG_UPDATE", bag); Fire("BAG_UPDATE_DELAYED")
	end,
	GetContainerItemDurability = function(bag, slot)
		local it = W.bags[bag].items[slot]
		if it and it.max then return it.cur, it.max end
	end,
	PickupContainerItem = function(bag, slot)
		W.pickups = (W.pickups or 0) + 1
		if W.blockPickup and W.combat then
			Fire("ADDON_ACTION_BLOCKED", "AoEFarm", "C_Container.PickupContainerItem()")
			return
		end
		local items = W.bags[bag].items
		if W.cursor then                    -- put down: the two slots change places
			if W.moveDoesNothing and W.combat then return end
			local c = W.cursor
			W.cursor = nil
			local from = W.bags[c.bag].items
			from[c.slot], items[slot] = items[slot], from[c.slot]
			W.moves = (W.moves or 0) + 1
			Fire("BAG_UPDATE", bag)
			Fire("BAG_UPDATE_DELAYED")
		elseif items[slot] then
			W.cursor = { bag = bag, slot = slot }
		end
	end,
}
local function DoEquip(bag, slot)       -- the shield at bag/slot changes place with the worn one
	local it = W.bags[bag].items[slot]
	local old = W.worn[17]
	W.worn[17] = { id = it.id, cur = it.cur, max = it.max }
	W.bags[bag].items[slot] = { id = old.id, count = 1, bound = true, cur = old.cur, max = old.max }
	Fire("PLAYER_EQUIPMENT_CHANGED", 17, false)
	Fire("BAG_UPDATE_DELAYED")
end
function EquipCursorItem(slot)
	if not W.cursor or W.equipDoesNothing then return end
	if W.blockEquip and W.combat then
		Fire("ADDON_ACTION_BLOCKED", "AoEFarm", "EquipCursorItem()")
		return
	end
	local c = W.cursor
	W.cursor = nil
	DoEquip(c.bag, c.slot)
end
function ClearCursor() W.cursor = nil end
function DeleteCursorItem()            -- what is in the hand is destroyed - unless this game refuses
	if not W.cursor or W.noDelete then return end
	local c = W.cursor
	W.cursor = nil
	W.deleted[#W.deleted + 1] = W.bags[c.bag].items[c.slot].id
	W.bags[c.bag].items[c.slot] = nil
	Fire("BAG_UPDATE", c.bag); Fire("BAG_UPDATE_DELAYED")
end
function GetCursorInfo()
	if not W.cursor then return nil end
	local it = W.bags[W.cursor.bag].items[W.cursor.slot]
	return "item", it and it.id
end
function GetRepairAllCost() return W.repairCost, W.repairCost > 0 end
function CanMerchantRepair() return W.merchant and not W.noRepair end
function RepairAllItems()
	if W.money < W.repairCost then return end
	W.money = W.money - W.repairCost
	W.repaired = (W.repaired or 0) + W.repairCost
	W.repairCost = 0
	Fire("PLAYER_MONEY"); Fire("UPDATE_INVENTORY_DURABILITY")
end
function EnumerateFrames(after)
	if not after then return frames[1] end
	for i = 1, #frames do
		if frames[i] == after then return frames[i + 1] end
	end
end
function CloseMerchant()
	if not W.merchant then return end
	W.merchant = false
	Fire("MERCHANT_CLOSED")
end
function UnitIsAFK() return W.afk end
function GetInstanceInfo() return "Scarlet Monastery", "party", 1, "", 5, 0, false, W.map end
INSTANCE_RESET_SUCCESS = "%s has been reset."
C_Map = { GetBestMapForUnit = function() return W.wing end }
function SpellIsTargeting() return false end
function IsInventoryItemLocked() return false end
function GetInventoryItemID(_, slot) return W.worn[slot] and W.worn[slot].id end
function GetInventoryItemLink(_, slot) return W.worn[slot] and Link(W.worn[slot].id) end
function GetInventoryItemTexture(_, slot) return W.worn[slot] and "icon" end
function GetInventoryItemDurability(slot)
	local it = W.worn[slot]
	if it then return it.cur, it.max end
end
function GetMoney() return W.money end
function InCombatLockdown() return W.combat end
function UnitIsDeadOrGhost() return W.dead end
function UnitXP() return 0 end
function UnitXPMax() return 1000 end
function UnitLevel() return 60 end
function GetMaxPlayerLevel() return 60 end
function GetBuildInfo() return "1.60.1", "70938" end
function GetBindingKey() return W.key end
function GetBindingAction(key) return W.bound[key] or "" end
function GetBindingName(action) return action end
function SetBinding(key, action)
	if W.key == key then W.key = nil end
	W.bound[key] = action
	if action == "CLICK AoEFarmSwapButton:LeftButton" then W.key = key end
	return true
end
function GetCurrentBindingSet() return 1 end
function SaveBindings() W.bindingsSaved = true end
function HasFullControl() return not W.stunned end
function IsInInstance() return W.inside, W.inside and "party" or "none" end
function ResetInstances() W.resets = W.resets + 1 end
function IsInGroup() return W.grouped end
function UnitIsGroupLeader() return W.leader end
function InRepairMode() return false end
function IsCurrentSpell() return false end
function PlaySound() W.sounds = W.sounds + 1 end
function GetMacroIndexByName(name)
	for i, m in ipairs(W.macros) do if m.name == name then return i end end
	return 0
end
function CreateMacro(name, icon, body) W.macros[#W.macros + 1] = { name = name, body = body }; return #W.macros end
function EditMacro(i, name, icon, body) W.macros[i] = { name = name, body = body }; return i end
function GetMacroBody(i) return W.macros[i] and W.macros[i].body end
function PickupMacro(i) W.macroPicked = i end

-- ---- helpers for the tests -----------------------------------------------------------------
local function Load()
	for i = #frames, 1, -1 do frames[i] = nil end
	UIParent = NewWidget("Frame", "UIParent")
	local chunk = assert(loadfile(ADDON_FILE))
	chunk("AoEFarm", {})
end
local function Login(saved, char)
	saved = saved or {}
	if saved.v == nil then saved.v = 4 end                             -- settings of the current kind
	if saved.stage == nil then saved.stage = false end                 -- the same
	if saved.swapPct == nil then saved.swapPct = 3 end                 -- 3 of 100 points
	if saved.wayV == nil then saved.wayV = 2 end                       -- ways of the current numbering
	if saved.keyWay == nil then saved.keyWay = 2 end                   -- most tests look at the macro text ("/use")
	if saved.keyWay == false then saved.keyWay = nil end               -- ... and ask for the default like this
	AoEFarmDB, AoEFarmCharDB = saved, char
	Load()
	Fire("PLAYER_LOGIN")
	Advance(0.3)
end
local function Combat(on)
	if on then
		Fire("PLAYER_REGEN_DISABLED")      -- the game locks down only after this event
		W.combat = true
	else
		W.combat = false
		Fire("PLAYER_REGEN_ENABLED")
	end
end
local function Wear(cur)             -- the worn shield loses durability
	W.worn[17].cur = cur
	Fire("UPDATE_INVENTORY_DURABILITY")
end
local function RunMacro(text)        -- "/use [combat] <bag> <slot>" lines, as the game runs them
	for line in (text or ""):gmatch("[^\n]+") do
		local how, bag, slot = line:match("^/(%a+) %[combat%] (%d+) (%d+)$")
		assert(bag and (how == "use" or how == "equip"), "a line that could act outside a fight: " .. line)
		if W.combat and how == "equip" then              -- /equip: only ever puts on, and only what can be worn
			local it = W.bags[tonumber(bag)].items[tonumber(slot)]
			if it and it.max and ITEMS[it.id][2] == "INVTYPE_SHIELD" and not W.blockEquipLine then DoEquip(tonumber(bag), tonumber(slot)) end
		elseif W.combat then
			bag, slot = tonumber(bag), tonumber(slot)
			local it = W.bags[bag].items[slot]
			if it and W.merchant then                  -- a "use" at a merchant sells
				W.sold[#W.sold + 1] = it.id
				W.bags[bag].items[slot] = nil
			elseif it and it.max and ITEMS[it.id][2] == "INVTYPE_SHIELD" then
				if not W.blockUse then DoEquip(bag, slot) end       -- a game that puts nothing on in a fight
			elseif it then W.used[#W.used + 1] = it.id end
		end
	end
end
local function RunButton(b)          -- what a click of a secure button does: macro text, or the item of an "item" button
	if b.attr.type ~= "item" then return RunMacro(b.attr.macrotext) end
	local bag, slot = (b.attr.item or ""):match("^(%d+) (%d+)$")
	if not bag then return end
	bag, slot = tonumber(bag), tonumber(slot)
	local it = W.bags[bag].items[slot]
	if not W.combat then W.outside = (W.outside or 0) + 1 end      -- an item button acts outside a fight as well: must never happen
	if it and W.merchant then
		W.sold[#W.sold + 1] = it.id
		W.bags[bag].items[slot] = nil
	elseif it and it.max and ITEMS[it.id][2] == "INVTYPE_SHIELD" then
		if not W.blockItem then DoEquip(bag, slot) end
	elseif it then W.used[#W.used + 1] = it.id end
end
local function PressKey()            -- the secure swap button, as the game runs it
	local b = AoEFarmSwapButton
	for _, down in ipairs({ true, false }) do
		if b.scripts.PreClick then b.scripts.PreClick(b, "LeftButton", down) end
		b.inSnippet = true
		b.snippet(b, "LeftButton", down)
		b.inSnippet = false
		if down then RunButton(b) end                 -- useOnKeyDown: the button acts on the press
		if b.scripts.PostClick then b.scripts.PostClick(b, "LeftButton", down) end
	end
end
local function PressAbility()        -- a macro of the player's: /click AoEFarmAuto LeftButton 1
	local b = AoEFarmAuto
	if b.scripts.PreClick then b.scripts.PreClick(b, "LeftButton", true) end
	b.inSnippet = true
	b.snippet(b, "LeftButton", true)
	b.inSnippet = false
	RunButton(b)
	if b.scripts.PostClick then b.scripts.PostClick(b, "LeftButton", true) end
end
local function Merchant(on)          -- a merchant window opens or closes
	W.merchant = on
	Fire(on and "MERCHANT_SHOW" or "MERCHANT_CLOSED")
end
local function Chat(pattern)
	for _, m in ipairs(W.chat) do if m:find(pattern) then return true end end
	return false
end
local function Shields()             -- a worn Crest at 50/100 and three spares
	Put(0, 1, 100, 1, { cur = 100, max = 100, bound = true })
	Put(0, 2, 101, 1, { cur = 60, max = 90, bound = true })
	Put(1, 3, 100, 1, { cur = 2, max = 100, bound = true })
end
local function NoErrors(name)
	local e = AoEFarmDB and AoEFarmDB.diag and AoEFarmDB.diag.errors
	ok(not e or #e == 0, name .. (e and e[1] and ("  " .. e[1]) or ""))
end

-- ---- tests ---------------------------------------------------------------------------------
local before = {}
for k in pairs(_G) do before[k] = true end
local strays = {}          -- global names written while the addon runs
setmetatable(_G, { __newindex = function(t, k, v)
	if type(k) ~= "string" or not (k:find("^AoEFarm") or k:find("^EUI_") or k == "UIParent" or k:find("^BINDING_") or k:find("^SLASH_")) then
		strays[#strays + 1] = tostring(k)
	end
	rawset(t, k, v)
end })
Reset(); Shields()
Put(0, 3, 200, 3); Put(0, 4, 201, 1); Put(0, 5, 202, 5); Put(0, 6, 203, 1)
Put(0, 7, 204, 1); Put(1, 1, 205, 1, { bound = true }); Put(1, 2, 206, 20)
Login()
local A = AoEFarm
NoErrors("loads and scans without an error")
do  -- the addon may only add names of its own to the global table
	local mine = { AoEFarm = 1, AoEFarm_Toggle = 1, AoEFarmDB = 1, AoEFarmCharDB = 1, AoEFarmFrame = 1, AoEFarmSwapButton = 1, AoEFarmAuto = 1,
		BINDING_HEADER_AOEFARM = 1, BINDING_NAME_AOEFARM_TOGGLE = 1, ["BINDING_NAME_CLICK AoEFarmSwapButton:LeftButton"] = 1,
		SLASH_AOEFARM1 = 1, SLASH_AOEFARM2 = 1, UIParent = 1 }
	local leaked = {}
	for k in pairs(_G) do
		if not before[k] and not mine[k] then leaked[#leaked + 1] = tostring(k) end
	end
	eq(table.concat(leaked, " "), "", "no global names besides its own")
end
eq(#A.S.spares, 3, "three spare shields found")
eq(A.S.spares[1].cur, 100, "the freshest spare is first")
eq(A.S.spares[3].cur, 2, "the worn-out spare is last")
eq(A.S.free, 14 - 10, "free slots counted")
eq(#A.S.cheap, 3, "three cheapest stacks")
eq(A.S.cheap[1].value, 39, "cheapest: 3 Linen Cloth = 39c")
eq(A.S.cheap[2].value, 80, "second: Broken Fang")
eq(A.S.cheap[3].value, 8000, "third: 20 Runecloth (potion, quest item, bound mace and shields are left out)")
ok(AoEFarmFrame.shown, "tiles are shown with a shield on")
eq(AoEFarmSwapButton.attr.aoemt1, "/use [combat] 0 1", "swap key: freshest shield first")
eq(AoEFarmSwapButton.attr.aoemt2, "/use [combat] 0 2", "swap key: then the next better one")
eq(AoEFarmSwapButton.attr.aoemt3, nil, "swap key: the worn-out spare is not offered")
eq(A.Wanted(false), nil, "no swap while the worn shield is fine")

-- out of combat, by itself
Wear(3)
Advance(0.3)
eq(W.worn[17].cur, 100, "worn out outside a fight: the freshest shield is put on")
eq(W.bags[0].items[1].cur, 3, "the old shield lies where the new one was")
ok(Chat("shield swapped"), "the change is announced")
eq(W.cursor, nil, "nothing left on the cursor")
NoErrors("no error during the swap")

-- in a fight, the client lets it happen
Combat(true)
Wear(2)
Advance(0.3)
eq(W.worn[17].id, 101, "worn out in a fight: next shield (60/90) is put on")
eq(AoEFarmDB.diag.combatSwap.ok, 1, "noted: swapping in a fight works")
Combat(false); Advance(0.3)

-- in a fight, the client blocks it
Reset(); Shields(); W.blockPickup = true
Login()
A = AoEFarm
Combat(true)
Wear(1)
Advance(3)
eq(W.worn[17].cur, 1, "blocked in a fight: still the old shield")
ok(AoEFarmDB.combatBlocked ~= nil, "the refusal is remembered")
eq(W.pickups, 1, "and not tried again in this fight")
ok(Chat("does not let an addon"), "the player is told once")
ok((A.AlertText() or ""):find("SWAP SHIELD"), "warning line says SWAP SHIELD")
PressKey()
eq(W.worn[17].cur, 100, "the swap key works in the fight")
Advance(1)
PressKey()
eq(W.worn[17].id, 101, "a second press takes the next shield, not the old one back")
PressKey()
eq(W.worn[17].id, 101, "a third press does nothing (list used up)")
Combat(false); Advance(0.5)
eq(AoEFarmSwapButton.attr.aoeidx, 0, "after the fight the key list is fresh")
NoErrors("no error with a blocked swap")

-- blocked in a fight, no key: swapped when the fight ends
Reset(); Shields(); W.blockPickup = true
Login({ combatBlocked = "x" })
Combat(true); Wear(0); Advance(2)
eq(W.worn[17].cur, 0, "known as blocked: nothing tried in the fight")
eq(W.pickups, nil, "no call at all")
Combat(false); Advance(0.5)
eq(W.worn[17].cur, 100, "swapped the moment the fight ends")

-- in a fight, the call has no effect and nothing is reported
Reset(); Shields(); W.equipDoesNothing = true
Login()
Combat(true); Wear(1); Advance(8)
eq(W.worn[17].cur, 1, "no effect in a fight: old shield stays")
eq(W.pickups, 5, "given up after five tries")
eq(W.cursor, nil, "cursor cleared every time")
W.equipDoesNothing = false
Combat(false); Advance(0.5)
eq(W.worn[17].cur, 100, "and done after the fight")

-- nothing better in the bags
Reset(); Put(0, 1, 100, 1, { cur = 2, max = 100, bound = true })
Login()
A = AoEFarm
Wear(1); Advance(1)
eq(W.worn[17].cur, 1, "no fresh shield: nothing happens")
ok((A.AlertText() or ""):find("LAST SHIELD"), "warning: LAST SHIELD - REPAIR")
Wear(0); Advance(1)
eq(W.worn[17].cur, 2, "a broken shield is still replaced by one with 2 left")

-- a shield that would bind is never put on; a held item is left alone
Reset(); Put(0, 1, 102, 1, { cur = 80, max = 80, bound = false })
Login()
Wear(1); Advance(1)
eq(W.worn[17].id, 100, "a bind-on-equip shield is not used")
Reset(); Shields()
Login()
W.cursor = { bag = 0, slot = 5 }
Wear(1); Advance(1)
eq(W.worn[17].cur, 1, "with something on the cursor: wait")
W.cursor = nil
Advance(1)
eq(W.worn[17].cur, 100, "and swap once the cursor is free")

-- automatic swap off, the whole addon off
Reset(); Shields()
Login({ autoSwap = false })
A = AoEFarm
Wear(1); Advance(2)
eq(W.worn[17].cur, 1, "automatic swap off: nothing by itself")
ok((A.AlertText() or ""):find("SWAP SHIELD"), "but the warning asks for it")
SlashCmdList.AOEFARM("swap"); Advance(1)
eq(W.worn[17].cur, 100, "/aoe swap does it")
Reset(); Shields(); Put(0, 3, 200, 3)
Login()
SlashCmdList.AOEFARM("off"); Advance(0.3)
ok(not AoEFarmFrame.shown, "/aoe off hides the tiles")
eq(AoEFarmSwapButton.attr.aoemt1, nil, "off: the swap key has nothing to use")
Wear(1); Advance(2)
eq(W.worn[17].cur, 1, "off: no swap")
Combat(true); Combat(false)
eq(AoEFarmCharDB.session, nil, "off: no session is started")
AoEFarm_Toggle(); Advance(0.5)
ok(AoEFarmFrame.shown, "the toggle brings it back")
eq(W.worn[17].cur, 100, "and the overdue swap happens")
NoErrors("no error around on/off")

-- session: coins and loot together
Reset(); Shields()
Login()
A = AoEFarm
eq(A.Rate(), nil, "no rate before the first fight")
Combat(true); Combat(false)
Advance(1800)
W.money = W.money + 20000
Put(0, 3, 206, 20)                      -- 20 Runecloth = 80s
Fire("PLAYER_MONEY"); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
local s = AoEFarmCharDB.session
eq(s.now, 28000, "looted = 2g coins + 80s loot")
local rate = A.Rate()
ok(rate > 55000 and rate < 57000, "about 5g 60s per hour after half an hour  (" .. tostring(rate) .. ")")
Fire("MERCHANT_SHOW")
W.bags[0].items[3] = nil; W.money = W.money + 8000     -- sold to a vendor
Fire("PLAYER_MONEY"); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
eq(s.now, 28000, "selling the loot changes nothing")
W.money = W.money - 5000                                -- repair
Fire("PLAYER_MONEY"); Advance(0.3)
eq(s.now, 28000, "money spent at the merchant changes nothing")
Put(0, 3, 206, 20)                                      -- bought back
W.money = W.money - 8000
Fire("PLAYER_MONEY"); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
eq(s.now, 28000, "what is bought at the merchant is no loot")
Fire("MERCHANT_CLOSED"); Advance(0.5)
eq(s.now, 28000, "nor right after the window closes")
Advance(3)
Fire("MAIL_SHOW")
W.money = W.money + 50000; Put(0, 5, 201, 4)            -- from the mailbox
Fire("PLAYER_MONEY"); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
Fire("MAIL_CLOSED"); Advance(3)
eq(s.now, 28000, "mail is no loot")
Wear(3); Advance(0.5)
eq(s.now, 28000, "changing shields changes nothing")
W.bags[0].items[5] = nil; Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
eq(s.now, 28000, "throwing something away changes nothing")
W.uncached[206] = true; Put(0, 4, 206, 5); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
eq(s.now, 28000, "an item the client has no data for yet: the number waits")
W.uncached[206] = nil; Fire("GET_ITEM_INFO_RECEIVED"); Advance(0.3)
eq(s.now, 30000, "and catches up when the data arrives")
eq(s.coin, 20000, "the ledger: 2g raw gold")
eq(s.items[206], 25, "and 25 Runecloth")
local lines = A.LootLines()
ok(lines[1][1]:find("Raw gold") and lines[1][1]:find("67%%"), "the split: raw gold is two thirds  (" .. lines[1][1] .. ")")
ok(lines[2][1]:find("vendor price") and lines[2][1]:find("33%%"), "loot at vendor price one third")
SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("loot"); Advance(1)
ok(AoEFarmWindow.lootRows[1].shown and AoEFarmWindow.lootRows[1].name.text:find("Runecloth"), "the loot page lists what was looted")
ok(not AoEFarmWindow.lootRows[2].shown, "and nothing else")
SlashCmdList.AOEFARM("")
NoErrors("no error on the loot page")
-- the ledger survives a reload, and the first looks after it are no loot
local keptDB, keptChar = AoEFarmDB, AoEFarmCharDB
Put(0, 6, 206, 20)
Login(keptDB, keptChar)
Advance(1)
eq(AoEFarmCharDB.session.now, 30000, "after a reload the ledger is where it was")
Advance(6)
Put(0, 7, 201, 1); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
eq(AoEFarmCharDB.session.now, 30080, "and goes on counting")
Reset(); Shields()
Login(nil, { session = { start = 1, seen = time(), base = 5, now = 9 } })
eq(AoEFarmCharDB.session, nil, "a session kept the old way is dropped")
eq(A.Money(123456), "12|cffffd700g|r 34|cffc7c7cfs|r", "money text")

-- bag marks on the bag addon's buttons
Reset(); Shields(); Put(0, 3, 200, 3); Put(1, 2, 206, 20); Put(0, 4, 207, 1); Put(0, 5, 203, 1)
Put(0, 6, 201, 1); Put(1, 4, 202, 5); Put(1, 5, 206, 30); Put(1, 6, 205, 1, { bound = true }); Put(0, 7, 102, 1)
EUI_MainBagFrame = nil
Login()
local bagFrame = NewWidget("Frame", "EUI_MainBagFrame", UIParent)
local bagChild = NewWidget("Frame", nil, NewWidget("ScrollFrame", nil, bagFrame))   -- nested as in EllesmereUIBags
local buttons = {}
for _, at in ipairs({ { 0, 3 }, { 1, 2 }, { 0, 1 }, { 0, 4 }, { 0, 5 }, { 1, 4 }, { 1, 5 }, { 1, 6 }, { 0, 7 }, { 0, 6 } }) do
	local holder = NewWidget("Frame", nil, bagChild); holder.id = at[1]
	local b = NewWidget("ItemButton", nil, holder); b.id = at[2]
	buttons[#buttons + 1] = b
end
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
local function Mark(b) return b.kids[1] end
ok(Mark(buttons[1]) and Mark(buttons[1]).shown, "cheapest stack is marked")
ok(Mark(buttons[2]) and Mark(buttons[2]).shown, "second cheapest is marked")
ok(not Mark(buttons[3]), "a shield is not marked")
eq(Mark(buttons[1]).label.text, "39c", "the mark carries the stack's vendor value")
eq(Mark(buttons[2]).label.text, "80s", "in silver from a silver up")
eq(Mark(buttons[1]).style, "frame", "the cheapest stacks get a frame unless chosen otherwise")
ok(Mark(buttons[4]) and Mark(buttons[4]).shown, "what a vendor pays nothing for is marked as well")
eq(Mark(buttons[4]).label.text, "0", "with a 0")
eq(Mark(buttons[4]).style, "glow", "and a glow")
ok(not Mark(buttons[5]), "a quest item is left alone")
-- everything else a vendor pays for carries its price as a plain number
local function Rgb(b) local c = Mark(b).label.color; return c and string.format("%.2f %.2f %.2f", c[1], c[2], c[3]) end
ok(Mark(buttons[6]) and Mark(buttons[6]).shown, "a potion is not among the cheapest, but it sells: it carries its price")
eq(Mark(buttons[6]).label.text, "25c", "the vendor value of the stack")
eq(Mark(buttons[6]).style, "text", "as a plain number, no frame and no glow")
eq(Rgb(buttons[6]), "0.93 0.65 0.37", "copper in the colour of copper")
eq(Mark(buttons[7]).label.text, "1g", "a stack beyond the cheapest ones carries its price as well")
eq(Mark(buttons[7]).style, "text", "plain")
eq(Rgb(buttons[7]), "1.00 0.84 0.00", "gold in the colour of gold")
eq(Mark(buttons[8]) and Mark(buttons[8]).label.text, "40c", "bound gear sells too")
eq(Mark(buttons[9]) and Mark(buttons[9]).label.text, "2g", "and a shield that is loot")
ok(not Mark(buttons[3]), "a spare shield still carries nothing")
eq(Mark(buttons[10]).style, "frame", "a cheapest stack keeps its frame")
eq(Mark(buttons[2]).style, "frame", "all three of them")
AoEFarmDB.allColor = "white"
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
eq(Rgb(buttons[7]), "1.00 1.00 1.00", "the colour of the plain prices can be chosen")
eq(Rgb(buttons[1]), "1.00 0.15 0.10", "that of the cheapest is its own")
AoEFarmDB.allColor = "coin"
AoEFarm.Loot.Keep(202, true); Advance(0.5)
ok(not Mark(buttons[6]).shown, "what is on the keep list carries no price")
AoEFarm.Loot.Keep(202, false); Advance(0.5)
ok(Mark(buttons[6]).shown, "taken off the list it does again")
AoEFarmDB.markAll = false
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
ok(not Mark(buttons[6]).shown and not Mark(buttons[7]).shown, "the plain prices have their own switch")
ok(Mark(buttons[1]).shown and Mark(buttons[4]).shown, "the cheapest and the 0 marks stay")
AoEFarmDB.markAll = true
AoEFarmDB.cheapStyle, AoEFarmDB.zeroStyle = "pulse", "frame"
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
eq(Mark(buttons[1]).style, "pulse", "the look of the cheapest can be chosen")
eq(Mark(buttons[4]).style, "frame", "and the look of the worthless")
AoEFarmDB.markZero = false
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
ok(not Mark(buttons[4]).shown, "the 0 marks have their own switch")
ok(Mark(buttons[1]).shown, "the cheapest stay")
AoEFarmDB.markZero, AoEFarmDB.markCheap = true, false
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
ok(Mark(buttons[4]).shown and Mark(buttons[1]).shown and Mark(buttons[1]).style == "text", "and the other way round: the cheapest stack carries a plain price like the rest")
AoEFarmDB.markAll = false
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
ok(Mark(buttons[4]).shown and not Mark(buttons[1]).shown, "and nothing with the plain prices off as well")
AoEFarmDB.markAll, AoEFarmDB.markZero = true, false
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
ok(Mark(buttons[6]).shown and not Mark(buttons[4]).shown, "the plain prices alone work too")
AoEFarmDB.markCheap, AoEFarmDB.markZero = true, true
Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
SlashCmdList.AOEFARM("off"); Advance(0.5)
ok(not Mark(buttons[1]).shown, "off: marks are gone")
SlashCmdList.AOEFARM("on"); Advance(0.5)

-- the window
SlashCmdList.AOEFARM("")
ok(AoEFarmWindow and AoEFarmWindow.shown, "/aoe opens the window")
Advance(2)
NoErrors("no error with the window open")
ok(AoEFarmWindow.height and AoEFarmWindow.height > 300, "the window sizes itself to its content")
AoEFarmWindow.ShowPage("settings"); Advance(1)
NoErrors("no error on the settings page")
do  -- every switch in the window can be clicked
	local clicked = 0
	local function ClickAll(frame)
		for _, k in ipairs(frame.kids) do
			if k.kind == "Button" and k.scripts.OnClick and rawget(k, "Refresh") then
				k.scripts.OnClick(k); k.scripts.OnClick(k)      -- there and back
				clicked = clicked + 1
			end
			ClickAll(k)
		end
	end
	ClickAll(AoEFarmWindow)
	Advance(1)
	ok(clicked >= 12, "a switch for every feature (" .. clicked .. " switches)")
	ok(AoEFarmDB.enabled and AoEFarmDB.autoSwap and AoEFarmDB.locked, "switching there and back leaves the settings as they were")
	NoErrors("no error from clicking every switch")
end
AoEFarmWindow.ShowPage("overview"); Advance(1)
SlashCmdList.AOEFARM("")
ok(not AoEFarmWindow.shown, "/aoe closes it")

-- between fights: change earlier, at a percentage of its own; learn what a fight costs
Reset(); Shields()
Login({ freshBetween = true, betweenPct = 40 })
A = AoEFarm
Advance(1)
eq(W.worn[17].cur, 50, "between fights a shield above the threshold stays on (50 of 100, threshold 40%)")
Combat(true)
Wear(45); Wear(38)
Advance(1)
eq(W.worn[17].cur, 38, "in a fight nothing changes while the shield holds")
Combat(false); Advance(1)
eq(A.PullWear(), 12, "what the fight cost the shield is remembered (12)")
eq(W.worn[17].cur, 100, "after the fight it is under 40%: the freshest goes on")
eq(W.bags[0].items[1].cur, 38, "the worn one waits in the bags")
Combat(true); Wear(40); Combat(false); Advance(1)
eq(W.worn[17].cur, 60, "next fight took it to 40: now the 60 goes on")
eq(A.AlertText(), nil, "60 lasts a fight of 60: no warning")
Combat(true); Wear(20); Combat(false); Advance(1)
eq(W.worn[17].cur, 40, "then the 40")
eq(A.AlertText(), nil, "the shields together still last such a fight: no warning")
Combat(true); Wear(5); Combat(false); Advance(1)
eq(W.worn[17].cur, 38, "and the 38")
Combat(true); Wear(3); Combat(false); Advance(1)
eq(A.AlertText(), "SHIELDS LOW - REPAIR", "all shields together no longer last a fight like the last ones: repair")
local soundsThen = W.sounds
Combat(true); Combat(false); Advance(1)
eq(W.sounds, soundsThen, "that warning comes back after every fight, its sound does not")
NoErrors("no error between fights")
Reset(); Shields()
Login({ freshBetween = false, betweenPct = 90 })
Advance(2)
eq(W.worn[17].cur, 50, "the earlier change between fights has its own switch")
Reset(); Shields()
Login({ freshBetween = true, betweenPct = 90 })
Advance(2)
eq(W.worn[17].cur, 100, "and its own threshold: at 90% the 50 is changed at once")

Reset(); Shields()
Login({ betweenPct = 90 })
Advance(2)
eq(AoEFarmDB.freshBetween, false, "the earlier change between fights is off unless switched on")
eq(W.worn[17].cur, 50, "so nothing changes between fights")
Reset(); Shields()
Login({ v = 1, freshBetween = true, betweenPct = 90 })
Advance(2)
eq(AoEFarmDB.freshBetween, false, "settings from the first version, where it was on from the start: switched off once")
AoEFarmDB.freshBetween = true
local keptSettings = AoEFarmDB
Reset(); Shields()
Login(keptSettings)
eq(AoEFarmDB.freshBetween, true, "switched on by the player afterwards: it stays on")

-- the rate of the last ten minutes
Reset(); Shields()
Login()
A = AoEFarm
Combat(true); Combat(false)
Advance(1200)                                   -- twenty idle minutes
eq(A.RecentRate(), 0, "nothing earned in the last ten minutes")
W.money = W.money + 10000; Fire("PLAYER_MONEY"); Advance(300)
local recent, whole = A.RecentRate(), A.Rate()
ok(recent > 55000 and recent < 65000, "1g in the last ten minutes = about 6g per hour  (" .. tostring(recent) .. ")")
ok(whole > 23000 and whole < 25000, "while the whole session says about 2g 40s per hour  (" .. tostring(whole) .. ")")

-- warnings
Reset(); Shields()
Login()
A = AoEFarm
Combat(true); Advance(1)
eq(A.AlertText(), nil, "a fight just started: no warning yet")
Advance(3)
eq(A.AlertText(), "NOT ATTACKING", "three seconds without auto-attack in a fight")
Fire("PLAYER_ENTER_COMBAT")
eq(A.AlertText(), nil, "attacking: quiet")
W.worn[16].cur = 5; Fire("UPDATE_INVENTORY_DURABILITY")
eq(A.AlertText(), "WEAPON NEARLY BROKEN", "weapon at 5/90")
AoEFarmDB.warnWeapon = false
eq(A.AlertText(), nil, "each warning can be switched off")
Combat(false)
NoErrors("no error at the end")

-- ---- the middle of a fight: the client refuses the addon, the player's key press does it ----
Reset(); Shields(); W.blockEquip = true; W.key = "F5"
Login({ stage = true })
A = AoEFarm
eq(A.Launch().bag * 1000 + A.Launch().slot, 1006, "the launch slot is the last free bag slot")
eq(AoEFarmAuto.attr.aoelaunch, "/use [combat] 1 6", "the ability button points at it")
eq(AoEFarmSwapButton.attr.aoelaunch, "/use [combat] 1 6", "the swap key points at it as well")
eq(AoEFarmSwapButton.attr.aoemt1, nil, "and has no list of its own then: no press may use a slot a shield has left")
PressAbility()
eq(#W.used, 0, "outside a fight an ability press touches nothing")
Combat(true)
PressAbility()
eq(W.worn[17].cur, 50, "in a fight with a healthy shield an ability press changes nothing")
Wear(3); Advance(0.3)
ok(AoEFarmDB.combatBlocked ~= nil, "the client refuses to put it on: remembered")
Advance(1)
eq(W.worn[17].cur, 3, "still the old shield")
eq(W.bags[1].items[6] and W.bags[1].items[6].cur, 100, "the fresh shield is laid ready in the launch slot")
eq(W.cursor, nil, "nothing left on the cursor")
eq(A.AlertText(), "SWAP SHIELD - F5", "the warning names the key")
ok(W.sounds >= 1, "and a sound comes with it")
PressAbility()
eq(W.worn[17].cur, 100, "the next ability press puts it on")
eq(W.bags[1].items[6], nil, "the worn-out shield is moved out of the launch slot at once")
eq(W.bags[1].items[5] and W.bags[1].items[5].cur, 3, "to a free slot the swap key does not use")
PressAbility(); PressAbility()
eq(W.worn[17].cur, 100, "more presses do not bring the old shield back")
Advance(1)
ok(Chat("shield swapped"), "the change is announced")
ok(not (A.AlertText() or ""):find("SWAP"), "the swap warning is gone")
Wear(2); Advance(1.5)
eq(W.bags[1].items[6] and W.bags[1].items[6].id, 101, "worn out again: the next shield is laid ready")
PressKey()
eq(W.worn[17].id, 101, "and the swap key puts it on")
Advance(1)
eq(AoEFarmDB.diag.stage.ok, 2, "noted: laying ready worked twice")
eq(AoEFarmDB.diag.stage.used, 2, "and both were put on by a key press")
Put(1, 6, 202, 5); Fire("BAG_UPDATE", 1)
eq(W.bags[1].items[6], nil, "loot that lands in the launch slot is moved out")
PressAbility()
eq(#W.used, 0, "so an ability press never uses loot")
Combat(false); Advance(0.5)
NoErrors("no error while laying shields ready")

-- the warning without a key, with and without an ability macro
Reset(); Shields(); W.blockEquip = true
Login({ stage = true, combatBlocked = "x" })
A = AoEFarm
Combat(true); Wear(1); Advance(1.5)
eq(A.AlertText(), "SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS", "no key and no macro, in a fight: the warning says what works now")
Combat(false); Advance(0.5)
Reset(); Shields(); W.blockEquip = true
Login({ stage = true, combatBlocked = "x" })
A = AoEFarm
A.MakeAbilityMacro(" Consecration ")
eq(W.macros[1] and W.macros[1].name, "AoE Consecration", "an ability macro is made")
eq(W.macros[1].body, "#showtooltip Consecration\n/click AoEFarmAuto LeftButton 1\n/cast Consecration", "it clicks the launch button and casts")
eq(W.macroPicked, 1, "and hangs on the cursor for the action bar")
A.MakeAbilityMacro("Consecration")
eq(#W.macros, 1, "making it again changes the same macro")
A.MakeSwapMacro()
eq(W.macros[2] and W.macros[2].body, "#showtooltip 17\n/click AoEFarmSwapButton LeftButton 1", "the swap button macro")
Combat(true); Wear(1); Advance(1.5)
eq(A.AlertText(), "SWAP SHIELD - PRESS YOUR MACRO", "with an ability macro and no key the warning points at it")
A.MakeAbilityMacro("Holy Shield")
eq(#W.macros, 2, "no macros are made in a fight")
Combat(false); Advance(0.5)

-- laying ready is refused as well: from the next fight on the swap key has its list
Reset(); Shields(); W.blockEquip = true; W.moveDoesNothing = true; W.key = "F5"
Login({ stage = true })
Combat(true); Wear(1); Advance(6)
ok(AoEFarmDB.stageBlocked ~= nil, "three moves without effect: remembered")
eq(W.cursor, nil, "cursor cleared")
local movesTried = W.pickups
Advance(5)
eq(W.pickups, movesTried, "and not tried again")
PressKey()
eq(W.worn[17].cur, 1, "in this one fight the swap key has nothing to press with")
eq(#W.used, 0, "and uses nothing")
eq(AoEFarm.AlertText(), "SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS", "so the warning points at the bags")
Combat(false); Advance(2)
eq(W.worn[17].cur, 100, "after the fight the fresh shield goes on by itself")
eq(AoEFarmSwapButton.attr.aoemt1, "/use [combat] 0 2", "and the swap key gets its list")
Combat(true); Wear(1); Advance(1.5)
eq(AoEFarm.AlertText(), "SWAP SHIELD - F5", "next fight the warning names the key again")
PressKey()
eq(W.worn[17].id, 101, "and the key puts on the first shield of its list")
Combat(false); Advance(0.5)
do  -- what the game refused is found out again after a game patch, and only then
	local saved = AoEFarmDB
	eq(saved.diag.build, "1.60.1 70938", "the game's build is noted")
	ok(saved.combatBlocked and saved.stageBlocked, "both refusals are remembered")
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login(saved)
	ok(AoEFarmDB.combatBlocked, "the same build at the next login: nothing is tried again")
	saved.diag.build = "1.60.0 70001"
	saved.stageBlocked = "blocked: PickupContainerItem()"
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login(saved)
	eq(AoEFarmDB.combatBlocked, nil, "a new build: the swap by itself is tried again")
	ok(AoEFarmDB.stageBlocked, "laying ready stays off where the game named what it blocked")
	eq(AoEFarmSwapButton.attr.aoemt1, "0 1", "so the swap key keeps its list in that fight")
	W.chat = {}
	Combat(true); Wear(1); Advance(1.5)
	ok(AoEFarmDB.combatBlocked, "refused again: remembered again")
	ok(not Chat("does not let an addon"), "and nothing is said about it a second time")
	Combat(false); Advance(2)
	saved = AoEFarmDB
	saved.diag.build = "1.60.0 70001"
	saved.stageBlocked = "3 tries without effect"
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login(saved)
	eq(AoEFarmDB.stageBlocked, nil, "a refusal that was only concluded is tried again as well")
	eq(SlashCmdList.AOEFARM("retry"), nil, "/aoe retry is gone")
	NoErrors("no error finding out again")
end

-- the swap key with everything fresh at the start of the fight
Reset()
W.worn[17] = { id = 100, cur = 100, max = 100 }
Put(0, 1, 100, 1, { cur = 100, max = 100, bound = true })
Login({ combatBlocked = "x" })
eq(AoEFarmSwapButton.attr.aoemt1, "/use [combat] 0 1", "a spare that is no fresher than the worn shield is on the key's list all the same")
Combat(true); Wear(2)
PressKey()
eq(W.worn[17].cur, 100, "so the key works when the worn one runs down in that fight")
Combat(false); Advance(0.5)

-- the swap key outside a fight never "uses" a shield (that would sell it at a merchant)
Reset(); Shields(); W.key = "F5"
Login({ autoSwap = false })
PressKey()
eq(W.worn[17].cur, 100, "outside a fight the swap key puts the freshest shield on")
eq(#W.used, 0, "without using anything from the bags")
PressKey()
ok(Chat("no fresher shield"), "and says so when there is nothing fresher")

-- a stun is not the client refusing
Reset(); Shields()
Login()
Combat(true); Wear(3); Advance(0.3)
eq(W.worn[17].cur, 100, "the client lets the addon swap in a fight")
W.stunned = true; W.pickups = 0
Wear(2); Advance(8)
eq(W.pickups, 0, "stunned: nothing is tried")
eq(AoEFarmDB.combatBlocked, nil, "and nothing is concluded from it")
W.stunned = false; Advance(1)
eq(W.worn[17].id, 101, "swapped once the stun is over")
Combat(false); Advance(0.5)

-- only shields that are bound count as spares
Reset(); Put(0, 1, 103, 1, { cur = 30, max = 30, bound = false })
Login()
A = AoEFarm
eq(#A.S.spares, 0, "a shield that just dropped is not a spare")

-- the threshold is a percentage, 1% unless changed
Reset(); Shields()
Login({ swapPct = 1 })
A = AoEFarm
Wear(2); Advance(1)
eq(W.worn[17].cur, 2, "1%: at 2 of 100 nothing yet")
Wear(1); Advance(1)
eq(W.worn[17].cur, 100, "1%: swapped at 1 of 100, before it breaks")
Reset(); Shields()
Login({ swapPct = 10 })
Wear(11); Advance(1)
eq(W.worn[17].cur, 11, "10%: at 11 of 100 nothing yet")
Wear(10); Advance(1)
eq(W.worn[17].cur, 100, "10%: swapped at 10 of 100")
Reset(); Shields()
W.worn[17] = { id = 100, cur = 1, max = 40 }
Login({ swapPct = 1, autoSwap = false })
A = AoEFarm
ok((A.AlertText() or ""):find("SWAP SHIELD"), "never later than the last point, however small the shield")

-- picking the swap key
Reset(); Shields()
Login()
A = AoEFarm
W.bound["F"] = "INTERACTTARGET"
ok(not A.BindSwapKey("F"), "a key that already does something is not taken")
ok(Chat("already does"), "and the player is told")
eq(W.bound["F"], "INTERACTTARGET", "its binding is untouched")
ok(A.BindSwapKey("SHIFT-F5"), "a free key is bound")
eq(W.key, "SHIFT-F5", "to the swap button")
ok(W.bindingsSaved, "and saved")
A.BindSwapKey("F6")
eq(W.bound["SHIFT-F5"], nil, "picking another key frees the old one")
eq(W.key, "F6", "and binds the new one")
Combat(true)
ok(not A.BindSwapKey("F7"), "not in a fight")
Combat(false); Advance(0.5)
NoErrors("no error at the very end")


-- the Reset dungeon button
local function Zone(inside) W.inside = inside; Fire("PLAYER_ENTERING_WORLD", false, false) end
Reset(); Shields()
Login()
A = AoEFarm
Advance(6)
local rb = A.ResetButton
ok(not rb.shown, "no reset button to begin with")
Zone(true)
ok(not rb.shown, "none inside the dungeon")
Zone(false)
ok(rb.shown, "walking out of a dungeon shows it")
ok(Chat("you left the dungeon"), "and a chat line says so")
eq(AoEFarmDB.diag.reset.last, "shown", "noted for later")
rb.scripts.OnClick(rb, "LeftButton")
eq(W.resets, 1, "one click resets, without a question")
ok(not rb.shown, "and the button is gone")
Zone(true); Zone(false)
Advance(61)
ok(not rb.shown, "after a minute it is gone by itself")
Zone(true); Zone(false)
rb.scripts.OnClick(rb, "RightButton")
eq(W.resets, 1, "a right-click only hides it")
ok(not rb.shown, "hidden")
Zone(false)
ok(not rb.shown, "changing zones outside does not show it")
W.inside = true; Advance(1); W.inside = false; Advance(1)
ok(rb.shown, "it is noticed without the loading-screen event as well")
rb.scripts.OnClick(rb, "RightButton")
Zone(true); W.grouped = true; Zone(false)
ok(not rb.shown, "not for someone in a group who does not lead it")
eq(AoEFarmDB.diag.reset.last, "not leader", "with the reason noted")
Zone(true); W.leader = true; Zone(false)
ok(rb.shown, "but for the leader")
Combat(true)
ok(rb.shown, "a fight does not take it away")
Combat(false); Advance(0.5)
rb.scripts.OnClick(rb, "RightButton")
W.grouped = false
Zone(true); W.dead = true; Zone(false)
ok(not rb.shown, "not for a ghost")
W.dead = false
AoEFarmDB.showReset = false
Zone(true); Zone(false)
ok(not rb.shown, "switched off: never")
AoEFarmDB.showReset = true
SlashCmdList.AOEFARM("reset")
eq(W.resets, 2, "/aoe reset does it as well")
SlashCmdList.AOEFARM("move")
ok(rb.shown, "move mode shows it as a preview to drag")
SlashCmdList.AOEFARM("move")
ok(not rb.shown, "and Done puts it away")
NoErrors("no error around the reset button")
Reset(); Shields()
Login(nil, { inDungeon = true })
Advance(2)
ok(not AoEFarm.ResetButton.shown, "logging in outside after logging out inside: no button")

-- move mode, and the gold tile's unit
Reset(); Shields()
Login()
A = AoEFarm
SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("settings")
SlashCmdList.AOEFARM("move")
eq(AoEFarmDB.locked, false, "/aoe move: the tiles can be dragged")
ok(not AoEFarmWindow.shown, "and the window steps aside")
SlashCmdList.AOEFARM("move")
eq(AoEFarmDB.locked, true, "again (or Done): locked")
ok(AoEFarmWindow.shown, "and the window is back")
SlashCmdList.AOEFARM("")
eq(A.GoldText(), "-", "gold tile before the first fight: -")
Combat(true); Combat(false); Advance(1800)
W.money = W.money + 4000; Fire("PLAYER_MONEY"); Advance(0.3)
ok(tostring(select(1, A.GoldText())):find("^%d+s$"), "under a gold per hour: silver, with its unit")
eq(select(2, A.GoldText()), "/h", "and /h in the corner")
W.money = W.money + 100000; Fire("PLAYER_MONEY"); Advance(0.3)
eq(select(1, A.GoldText()), "20g", "from a gold per hour: gold, with its unit")
NoErrors("no error in move mode")


-- ---- from the review of 2026-12-10 ----------------------------------------------------------
-- the swap key pressed outside a fight uses nothing of its list up
Reset()
W.worn[17] = { id = 100, cur = 100, max = 100 }
Put(0, 1, 100, 1, { cur = 100, max = 100, bound = true })
W.key = "F5"
Login({ combatBlocked = "x" })
PressKey(); PressKey()
Advance(5)
Combat(true); Wear(1); Advance(1)
PressKey()
eq(W.worn[17].cur, 100, "presses before the fight do not use up the swap key's list")
Combat(false); Advance(1)

-- bags that change just before the pull: the buttons are written once more as the fight starts
Reset(); Shields(); W.key = "F5"
Put(0, 3, 202, 5)
Login({ combatBlocked = "x" })
W.bags[0].items[1], W.bags[0].items[3] = W.bags[0].items[3], W.bags[0].items[1]
Fire("BAG_UPDATE", 0); Fire("BAG_UPDATE_DELAYED")
Advance(0.05)
Combat(true); Wear(1); Advance(1)
PressKey()
eq(#W.used, 0, "a pull right after moving things in the bags: the key does not drink the potion")
eq(W.worn[17].cur, 100, "it puts the shield on from where it lies now")
Combat(false); Advance(1)

-- full bags in a fight: the worn-out shield changes places with cloth, loot is never used
Reset(); Shields(); W.blockEquip = true; W.key = "F5"
for s = 3, 8 do Put(0, s, 200, 20) end
Put(1, 1, 200, 20); Put(1, 2, 200, 20); Put(1, 4, 200, 20)        -- free: 1/5 and 1/6
Login({ stage = true, combatBlocked = "x" })
A = AoEFarm
Combat(true); Wear(1); Advance(1.5)
eq(W.bags[1].items[6] and W.bags[1].items[6].cur, 100, "the fresh shield lies ready")
Put(0, 1, 202, 5); Put(1, 5, 202, 5); Fire("BAG_UPDATE", 0); Fire("BAG_UPDATE", 1); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
PressAbility(); Advance(1)
eq(W.worn[17].cur, 100, "bags full: the ability press still puts it on")
eq(W.bags[1].items[6] and W.bags[1].items[6].id, 200, "and the worn-out shield changed places with cloth")
PressAbility(); PressAbility(); Advance(1)
eq(W.worn[17].cur, 100, "so more presses do not bring the worn-out shield back")
PressKey()
ok(table.concat(W.used, ","):find("202") == nil, "and no press drinks a potion")
Combat(false); Advance(1)
NoErrors("no error with full bags")

-- loot in the slot a staged shield has left is not touched by the swap key
Reset(); Shields(); W.blockEquip = true; W.key = "F5"
Login({ stage = true, combatBlocked = "x" })
Combat(true); Wear(1); Advance(1.5)
Put(0, 1, 202, 5); Fire("BAG_UPDATE", 0); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
PressKey()
eq(W.worn[17].cur, 100, "the swap key puts the ready shield on")
eq(#W.used, 0, "and leaves the loot that landed where the shield came from alone")
Combat(false); Advance(1)

-- switched off in a fight: the launch slot is still kept clear until the fight ends
Reset(); Shields(); W.blockEquip = true; W.key = "F5"
Login({ stage = true, combatBlocked = "x" })
Combat(true); Advance(1)
SlashCmdList.AOEFARM("off"); Advance(0.5)
Put(1, 6, 202, 5); Fire("BAG_UPDATE", 1); Fire("BAG_UPDATE_DELAYED"); Advance(1)
PressAbility()
eq(#W.used, 0, "switched off in a fight: an ability press still uses no loot")
Combat(false); Advance(1); SlashCmdList.AOEFARM("on"); Advance(0.5)

-- changing to a less fresh shield of the same kind is no wear
Reset()
W.worn[17] = { id = 100, cur = 100, max = 100 }
Put(0, 1, 100, 1, { cur = 80, max = 100, bound = true })
Put(0, 2, 100, 1, { cur = 60, max = 100, bound = true })
W.key = "F5"
Login({ combatBlocked = "x" })
Combat(true); Advance(1)
PressKey(); Advance(1); PressKey(); Advance(1)
Combat(false); Advance(1)
eq(AoEFarm.PullWear(), 0, "shields of the same kind changing places count as no wear")

-- "swap now" in a fight that cannot act does not swap later unasked
Reset(); Shields(); W.key = "F5"
Login({ combatBlocked = "x", autoSwap = false })
Combat(true); Advance(1)
SlashCmdList.AOEFARM("swap")
Combat(false); Advance(2)
eq(W.worn[17].cur, 50, "automatic swap off: a refused /aoe swap in a fight is not made up for afterwards")

-- without the automatic swap the earlier change between fights only shows the line
Reset(); Shields(); W.key = "F5"
Login({ autoSwap = false, freshBetween = true, betweenPct = 60 })
Advance(2)
eq(W.worn[17].cur, 50, "automatic swap off: nothing is changed between fights")
eq(AoEFarm.AlertText(), "SWAP SHIELD - F5", "but the line comes at the between-fights percentage")
PressKey(); Advance(1)
eq(W.worn[17].cur, 100, "and the key does it")

-- ability macros with names that are the same after 16 characters
Reset(); Shields()
Login()
AoEFarm.MakeAbilityMacro("Blessing of Might")
AoEFarm.MakeAbilityMacro("Blessing of Wisdom")
AoEFarm.MakeAbilityMacro("Blessing of Might")
eq(#W.macros, 2, "two abilities whose macro names would collide get a macro each")
ok(W.macros[1].body:find("Might") and W.macros[2].body:find("Wisdom"), "each casting its own ability")
Advance(9)
ok(not Chat("no swap key yet"), "with an ability macro there is no hint about a swap key")

-- the addon off and move mode: handles show, the reset preview is not live
Reset(); Shields()
Login({ x = 1123, y = 129 })
A = AoEFarm
eq(AoEFarm.AlertBox.point[4], 0, "tiles dragged to the screen edge: the warning line stays in the middle")
eq(AoEFarm.AlertBox.point[5], -43, "at its own height")
ok(Chat("type /aoe"), "the first login says how to open the window")
ok(not Chat("no swap key yet"), "the hint about the swap key waits a moment")
Advance(9)
ok(Chat("no swap key yet"), "then it comes, while no key is picked")
SlashCmdList.AOEFARM("off"); Advance(0.5)
SlashCmdList.AOEFARM("move"); Advance(1)
ok(AoEFarmFrame.shown, "move mode while the addon is off: the tiles show with their handle and Done")
A.ResetButton.scripts.OnClick(A.ResetButton, "LeftButton")
eq(W.resets, 0, "the reset button in move mode is a preview: a click resets nothing")
SlashCmdList.AOEFARM("move"); SlashCmdList.AOEFARM("on"); Advance(0.5)
eq(A.S.fresh, 2, "fresh spares: the one at 2 of 100 is not counted")

-- a new session: the old one is summed up, the next fight starts the new one
Combat(true); Combat(false); Advance(600)
W.money = W.money + 5000; Fire("PLAYER_MONEY"); Advance(0.3)
SlashCmdList.AOEFARM("new")
ok(Chat("session ended"), "/aoe new says what the session brought")
eq(AoEFarmCharDB.session, nil, "and ends it")
Advance(600)
eq(A.GoldText(), "-", "no clock runs until the next fight")
Combat(true); Combat(false); Advance(1)
ok(AoEFarmCharDB.session and AoEFarmCharDB.session.coin == 0, "which starts the new session")

-- in a fight "not attacking" outranks the standing "bags full"
Reset(); Shields()
for s = 3, 8 do Put(0, s, 200, 20) end
for s = 1, 6 do if s ~= 3 then Put(1, s, 200, 20) end end
Login()
eq(AoEFarm.AlertText(), "BAGS FULL", "bags full")
Combat(true); Advance(5)
eq(AoEFarm.AlertText(), "NOT ATTACKING", "in a fight without attacking, not attacking is what shows")
Combat(false); Advance(1)

-- the shield swap page
SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("swap"); Advance(1)
ok(AoEFarmWindow.height and AoEFarmWindow.height > 300 and AoEFarmWindow.height < 600, "the shield swap page has its own height")
AoEFarmWindow.ShowPage("settings"); Advance(1)
ok(AoEFarmWindow.height < 700, "and the settings page fits a small screen, 768 high (" .. tostring(AoEFarmWindow.height) .. ")")
SlashCmdList.AOEFARM("")
NoErrors("no error on the new pages")


-- ---- 1.2.0: repairs, AFK, dungeon runs, the keep list, junk, and the merchant in a fight ----
do  -- a repair bill comes off the gold per hour
	Reset(); Shields()
	Login()
	local A = AoEFarm
	Combat(true); Combat(false)
	Advance(1800)
	W.money = W.money + 30000; Fire("PLAYER_MONEY"); Advance(0.3)
	local s = AoEFarmCharDB.session
	W.repairCost = 3000; Fire("UPDATE_INVENTORY_DURABILITY"); W.repairCost = 8000; Fire("UPDATE_INVENTORY_DURABILITY"); Advance(0.3)
	eq(s.repair, nil, "away from a merchant nothing is a repair")
	Merchant(true)
	W.money = W.money - 8000; Fire("PLAYER_MONEY")
	W.repairCost = 0; Fire("UPDATE_INVENTORY_DURABILITY"); Advance(0.3)
	eq(s.repair, 8000, "a repair bill paid at a merchant is noted")
	eq(s.now, 22000, "and comes off what the session brought")
	eq(s.coin, 30000, "the ledger of what was looted stays as it is")
	W.money = W.money - 500; Fire("PLAYER_MONEY"); Advance(0.3)
	eq(s.repair, 8000, "buying something is no repair")
	Merchant(false); Advance(3)
	local lines = A.LootLines()
	ok(lines[3][1]:find("Repairs") and lines[4][1]:find("after repairs"), "the split names the repairs and what is left")
	ok(lines[3][3] < 0, "as a cost per hour")
	local rate = A.Rate()
	ok(rate > 42000 and rate < 45000, "gold per hour is what is left: about 4g 40s  (" .. tostring(rate) .. ")")
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("loot"); Advance(1)
	eq(AoEFarmWindow.lootTotal.caption.text, "AFTER REPAIRS", "the loot page says so")
	ok(AoEFarmWindow.lootSub.text:find("repairs"), "and shows the repairs per hour")
	AoEFarmWindow.ShowPage("overview"); Advance(1)
	eq(AoEFarmWindow.earned.caption.text, "AFTER REPAIRS", "and the overview")
	AoEFarmDB.netRepair = false; A.Loot.Recount(); Advance(1)
	eq(s.now, 30000, "switched off: repairs are not taken off")
	eq(AoEFarmWindow.earned.caption.text, "LOOTED", "and the overview says looted again")
	eq(#A.LootLines(), 4, "nor listed in the split")
	AoEFarmDB.netRepair = true; A.Loot.Recount()
	eq(s.now, 22000, "switched on again: taken off again")
	SlashCmdList.AOEFARM("new")
	ok(Chat("after repairs"), "the end of the session names what is left after repairs")
	SlashCmdList.AOEFARM("")
	NoErrors("no error around repairs")
end

do  -- the clock stands while AFK, and stood while logged out - for whoever switches that on
	Reset(); Shields()
	Login()
	eq(AoEFarmDB.pauseAFK, false, "the clock that stands while AFK is off to begin with")
	Reset(); Shields()
	Login({ v = 2, pauseAFK = true })
	eq(AoEFarmDB.pauseAFK, false, "and is switched off once where it used to be on from the start")
	AoEFarmDB.pauseAFK = true
	local keptDB, keptChar = AoEFarmDB, AoEFarmCharDB
	Login(keptDB, keptChar)
	eq(AoEFarmDB.pauseAFK, true, "switched on again by the player, it stays on")
	Reset(); Shields()
	Login({ pauseAFK = true })
	local A = AoEFarm
	Combat(true); Combat(false)
	Advance(600)
	W.money = W.money + 10000; Fire("PLAYER_MONEY"); Advance(0.3)
	local s = AoEFarmCharDB.session
	local before = A.Rate()
	W.afk = true; Advance(1200)
	ok(s.afk ~= nil, "AFK is noticed")
	ok(math.abs(A.Rate() - before) < before * 0.01, "while AFK the gold per hour stands  (" .. A.Rate() .. " / " .. before .. ")")
	SlashCmdList.AOEFARM(""); Advance(1)
	ok(AoEFarmWindow.time.caption.text:find("PAUSED"), "and the overview says the clock is paused")
	W.afk = false; Advance(1)
	eq(s.afk, nil, "back: the clock runs")
	ok(s.away >= 1199 and s.away <= 1201, "the AFK time does not count  (" .. tostring(s.away) .. ")")
	ok(math.abs(A.Rate() - before) < before * 0.01, "so the gold per hour is where it was")
	eq(AoEFarmWindow.time.caption.text, "TIME", "and the overview shows the time again")
	SlashCmdList.AOEFARM("")
	W.afk = true; Advance(5)
	Combat(true); Advance(1)
	eq(s.afk, nil, "a fight is not AFK, whatever the flag says")
	Combat(false); W.afk = false; Advance(1)
	local away = s.away
	AoEFarmDB.pauseAFK = false
	W.afk = true; Advance(600); W.afk = false; Advance(1)
	eq(s.away, away, "switched off: AFK time counts like any other")
	ok(A.Rate() < before * 0.7, "and the gold per hour sinks")
	AoEFarmDB.pauseAFK = true
	local keptDB, keptChar = AoEFarmDB, AoEFarmCharDB
	Fire("PLAYER_LOGOUT")
	W.clock = W.clock + 600                         -- ten minutes logged out
	Login(keptDB, keptChar)
	ok(AoEFarmCharDB.session and AoEFarmCharDB.session.away >= away + 599, "ten minutes logged out do not count either")
	NoErrors("no error around AFK")
end

do  -- AFK is a secret at times (the game's chat lockdown): no error, and the clock stays as it is
	Reset(); Shields()
	Login({ pauseAFK = true })
	Combat(true); Combat(false); Advance(60)
	local s = AoEFarmCharDB.session
	local SECRET = {}
	rawset(_G, "issecretvalue", function(v) return v == SECRET end)
	W.afk = SECRET; Advance(30)
	eq(s.afk, nil, "an answer the game keeps to itself is no AFK")
	W.afk = true; Advance(5)
	ok(s.afk ~= nil, "AFK is noticed")
	W.afk = SECRET; Advance(30)
	ok(s.afk ~= nil, "and stays while the game keeps the answer to itself")
	W.afk = false; Advance(1)
	eq(s.afk, nil, "until it says otherwise")
	rawset(_G, "issecretvalue", nil)
	NoErrors("no error from a secret AFK flag")
end

do  -- the Reset dungeon button: a place and a size of its own
	Reset(); Shields()
	Login({ x = 300, y = -120 })                    -- the tiles dragged somewhere
	local b = AoEFarm.ResetButton
	eq(AoEFarmDB.resetSize, 200, "twice its old size to begin with")
	eq(b.scale, 2, "which the button is given")
	ok(b.point[2] == UIParent and b.point[4] == 0 and b.point[5] == 0, "it sits in the middle of the screen, wherever the tiles are")
	AoEFarmDB.bx, AoEFarmDB.by = 100, -60; b.Place()
	ok(b.point[4] == 50 and b.point[5] == -30, "its place is kept in screen measure, whatever the size")
	AoEFarmDB.resetSize = 100; b.Place()
	ok(b.scale == 1 and b.point[4] == 100 and b.point[5] == -60, "so another size leaves it where it is")
	AoEFarmDB.resetSize = 5000; b.Place()
	eq(b.scale, 4, "four times is the most")
	AoEFarmDB.resetSize = 200
	local state = AoEFarm.ResetState
	state.Preview()
	ok(state.preview and state.preview.shown, "a change of size shows what it looks like")
	eq(state.preview.scale, 2, "at that size")
	ok(not b.shown, "without the button itself, which would reset on a click")
	Advance(5)
	ok(not state.preview.shown, "for a few seconds")
	state.Preview(); Advance(2); state.Preview(); Advance(3)
	ok(state.preview.shown, "a second change keeps the picture up")
	Advance(2)
	ok(not state.preview.shown, "until that one has had its seconds")
	Reset(); Shields()
	Login({ v = 3, x = 10, y = 20, rx = 40, ry = -30 })      -- dragged while it still hung on the tiles
	local bx, by = AoEFarmDB.bx, AoEFarmDB.by
	ok(type(bx) == "number" and type(by) == "number" and AoEFarmDB.rx == nil and AoEFarmDB.ry == nil, "a button dragged before keeps a place of its own")
	Reset(); Shields()
	Login({ v = 3, x = 10, y = 20, rx = 41, ry = -30 })
	ok(AoEFarmDB.bx == bx + 1 and AoEFarmDB.by == by, "namely the one it was dragged to")
	Reset(); Shields()
	Login({ v = 3, x = 10, y = 20 })
	ok(AoEFarmDB.bx == nil and AoEFarm.ResetButton.point[4] == 0, "one that was never dragged goes to the middle")
	NoErrors("no error around the reset button's place and size")
end

do  -- a newer version: heard from another player's AoE Farm, and said with every login and reload
	local sent = {}
	rawset(_G, "C_ChatInfo", { RegisterAddonMessagePrefix = function(prefix) W.prefix = prefix; return true end,
		SendAddonMessage = function(prefix, text, channel) sent[#sent + 1] = prefix .. " " .. text .. " " .. channel end })
	rawset(_G, "IsInGuild", function() return W.guild end)
	rawset(_G, "GetNumGroupMembers", function() return W.members or 0 end)
	local function Hear(text, channel, prefix) Fire("CHAT_MSG_ADDON", prefix or "AoEFarm", text, channel or "GUILD", "Someone-Realm") end
	Reset(); Shields(); W.guild = true
	Login()
	local mine = AoEFarmDB.diag.version
	eq(W.prefix, "AoEFarm", "the addon's own message name is registered")
	eq(#sent, 0, "nothing is sent in the first seconds")
	Advance(9)
	eq(sent[1], "AoEFarm " .. mine .. " GUILD", "then the guild is told this version")
	eq(#sent, 1, "and nobody else, alone")
	Hear(mine); Hear("99.0.0", "GUILD", "SomeoneElse"); Hear("rubbish"); Hear("99.0.0.1"); Hear("1.2"); Hear("1234.0.0"); Hear(nil)
	eq(AoEFarmDB.newest, nil, "the same version, other addons and rubbish mean nothing")
	ok(not Chat("is out"), "and nothing is said")
	Hear("0.9.0"); Hear("0.9.0"); Advance(6)
	eq(#sent, 2, "an older version is answered, once")
	eq(sent[2], "AoEFarm " .. mine .. " GUILD", "where it spoke, with this version")
	Hear("0.9.0", "PARTY"); Hear(mine, "PARTY"); Advance(6)
	eq(#sent, 2, "no answer once another one of this version has spoken")
	Hear("0.9.0", "WHISPER"); Advance(6)
	eq(#sent, 2, "and none to a whisper")
	Hear("99.1.0")
	ok(Chat("version 99%.1%.0 is out, you have " .. mine:gsub("%.", "%%.")), "a newer version is said in chat at once")
	ok(Chat("curseforge%.com/wow/addons/aoe%-farm"), "with the place to get it")
	ok(Chat("github%.com/TimothyRoth/Aoe%-Farm/releases/latest"), "and the other place")
	ok(Chat("/aoe update"), "and how to get that link to copy")
	SlashCmdList.AOEFARM("update")
	ok(AoEFarmUpdate and AoEFarmUpdate.shown, "/aoe update opens a box")
	eq(AoEFarmUpdate.link.text, "https://curseforge.com/wow/addons/aoe-farm", "with the CurseForge link in it")
	eq(AoEFarmUpdate.git.text, "https://github.com/TimothyRoth/Aoe-Farm/releases/latest", "and the GitHub link")
	ok(AoEFarmUpdate.title.text:find("99%.1%.0 is out"), "and which version is out")
	AoEFarmUpdate.link.scripts.OnTextChanged(AoEFarmUpdate.link, true)
	eq(AoEFarmUpdate.link.text, "https://curseforge.com/wow/addons/aoe-farm", "typing in it leaves the link as it is")
	AoEFarmUpdate.git.scripts.OnTextChanged(AoEFarmUpdate.git, true)
	eq(AoEFarmUpdate.git.text, "https://github.com/TimothyRoth/Aoe-Farm/releases/latest", "the same for the other one")
	AoEFarmUpdate.link.scripts.OnEscapePressed(AoEFarmUpdate.link)
	ok(not AoEFarmUpdate.shown, "Escape closes it")
	eq(AoEFarmDB.newest, "99.1.0", "and kept")
	W.chat = {}
	Hear("99.1.0"); Hear("99.0.5")
	ok(not Chat("is out"), "said once, not with every message")
	eq(AoEFarmDB.newest, "99.1.0", "a version between the two changes nothing")
	Hear("99.2.0")
	ok(Chat("version 99%.2%.0 is out"), "a still newer one is said")
	Advance(6)
	eq(#sent, 2, "a newer version gets no answer")
	SlashCmdList.AOEFARM(""); Advance(1)
	ok(AoEFarmWindow.version.text:find("99%.2%.0 is out"), "the window's header says it too")
	SlashCmdList.AOEFARM("")
	local keptDB, keptChar = AoEFarmDB, AoEFarmCharDB
	W.chat = {}
	Login(keptDB, keptChar); Advance(9)
	ok(Chat("version 99%.2%.0 is out"), "and it is said again after every reload")
	W.grouped = true; W.members = 2; Fire("GROUP_ROSTER_UPDATE")
	eq(sent[#sent], "AoEFarm " .. mine .. " PARTY", "someone joined the group: the group is told this version")
	local n = #sent
	W.members = 1; Fire("GROUP_ROSTER_UPDATE")
	eq(#sent, n, "someone leaving is no reason")
	AoEFarmDB.tellNew = false; W.chat = {}
	Login(keptDB, keptChar); Advance(9)
	ok(not Chat("is out"), "switched off: nothing is said")
	eq(#sent, n, "and nothing is sent")
	Hear("99.3.0"); Hear("0.9.0"); Advance(6)
	eq(AoEFarmDB.newest, "99.2.0", "nor listened to")
	eq(#sent, n, "nor answered")
	SlashCmdList.AOEFARM(""); Advance(1)
	eq(AoEFarmWindow.version.text, mine, "and the header shows the plain version")
	SlashCmdList.AOEFARM("")
	AoEFarmDB.tellNew = true; AoEFarmDB.newestAt = time() - 15 * 24 * 3600; W.chat = {}
	Login(keptDB, keptChar); Advance(9)
	ok(not Chat("is out"), "heard of more than two weeks ago and never again: forgotten")
	eq(AoEFarmDB.newest, nil, "for good")
	Reset(); Shields()
	Login({ newest = mine, newestAt = time() }); Advance(9)
	ok(not Chat("is out"), "the newer version is installed: nothing to say")
	eq(AoEFarmDB.newest, nil, "and nothing kept")
	rawset(_G, "C_ChatInfo", nil)
	Reset(); Shields()
	Login({ newest = "99.1.0", newestAt = time() }); Advance(9)
	ok(Chat("version 99%.1%.0 is out"), "a client without such messages still says what it knows")
	Reset(); Shields()
	Login(); Advance(9)
	SlashCmdList.AOEFARM("update")
	ok(AoEFarmUpdate.shown and AoEFarmUpdate.title.text:find("newest version is always here"), "without a newer version the box still says where the newest is")
	AoEFarmUpdate:Hide()
	rawset(_G, "IsInGuild", nil); rawset(_G, "GetNumGroupMembers", nil)
	NoErrors("no error around the newer version")
end

do  -- a window that never says it was closed must not keep the ledger shut
	local MAIL, BANK, MERCHANT, AUCTION = 17, 8, 5, 21
	rawset(_G, "Enum", { PlayerInteractionType = { Merchant = MERCHANT, Banker = BANK, MailInfo = MAIL, Auctioneer = AUCTION } })
	rawset(_G, "C_PlayerInteractionManager", { IsInteractingWithNpcOfType = function(kind) return W.at == kind end })
	Reset(); Shields()
	Login()
	Combat(true); Combat(false); Advance(10)
	local s = AoEFarmCharDB.session
	local function Coins(n) W.money = W.money + n; Fire("PLAYER_MONEY"); Advance(0.3) end
	W.at = MAIL; Fire("MAIL_SHOW")
	Coins(50000); Advance(5); Coins(50000)
	eq(s.coin, 0, "money from the mailbox is no loot, however long it is open")
	W.at = nil; Advance(1)                              -- walked away: this client sends no MAIL_CLOSED
	Coins(30000)
	eq(s.coin, 0, "nor right after walking away")
	Advance(3); Coins(700)
	eq(s.coin, 700, "but then loot counts again, without the closing event")
	Put(0, 3, 206, 20); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
	eq(s.items[206], 20, "items as well")
	eq(AoEFarmDB.diag.windows["MAIL_SHOW asked"], 1, "and it is noted that the mailbox closed without saying so")
	W.at = BANK; Fire("BANKFRAME_OPENED"); Advance(0.3)
	W.at = nil; Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANK)
	eq(AoEFarmDB.diag.windows["BANKFRAME_OPENED hidden"], 1, "the game's word that the bank was left closes it")
	Advance(3); Coins(300)
	eq(s.coin, 1000, "and loot counts after it")
	W.at = nil; Fire("MERCHANT_SHOW"); Advance(30)     -- a merchant the game does not call one
	Coins(8000)
	eq(s.coin, 1000, "a merchant window is believed until it closes: selling is never loot")
	Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", MAIL); Coins(8000)
	eq(s.coin, 1000, "another window's end does not close it")
	Fire("MERCHANT_CLOSED"); Advance(3); Coins(50)
	eq(s.coin, 1050, "after it closed loot counts")
	eq(AoEFarmDB.diag.windows["MERCHANT_SHOW closed"], 1, "a window closed by its own event is noted as that")
	Fire("AUCTION_HOUSE_SHOW"); Advance(1)
	Fire("PLAYER_ENTERING_WORLD", false, false); Advance(6); Coins(25)
	eq(s.coin, 1075, "no window survives a loading screen")
	rawset(_G, "issecretvalue", function(v) return v == "secret" end)
	W.at = MAIL; Fire("MAIL_SHOW"); Advance(1)
	local real = C_PlayerInteractionManager.IsInteractingWithNpcOfType
	C_PlayerInteractionManager.IsInteractingWithNpcOfType = function() return "secret" end
	Advance(10); Coins(4000)
	eq(s.coin, 1075, "an answer the game keeps to itself leaves the mailbox open")
	C_PlayerInteractionManager.IsInteractingWithNpcOfType = real
	W.at = nil; Advance(4); Coins(5)
	eq(s.coin, 1080, "and a plain no closes it")
	rawset(_G, "issecretvalue", nil); rawset(_G, "Enum", nil); rawset(_G, "C_PlayerInteractionManager", nil)
	NoErrors("no error around windows that close without a word")
end

do  -- dungeon runs: five an hour, and what each brought
	local function Zone(inside) W.inside = inside; Fire("PLAYER_ENTERING_WORLD", false, false) end
	Reset(); Shields()
	Login()
	local A = AoEFarm
	local rb = A.ResetButton
	Advance(6)
	eq(select(1, A.Loot.Runs()), 0, "no dungeon run to begin with")
	Zone(true)
	ok(Chat("1 of 5 dungeon runs this hour"), "walking into a dungeon counts a run and says so")
	Advance(6)                                      -- past the loading screen, where nothing counts as loot
	Combat(true); Combat(false)
	W.money = W.money + 50000; Fire("PLAYER_MONEY"); Advance(300)
	Zone(false)
	ok(Chat("that run: 5"), "walking out says what the run brought")
	ok(rb.shown and rb.count.text:find("1 of 5"), "the reset button shows the runs of the hour  (" .. tostring(rb.count.text) .. ")")
	Zone(true)
	eq(select(1, A.Loot.Runs()), 1, "back in without a reset: the same run")
	Advance(6)
	W.money = W.money + 10000; Fire("PLAYER_MONEY"); Advance(60)
	Zone(false)
	eq(AoEFarmCharDB.session.runs.n, 1, "still one run in the session")
	eq(AoEFarmCharDB.session.runs.g, 60000, "which brought 6g in all")
	rb.scripts.OnClick(rb, "LeftButton")
	Zone(true)
	eq(select(1, A.Loot.Runs()), 2, "after a reset it is a new run")
	Advance(6)
	W.money = W.money + 20000; Fire("PLAYER_MONEY"); Advance(120)
	Zone(false)
	eq(AoEFarmCharDB.session.runs.n, 2, "two runs in the session")
	eq(AoEFarmCharDB.session.runs.lastG, 20000, "the second brought 2g")
	ok(Chat("2 runs, on average 4"), "and the chat line gives the average")
	Fire("CHAT_MSG_SYSTEM", "Scarlet Monastery has been reset.")       -- reset by other means
	Zone(true)
	eq(select(1, A.Loot.Runs()), 3, "a reset by other means is seen in the system message")
	Zone(false)
	W.map = 229; Zone(true)
	eq(select(1, A.Loot.Runs()), 4, "another dungeon is a new run without a reset")
	Zone(false)
	Advance(31 * 60)
	Zone(true)
	eq(select(1, A.Loot.Runs()), 5, "and so is the same one after half an hour outside")
	ok(Chat("5 of 5 dungeon runs this hour, the next is free in 0:"), "the fifth says that it is the last, and when the next is free")
	SlashCmdList.AOEFARM(""); Advance(1)
	ok(AoEFarmWindow.sub.text:find("5 of 5 dungeon runs"), "the overview shows the runs of the hour")
	eq(AoEFarmWindow.sessionCard.height, 138, "on a line of its own")
	AoEFarmWindow.ShowPage("loot"); Advance(1)
	ok(AoEFarmWindow.lootRuns.text:find("2 dungeon runs: on average"), "the loot page shows what the runs brought  (" .. tostring(AoEFarmWindow.lootRuns.text) .. ")")
	ok(AoEFarmWindow.lootRuns.text:find("\nthe last"), "wider than the card: the last run goes on a second line, nothing is cut off")
	ok(AoEFarmWindow.lootSub.text:find("\n= "), "and so does the sum of the line above")
	local wideTop = AoEFarmWindow.lootRows[1].point[3]
	W.wide = 1; AoEFarmWindow.ShowPage("loot"); Advance(1)          -- a font narrow enough for one line
	ok(AoEFarmWindow.lootRuns.text:find("   %-   the last") and not AoEFarmWindow.lootRuns.text:find("\n"), "narrow enough: the runs on one line")
	ok(AoEFarmWindow.lootSub.text:find(" = ") and not AoEFarmWindow.lootSub.text:find("\n"), "and the line above")
	eq(AoEFarmWindow.lootRows[1].point[3], -126, "then the list begins where it always did")
	eq(wideTop, -126 - 2 * 14, "and two second lines move it down by their height")
	W.wide = nil; AoEFarmWindow.ShowPage("loot"); Advance(1)
	AoEFarmDB.runGold = false; Advance(1)
	eq(AoEFarmWindow.lootRuns.text, "", "switched off: not shown")
	eq(AoEFarmWindow.lootRows[1].point[3], -108 - 14, "and its room is given back")
	AoEFarmDB.runGold = true
	AoEFarmWindow.ShowPage("overview")
	local said = #W.chat
	Zone(false)
	ok(W.chat[#W.chat]:find("the next is free in 0:") and #W.chat > said, "walking out of the fifth says it once more")
	local n, free = A.Loot.Runs()
	ok(n == 5 and free and free > 0 and free <= 3600, "which is when the oldest run of the hour falls out  (" .. tostring(free) .. ")")
	Advance(free + 1)
	eq(select(1, A.Loot.Runs()), 4, "then one is free again")
	Advance(3600)
	eq(select(1, A.Loot.Runs()), 0, "an hour after the last one was left, none counts")
	AoEFarmDB.countRuns = false; Advance(1)
	ok(not AoEFarmWindow.sub.text:find("dungeon runs"), "switched off: no line on the overview")
	eq(AoEFarmWindow.sessionCard.height, 120, "and the card is as small as before")
	local chatBefore = #W.chat
	Zone(true)
	for i = chatBefore + 1, #W.chat do ok(not W.chat[i]:find("dungeon runs"), "nor a chat line") end
	eq(select(1, A.Loot.Runs()), 1, "the run is still noted, so the number is right when switched on again")
	SlashCmdList.AOEFARM("")
	AoEFarmDB.countRuns = true
	Zone(false); Advance(3700)
	Zone(true); Advance(6)
	Combat(true); Combat(false)
	W.money = W.money + 5000; Fire("PLAYER_MONEY"); Advance(10)
	W.grouped, W.leader = true, true
	Zone(false)
	rb.scripts.OnClick(rb, "LeftButton")            -- in a group the reset can fail: only the game's line counts
	Zone(true)
	eq(select(1, A.Loot.Runs()), 1, "in a group a reset click alone makes no new run")
	W.grouped, W.leader = false, false
	W.wing = 304; Zone(false); Zone(true)
	eq(select(1, A.Loot.Runs()), 1, "the same wing, now that its map is known: the same run")
	W.wing = 305; Zone(false); Zone(true)
	eq(select(1, A.Loot.Runs()), 2, "another wing of the same dungeon is a new run")
	local said = #W.chat
	W.dead = true; Zone(false)                      -- died inside and released
	for i = said + 1, #W.chat do ok(not W.chat[i]:find("that run"), "a ghost leaving is no end of the run") end
	W.dead = false; Zone(true)
	eq(select(1, A.Loot.Runs()), 2, "and walking back in goes on with it")
	NoErrors("no error around dungeon runs")
end

do  -- the keep list
	Reset(); Shields(); Put(0, 3, 200, 3); Put(0, 4, 201, 1); Put(1, 2, 206, 20); Put(0, 5, 207, 1)
	Login()
	local A = AoEFarm
	eq(A.S.cheap[1] and A.S.cheap[1].id, 200, "the cheapest stack is the linen")
	eq(#A.S.zero, 1, "and one stack has no vendor price")
	A.Loot.Keep(200, true)
	ok(Chat("Linen Cloth.*on the keep list"), "an item is put on the keep list, with a chat line")
	eq(A.S.cheap[1] and A.S.cheap[1].id, 201, "and is no longer among the cheapest")
	SlashCmdList.AOEFARM("keep item:207")
	eq(#A.S.zero, 0, "/aoe keep with an item does the same for what has no vendor price")
	SlashCmdList.AOEFARM("keep item:207")
	eq(#A.S.zero, 1, "and once more takes it off")
	SlashCmdList.AOEFARM("keep")
	ok(AoEFarmWindow.shown and AoEFarmWindow.page == "bags", "/aoe keep opens the Bags page")
	Advance(1)
	local row = AoEFarmWindow.keepRows[1]
	ok(row.shown and row.name.text:find("Linen Cloth"), "which lists what is kept")
	ok(not AoEFarmWindow.keepRows[2].shown, "and nothing else")
	ok(AoEFarmWindow.height > 300 and AoEFarmWindow.height < 700, "the Bags page fits a small screen, 768 high (" .. tostring(AoEFarmWindow.height) .. ")")
	row.scripts.OnMouseUp(row)
	eq(AoEFarmDB.keep[200], nil, "a click on a kept item takes it off")
	eq(A.S.cheap[1] and A.S.cheap[1].id, 200, "and it is marked again")
	W.cursor = { bag = 1, slot = 2 }                 -- the player drags the Runecloth onto the box
	AoEFarmWindow.keepDrop.scripts.OnReceiveDrag(AoEFarmWindow.keepDrop)
	eq(AoEFarmDB.keep[206], true, "an item dropped on the box is kept")
	eq(W.cursor, nil, "and goes back to its place")
	ok(W.bags[1].items[2] and W.bags[1].items[2].id == 206, "untouched")
	AoEFarmWindow.ShowPage("overview"); Advance(1)
	local cheapRow = AoEFarmWindow.cheapRows[1]
	cheapRow.scripts.OnMouseUp(cheapRow)
	eq(AoEFarmDB.keep[200], true, "a click on a stack under Cheapest in the bags keeps it")
	SlashCmdList.AOEFARM("")
	local keptDB = AoEFarmDB
	Login(keptDB)
	eq(AoEFarm.S.cheap[1] and AoEFarm.S.cheap[1].id, 201, "the keep list survives a reload")
	NoErrors("no error around the keep list")
end

do  -- selling junk
	Reset(); Shields()
	Put(0, 3, 201, 2); Put(0, 4, 208, 1); Put(0, 5, 200, 3); Put(0, 6, 201, 1, { bound = true }); Put(0, 7, 207, 1)
	Login()
	local A = AoEFarm
	eq(#A.S.junk, 2, "two grey stacks a merchant pays for")
	Combat(true); Combat(false)
	W.money = W.money + 1000; Fire("PLAYER_MONEY"); Advance(0.3)
	local s = AoEFarmCharDB.session
	local worth = s.now
	Merchant(true); Advance(2)
	eq(#W.sold, 0, "switched off to begin with: a merchant window sells nothing")
	SlashCmdList.AOEFARM("sell"); Advance(2)
	eq(#W.sold, 2, "/aoe sell sells the grey stacks")
	ok(Chat("sold 2 junk stacks for 2"), "and says what they brought")
	ok(W.bags[0].items[5] and W.bags[0].items[6] and W.bags[0].items[7], "nothing else is sold: not white, not bound, not without a price")
	eq(W.bags[0].items[1] and W.bags[0].items[1].id, 100, "and no shield")
	Merchant(false); Advance(3)
	eq(s.now, worth, "selling changes nothing in the ledger")
	SlashCmdList.AOEFARM("sell")
	ok(Chat("needs an open merchant window"), "without a merchant window it says what it needs")
	AoEFarmDB.sellJunk = true
	Put(0, 3, 201, 5); Put(0, 4, 208, 2); Fire("BAG_UPDATE_DELAYED"); Advance(6)
	A.Loot.Keep(208, true)
	Merchant(true); Advance(2)
	eq(#W.sold, 3, "switched on: the merchant window sells the junk by itself")
	ok(W.bags[0].items[4] and W.bags[0].items[4].id == 208, "but nothing from the keep list")
	Merchant(false); Advance(3)
	A.Loot.Keep(208, false)
	Combat(true)
	Merchant(true); Advance(2)
	eq(#W.sold, 3, "nothing is sold in a fight")
	Merchant(false); Combat(false); Advance(3)
	SlashCmdList.AOEFARM("off"); Advance(0.5)
	Merchant(true); Advance(2)
	eq(#W.sold, 3, "nor while the addon is switched off")
	Merchant(false); Advance(3)
	SlashCmdList.AOEFARM("on"); Advance(0.5)
	SlashCmdList.AOEFARM("keep"); Advance(1)
	ok(AoEFarmWindow.junkNote.text:find("1 junk stack in the bags"), "the Bags page says how much junk there is  (" .. tostring(AoEFarmWindow.junkNote.text) .. ")")
	SlashCmdList.AOEFARM("")
	NoErrors("no error around selling junk")
end

do  -- destroying from the bags: an x on the item under the mouse, and the typed word filled in
	Reset(); Shields(); Put(0, 3, 200, 3); Put(0, 4, 201, 1); Put(1, 2, 206, 20)
	EUI_MainBagFrame = nil
	Login()
	local A, M = AoEFarm, AoEFarm.MARK
	local bagFrame = NewWidget("Frame", "EUI_MainBagFrame", UIParent)
	local child = NewWidget("Frame", nil, NewWidget("ScrollFrame", nil, bagFrame))   -- nested as in EllesmereUIBags
	local function Button(bag, slot, under)
		local holder = NewWidget("Frame", nil, under or child); holder.id = bag
		local b = NewWidget("ItemButton", nil, holder); b.id = slot
		return b
	end
	local linen, fang, cloth, empty = Button(0, 3), Button(0, 4), Button(1, 2), Button(0, 8)
	local function Look(at) W.focus = at; M.watch.scripts.OnUpdate(M.watch, 0.1) end    -- the mouse goes there
	local function ClickX() M.x.scripts.OnClick(M.x, "LeftButton") end
	ok(M.watch.shown, "the mouse is followed while the switch is on")
	ok(AoEFarmDB.destroyX and AoEFarmDB.fillDelete, "both helpers are on to begin with")
	Look(linen)
	ok(M.x.shown and M.x.parent == linen, "the bag item under the mouse gets an x")
	ok(not M.ask.shown, "nothing is said or asked yet")
	Look(M.x); M.x.scripts.OnEnter(M.x)
	ok(M.x.shown and M.x.parent == linen, "the x stays while the mouse is on it")
	ok(M.ask.shown and M.words.text:find("Destroy %[Linen Cloth%]#200 x3") and M.words.text:find("it asks first", 1, true), "and says what a click does")
	ClickX()
	ok(W.bags[0].items[3], "the first click only asks")
	ok(M.words.text:find("Destroy %[Linen Cloth%]#200 x3%?") and M.words.text:find("Click the x again", 1, true), "for that stack, and says how to answer")
	eq(W.pickups or 0, 0, "nothing was picked up for the question")
	ClickX()
	ok(W.bags[0].items[3], "a double click is no answer")
	Advance(1); Look(M.x)
	ClickX()
	eq(W.bags[0].items[3], nil, "the second click destroys the stack")
	eq(W.deleted[1], 200, "that one and no other")
	eq(#W.deleted, 1, "one stack")
	eq(W.cursor, nil, "nothing is left in the hand")
	Advance(1)
	ok(Chat("destroyed %[Linen Cloth%]#200 x3"), "chat says what went")
	ok(not M.x.shown and not M.ask.shown, "the x and the question are gone with it")
	eq(AoEFarmDB.diag.destroy.ok, 1, "it is noted")

	Look(fang); Look(M.x); ClickX()
	ok(M.ask.shown, "the question for another stack")
	Look(cloth)
	ok(M.x.parent == cloth and not M.ask.shown, "moving to another item withdraws it")
	Advance(1); Look(M.x); ClickX()
	ok(W.bags[1].items[2] and W.bags[0].items[4], "and the next click asks anew")
	Look(nil)
	ok(not M.x.shown and not M.ask.shown, "the mouse away from the bags: no x, no question")
	Look(fang); Look(M.x); ClickX()
	Advance(7); Look(M.x)
	ok(M.x.shown and not M.words.text:find("again", 1, true), "a question nobody answers is withdrawn after a few seconds")
	ClickX()
	ok(W.bags[0].items[4], "so the click after that asks again")
	Look(nil)

	Look(empty)
	ok(not M.x.shown, "an empty slot gets no x")
	local doll = Button(0, 4, NewWidget("Frame", nil, UIParent))      -- an item button that is no bag button
	Look(doll)
	ok(not M.x.shown, "nor does an item button outside the bag windows")
	A.Loot.Keep(201, true)
	Look(fang)
	ok(not M.x.shown, "nor what is on the keep list")
	A.Loot.Keep(201, false)
	W.bags[0].items[4].locked = true; Look(fang)
	ok(not M.x.shown, "nor a locked stack")
	W.bags[0].items[4].locked = nil
	W.cursor = { bag = 0, slot = 4 }; Look(cloth)
	ok(not M.x.shown, "nor anything while the hand holds an item")
	W.cursor = nil
	Combat(true); Look(cloth)
	ok(not M.x.shown, "and none in a fight")
	Combat(false)

	local picked = W.pickups or 0
	Look(cloth); Look(M.x); ClickX(); Advance(1)
	W.bags[1].items[2].count = 19                    -- the stack changes between question and answer
	ClickX(); Advance(1)
	ok(W.bags[1].items[2] and Chat("did not destroy %[Runecloth%]#206 x20: that bag slot has changed"), "a stack that changed after the question stays, and chat says why")
	eq(W.pickups or 0, picked, "it was not even picked up")
	W.noDelete = true                                -- a game that does not let it be destroyed
	Look(cloth); Look(M.x); ClickX(); Advance(1); ClickX(); Advance(0.3)
	ok(not Chat("the game refused"), "nothing is said before the game had its time")
	Advance(2)
	ok(W.bags[1].items[2] and W.bags[1].items[2].count == 19, "what the game refuses to destroy is still there")
	eq(W.cursor, nil, "and back in its place, not in the hand")
	eq(AoEFarmDB.diag.destroy.hand, true, "that it stayed in the hand is noted")
	ok(Chat("did not destroy %[Runecloth%]#206 x19: the game refused"), "chat says so")
	eq(AoEFarmDB.diag.destroy.why, "the game refused", "and it is noted")
	W.noDelete = false
	eq(#W.deleted, 1, "nothing else was destroyed in all of that")

	AoEFarmDB.destroyX = false
	Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
	ok(not M.watch.shown, "the x has its own switch: off, the mouse is not followed")
	W.focus = cloth; M.Hover()
	ok(not M.x.shown, "and no x shows")
	AoEFarmDB.destroyX = true
	Fire("BAG_UPDATE_DELAYED"); Advance(0.5)
	Look(cloth)
	ok(M.watch.shown and M.x.shown, "on again: it is back")
	SlashCmdList.AOEFARM("off"); Advance(0.5)
	ok(not M.watch.shown and not M.x.shown, "the whole addon off: no x")
	SlashCmdList.AOEFARM("on"); Advance(0.5)

	-- the word the game wants typed before a rare item is destroyed
	ok(HOOKS.StaticPopup_Show, "the game's question windows are watched")
	local box = NewWidget("EditBox"); box.text = ""
	W.popup = { which = "DELETE_GOOD_ITEM", editBox = box }
	HOOKS.StaticPopup_Show("DELETE_GOOD_ITEM")
	eq(box.text, "DELETE", "the word is filled in when the game asks for it")
	box.text = ""
	W.popup = { which = "DELETE_GOOD_QUEST_ITEM", GetEditBox = function() return box end }   -- as newer clients hand the box out
	HOOKS.StaticPopup_Show("DELETE_GOOD_QUEST_ITEM")
	eq(box.text, "DELETE", "for a rare quest item as well")
	box.text = ""
	W.popup = { which = "DELETE_ITEM", editBox = box }
	HOOKS.StaticPopup_Show("DELETE_ITEM")
	eq(box.text, "", "no other question window is written to")
	W.popup = { which = "DELETE_GOOD_ITEM", editBox = box }
	AoEFarmDB.fillDelete = false
	HOOKS.StaticPopup_Show("DELETE_GOOD_ITEM")
	eq(box.text, "", "it has its own switch")
	AoEFarmDB.fillDelete = true
	SlashCmdList.AOEFARM("off"); Advance(0.5)
	HOOKS.StaticPopup_Show("DELETE_GOOD_ITEM")
	eq(box.text, "", "and the whole addon off means off")
	SlashCmdList.AOEFARM("on"); Advance(0.5)
	W.popup = nil
	HOOKS.StaticPopup_Show("DELETE_GOOD_ITEM")
	eq(#W.deleted, 1, "filling in never destroys anything")

	SlashCmdList.AOEFARM("keep"); Advance(1)
	ok(AoEFarmWindow.height > 300 and AoEFarmWindow.height < 720, "the Bags page with its new card still fits (" .. tostring(AoEFarmWindow.height) .. ")")
	SlashCmdList.AOEFARM("")
	NoErrors("no error around destroying")
end

do  -- destroying, the rest: what never gets an x, the worth, the corner, no question for junk, the ledger, the Overview
	Reset(); Shields()
	Put(0, 3, 200, 3); Put(0, 4, 201, 2); Put(0, 5, 6948, 1); Put(0, 6, 207, 1); Put(0, 7, 203, 1); Put(1, 2, 206, 20)
	Put(1, 4, 102, 1, { cur = 80, max = 80 })
	EUI_MainBagFrame = nil
	Login()
	local A, M = AoEFarm, AoEFarm.MARK
	local bagFrame = NewWidget("Frame", "EUI_MainBagFrame", UIParent)
	local function Button(bag, slot)
		local holder = NewWidget("Frame", nil, bagFrame); holder.id = bag
		local b = NewWidget("ItemButton", nil, holder); b.id = slot
		return b
	end
	local function Look(at) W.focus = at; M.watch.scripts.OnUpdate(M.watch, 0.1) end
	local function ClickX() M.x.scripts.OnClick(M.x, "LeftButton") end
	local function Words() Look(M.x); M.x.scripts.OnEnter(M.x); return M.words.text end
	local linen, fang, stone, shard, quest = Button(0, 3), Button(0, 4), Button(0, 5), Button(0, 6), Button(0, 7)
	local cloth, spare, loose = Button(1, 2), Button(0, 2), Button(1, 4)
	Look(stone)
	ok(not M.x.shown, "the hearthstone gets no x")
	Look(spare)
	ok(not M.x.shown, "nor a spare shield")
	Look(loose)
	ok(M.x.shown, "a shield that is not bound to you is loot like any other")
	Look(cloth)
	eq(M.x.point[1], "TOPRIGHT", "the x sits top right to begin with")
	ok(Words():find("Worth") and M.words.text:find("at a vendor"), "the question says what a vendor would pay  (" .. tostring(M.words.text) .. ")")
	Look(shard)
	ok(Words():find("A vendor pays nothing for it"), "or that he pays nothing")
	Look(quest)
	ok(Words():find("A quest item"), "and that it is a quest item")
	AoEFarmDB.xCorner = "BOTTOMLEFT"; M.Off()
	Look(cloth)
	eq(M.x.point[1], "BOTTOMLEFT", "the corner can be chosen")
	AoEFarmDB.xCorner = "nonsense"; M.Off()
	Look(cloth)
	eq(M.x.point[1], "TOPRIGHT", "anything else is top right")
	AoEFarmDB.xCorner = "TOPRIGHT"

	-- no question for junk: its own switch, off to begin with
	ok(AoEFarmDB.destroyQuick == false, "grey items are asked about to begin with")
	Look(fang); Look(M.x); ClickX(); Advance(1)
	ok(W.bags[0].items[4], "so the first click on a grey item only asks")
	Look(nil)
	AoEFarmDB.destroyQuick = true
	Look(fang)
	ok(Words():find("gone at once"), "switched on, the x says that it will not ask")
	ClickX(); Advance(1)
	eq(W.bags[0].items[4], nil, "and the first click destroys a grey item")
	Look(shard); Look(M.x); ClickX(); Advance(1)
	eq(W.bags[0].items[6], nil, "and a common one a vendor pays nothing for")
	Look(linen); Look(M.x); ClickX(); Advance(1)
	ok(W.bags[0].items[3], "what a vendor pays for is still asked about")
	Look(nil)
	Look(quest); Look(M.x); ClickX(); Advance(1)
	ok(W.bags[0].items[7], "and so is a quest item")
	Look(nil)
	AoEFarmDB.destroyQuick = false

	-- what is destroyed by the x was no income
	Combat(true); Combat(false)
	Put(1, 5, 206, 10); Put(1, 6, 201, 4); Fire("BAG_UPDATE_DELAYED"); Advance(0.3)
	local s = AoEFarmCharDB.session
	eq(s.items[206], 10, "ten Runecloth looted")
	eq(s.now, 10 * 400 + 4 * 80, "the session is worth them and the fangs")
	local runes, fangs = Button(1, 5), Button(1, 6)
	Look(runes); Look(M.x); ClickX(); Advance(1); ClickX(); Advance(1)
	eq(W.bags[1].items[5], nil, "the looted stack is destroyed")
	eq(s.items[206], nil, "and comes off what the session looted")
	eq(s.now, 4 * 80, "and off what it is worth")
	Look(cloth); Look(M.x); ClickX(); Advance(1); ClickX(); Advance(1)
	eq(W.bags[1].items[2], nil, "a stack from before the session is destroyed as well")
	eq(s.now, 4 * 80, "but nothing comes off for it")

	-- the x on the Overview's rows
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("overview"); Advance(1)
	local row = AoEFarmWindow.cheapRows[1]
	eq(row.id, 200, "the cheapest stack is the linen")
	ok(row.x.shown, "its row has an x")
	row.x.scripts.OnClick(row.x, "LeftButton")
	ok(W.bags[0].items[3] and row.value.text:find("destroy%?"), "the first click asks, in the row  (" .. tostring(row.value.text) .. ")")
	row.x.scripts.OnClick(row.x, "LeftButton")
	ok(W.bags[0].items[3], "a double click is no answer")
	Advance(1)
	row.x.scripts.OnClick(row.x, "LeftButton"); Advance(1)
	eq(W.bags[0].items[3], nil, "the second click destroys the stack")
	ok(Chat("destroyed %[Linen Cloth%]#200 x3"), "and chat says so")
	row = AoEFarmWindow.cheapRows[1]
	ok(row.id ~= 200 and not row.value.text:find("destroy"), "the rows move up, nothing is asked")
	local nextID, nextBag, nextSlot = row.id, row.bag, row.slot
	row.x.scripts.OnClick(row.x, "LeftButton"); Advance(7)
	ok(not row.value.text:find("destroy"), "a question nobody answers is withdrawn")
	row.x.scripts.OnClick(row.x, "LeftButton"); Advance(1)
	ok(W.bags[nextBag].items[nextSlot] and W.bags[nextBag].items[nextSlot].id == nextID, "so the next click asks anew")
	Advance(7)
	Combat(true)
	row.x.scripts.OnClick(row.x, "LeftButton")
	ok(Chat("not in a fight") and not row.value.text:find("destroy"), "in a fight the x of a row says why not")
	Combat(false); Advance(1)
	AoEFarmDB.destroyX = false
	AoEFarmWindow.ShowPage("overview"); Advance(1)
	ok(not row.x.shown, "the switch for the x takes it off the rows as well")
	local before = #W.deleted
	row.x.scripts.OnClick(row.x, "LeftButton"); Advance(1); row.x.scripts.OnClick(row.x, "LeftButton"); Advance(1)
	eq(#W.deleted, before, "and a click that still arrives does nothing")
	AoEFarmDB.destroyX = true
	SlashCmdList.AOEFARM("")
	NoErrors("no error around the rest of destroying")
end

do  -- another bag addon: its buttons are built on the game's bag button
	Reset(); Shields(); Put(0, 3, 200, 3); Put(0, 4, 201, 1)
	EUI_MainBagFrame = nil
	Login()
	local A, M = AoEFarm, AoEFarm.MARK
	local other = NewWidget("Frame", nil, UIParent)
	local section = NewWidget("Frame", nil, NewWidget("Frame", nil, other))
	local function Theirs(bag, slot, icon)
		local b = NewWidget("ItemButton", nil, section); b.id = slot
		b.GetBagID = function() return bag end
		b.GetSlotAndBagID = function() return slot, bag end
		b.icon = { GetTexture = function() return icon or 134400 end }
		return b
	end
	local linen, fang, wrong, bank = Theirs(0, 3), Theirs(0, 4), Theirs(0, 4, 999), Theirs(7, 1)
	local doll = NewWidget("ItemButton", nil, NewWidget("Frame", nil, UIParent)); doll.id = 3     -- the character's: no bag button
	local function Look(at) W.focus = at; M.watch.scripts.OnUpdate(M.watch, 0.1) end
	ok(not M.marks[linen], "not marked before it is found")
	W.now = W.now + 60; Fire("BAG_UPDATE_DELAYED"); Advance(1)
	ok(M.roots[other], "the window of another bag addon is found by its bag buttons")
	ok(M.marks[linen] and M.marks[linen].shown, "and its cheapest stack is marked")
	ok(not M.marks[wrong], "a button that shows something else than its slot holds is left alone")
	ok(not M.marks[doll] and not M.marks[bank], "and so are the character's and the bank's")
	Look(fang)
	ok(M.x.shown and M.x.parent == fang, "the x works there as well")
	Look(wrong)
	ok(not M.x.shown, "but not on a button whose picture is not that slot's")
	Look(doll)
	ok(not M.x.shown, "nor on an item button that is no bag button")
	Look(bank)
	ok(not M.x.shown, "nor on the bank")
	Look(nil)
	NoErrors("no error with another bag addon")
end

do  -- the merchant: what counts as junk, and repairing
	Reset(); Shields()
	Put(0, 3, 201, 2); Put(0, 4, 209, 1); Put(0, 5, 204, 1); Put(0, 6, 210, 1); Put(0, 7, 202, 5); Put(0, 8, 211, 1)
	Put(1, 1, 209, 1, { bound = true }); Put(1, 2, 200, 3)
	Login()
	local A = AoEFarm
	eq(AoEFarmDB.sellQuality, 0, "junk is grey to begin with")
	eq(#A.S.junk, 1, "one grey stack")
	AoEFarmDB.sellQuality = 2; Fire("BAG_UPDATE_DELAYED"); Advance(1)
	eq(#A.S.junk, 4, "up to green: the fangs, the dagger, the cloth and the green sword")
	A.Loot.Keep(200, true)
	Merchant(true); Advance(1)
	SlashCmdList.AOEFARM("sell"); Advance(3)
	eq(#W.sold, 3, "they are sold")
	ok(Chat("sold 3 stacks for"), "and chat says so, without calling them junk")
	ok(W.bags[0].items[6] and W.bags[0].items[8], "nothing above the chosen quality")
	ok(W.bags[0].items[7], "no potion: what you use is never sold")
	ok(W.bags[1].items[1], "nothing bound")
	ok(W.bags[1].items[2], "nothing from the keep list")
	eq(W.bags[0].items[1] and W.bags[0].items[1].id, 100, "and no shield")
	AoEFarmDB.sellQuality = 3; Fire("BAG_UPDATE_DELAYED"); Advance(1)
	SlashCmdList.AOEFARM("sell"); Advance(3)
	ok(not W.bags[0].items[6] and W.bags[0].items[8], "up to blue sells the ring, never the epic")
	AoEFarmDB.sellQuality = 9; Fire("BAG_UPDATE_DELAYED"); Advance(1)
	eq(#A.S.junk, 0, "a setting that makes no sense sells grey only")
	Merchant(false); Advance(3)
	A.Loot.Keep(200, false)

	-- repairing: its own switch, off to begin with
	ok(AoEFarmDB.autoRepair == false, "repairing is off to begin with")
	W.repairCost = 3000
	Merchant(true); Advance(1)
	eq(W.repaired, 0, "so a merchant window repairs nothing")
	Merchant(false); Advance(3)
	AoEFarmDB.autoRepair = true
	local money = W.money
	Combat(true); Combat(false)
	Merchant(true); Advance(1)
	eq(W.repaired, 3000, "switched on: everything is repaired")
	eq(W.money, money - 3000, "from your own gold")
	ok(Chat("repaired everything for"), "and chat says for how much")
	eq(AoEFarmCharDB.session.repair, 3000, "the bill counts as a repair of the session")
	Merchant(false); Advance(3)
	W.repairCost = 0
	W.chat = {}
	Merchant(true); Advance(1)
	ok(not Chat("repair"), "nothing to repair: nothing is said")
	Merchant(false); Advance(3)
	W.repairCost = 2000; W.noRepair = true
	Merchant(true); Advance(1)
	eq(W.repaired, 3000, "a merchant who does not repair is left alone")
	Merchant(false); Advance(3)
	W.noRepair = false; W.money = 500
	Merchant(true); Advance(1)
	eq(W.repaired, 3000, "not enough gold: nothing is repaired")
	ok(Chat("not repaired: it costs"), "and chat says what it would cost")
	Merchant(false); Advance(3)
	-- the junk pays for it
	AoEFarmDB.sellJunk = true; AoEFarmDB.sellQuality = 0
	Put(0, 3, 201, 30); Fire("BAG_UPDATE_DELAYED"); Advance(6)       -- 30 fangs = 24s
	W.chat = {}
	Merchant(true); Advance(3)
	eq(W.repaired, 5000, "gold that does not reach yet: repaired once the junk is sold")
	ok(not Chat("not repaired"), "without complaining first")
	Merchant(false); Advance(3)
	SlashCmdList.AOEFARM("off"); Advance(0.5)
	W.repairCost = 100
	Merchant(true); Advance(1)
	eq(W.repaired, 5000, "the addon switched off repairs nothing")
	Merchant(false); Advance(3)
	SlashCmdList.AOEFARM("on"); Advance(0.5)
	for _, id in ipairs({ 200, 201, 204, 206, 209, 210 }) do A.Loot.Keep(id, true) end
	SlashCmdList.AOEFARM("keep"); Advance(1)
	ok(AoEFarmWindow.keepRows[4].shown and AoEFarmWindow.keepNote.text:find("Mouse wheel"), "a long keep list shows four entries and scrolls")
	ok(AoEFarmWindow.height < 745, "so the Bags page at its tallest fits a small screen, 768 high (" .. tostring(AoEFarmWindow.height) .. ")")
	ok(AoEFarmWindow.junkNote.text:find("Never sold"), "and says what is never sold")
	SlashCmdList.AOEFARM("")
	NoErrors("no error at the merchant")
end

do  -- the bags nearly full, and the sessions before this one
	Reset(); Shields()
	Login()
	local A = AoEFarm
	ok(AoEFarmDB.warnBagsNear and AoEFarmDB.bagsNear == 2, "the warning before the bags are full is on, at two free slots")
	local function Fill(n)                 -- so many ordinary slots stay free
		for bag = 0, 1 do W.bags[bag].items = {} end
		Shields()
		local free = 14 - 3
		for slot = 3, 8 do
			if free > n then Put(0, slot, 200, 1); free = free - 1 end
		end
		for slot = 1, 6 do
			if slot ~= 3 and free > n then Put(1, slot, 200, 1); free = free - 1 end
		end
		Fire("BAG_UPDATE_DELAYED"); Advance(1)
	end
	Fill(3)
	eq(A.S.free, 3, "three slots free")
	eq(A.AlertText(), nil, "no warning yet")
	Fill(2)
	eq(A.AlertText(), "BAGS NEARLY FULL", "two free slots: the warning")
	AoEFarmDB.bagsNear = 1
	eq(A.AlertText(), nil, "the number of slots can be set")
	Fill(1)
	eq(A.AlertText(), "BAGS NEARLY FULL", "then it comes later")
	AoEFarmDB.warnBagsNear = false
	eq(A.AlertText(), nil, "it has its own switch")
	Fill(0)
	eq(A.AlertText(), "BAGS FULL", "BAGS FULL is another warning")
	AoEFarmDB.warnBags = false
	eq(A.AlertText(), nil, "with its own switch")
	AoEFarmDB.warnBagsNear = true
	eq(A.AlertText(), "BAGS FULL", "nearly full includes full")
	AoEFarmDB.warnBags, AoEFarmDB.bagsNear = true, 2
	for bag = 0, 1 do W.bags[bag].items = {} end
	Shields(); Fire("BAG_UPDATE_DELAYED"); Advance(1)

	-- the last sessions
	ok(AoEFarmDB.history, "the last sessions are kept to begin with")
	Combat(true); Combat(false)
	Advance(1800)
	W.money = W.money + 20000; Fire("PLAYER_MONEY"); Advance(0.3)
	SlashCmdList.AOEFARM("new")
	local past = AoEFarmCharDB.past
	ok(past and #past == 1, "a session that ends leaves a line")
	ok(past[1].coin == 20000 and past[1].time >= 1800 and past[1].time < 1810, "with what it brought and how long it took")
	Combat(true); Combat(false); Advance(10)
	SlashCmdList.AOEFARM("new")
	eq(#AoEFarmCharDB.past, 1, "a session that brought nothing leaves none")
	for i = 1, 6 do
		Combat(true); Combat(false); Advance(120)
		W.money = W.money + i * 100; Fire("PLAYER_MONEY"); Advance(0.3)
		SlashCmdList.AOEFARM("new")
	end
	eq(#AoEFarmCharDB.past, 5, "the last five are kept")
	eq(AoEFarmCharDB.past[1].coin, 600, "the newest first")
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("loot"); Advance(1)
	ok(AoEFarmWindow.pastCard.shown and AoEFarmWindow.pastRows[5].shown, "the Loot tab lists them")
	ok(AoEFarmWindow.pastRows[1].text:find("per hour"), "with what they brought per hour  (" .. tostring(AoEFarmWindow.pastRows[1].text) .. ")")
	ok(AoEFarmWindow.height < 700, "and still fits a small screen (" .. tostring(AoEFarmWindow.height) .. ")")
	AoEFarmDB.history = false
	AoEFarmWindow.ShowPage("loot"); Advance(1)
	ok(not AoEFarmWindow.pastCard.shown, "the switch takes the list away")
	Combat(true); Combat(false); Advance(120)
	W.money = W.money + 100; Fire("PLAYER_MONEY"); Advance(0.3)
	SlashCmdList.AOEFARM("new")
	eq(AoEFarmCharDB.past[1].coin, 600, "and nothing is added while it is off")
	AoEFarmDB.history = true
	-- a session that ran out while logged out
	Combat(true); Combat(false); Advance(600)
	W.money = W.money + 4200; Fire("PLAYER_MONEY"); Advance(0.3)
	local db, cdb = AoEFarmDB, AoEFarmCharDB
	W.clock = W.clock + 3 * 3600           -- logged out for three hours
	Login(db, cdb)
	eq(AoEFarmCharDB.session, nil, "a session from hours ago is over at login")
	eq(AoEFarmCharDB.past[1].coin, 4200, "and has left its line")
	ok(AoEFarmCharDB.past[1].time >= 600 and AoEFarmCharDB.past[1].time < 700, "as long as it was played, not as long as it lay  (" .. tostring(AoEFarmCharDB.past[1].time) .. ")")
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("loot"); Advance(1)
	NoErrors("no error around the warnings and the sessions")
end

do  -- the shield swap page with the swap macro and no key
	Reset(); Shields()
	Login({ combatBlocked = "x" })
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("swap"); Advance(1)
	local note = AoEFarmWindow.fightNote
	ok(note.text:find("your swap key") and note.text:find("no swap key yet"), "without key and macro the page asks for a key  (" .. tostring(note.text) .. ")")
	AoEFarm.MakeSwapMacro(); Advance(1)
	AoEFarmWindow.ShowPage("swap"); Advance(1)
	ok(note.text:find("your swap macro") and not note.text:find("your swap key"), "with the swap macro alone it speaks of the macro  (" .. tostring(note.text) .. ")")
	ok(note.text:find("a key is not needed"), "and says that this is enough")
	SlashCmdList.AOEFARM("")
	NoErrors("no error on the shield swap page")
end

do  -- a merchant window in the middle of a fight: no key press sells anything
	Reset(); Shields(); W.blockEquip = true; W.key = "F5"
	Login({ stage = true, combatBlocked = "x" })
	local A = AoEFarm
	Combat(true)
	Wear(3); Advance(2)
	ok(A.Staged(), "the fresh shield lies ready")
	Merchant(true); Advance(1)
	ok(not A.Staged(), "a merchant window opens: the shield is taken out of the ready slot")
	eq(W.bags[1].items[6], nil, "which is empty now")
	eq(A.AlertText(), "SWAP SHIELD - CLOSE THE MERCHANT WINDOW", "and the warning says what to do")
	PressKey(); PressAbility(); Advance(1)
	eq(#W.sold, 0, "key and ability presses sell nothing")
	eq(W.worn[17].cur, 3, "and swap nothing")
	ok(W.merchant, "the merchant window stays open: there was nothing to protect")
	SlashCmdList.AOEFARM("swap")
	ok(Chat("close the merchant window first"), "/aoe swap says the same")
	Advance(2)
	ok(not A.Staged(), "nothing is laid ready while it is open")
	Merchant(false); Advance(2)
	ok(A.Staged(), "the window closes: the shield is laid ready again")
	PressKey(); Advance(1)
	eq(W.worn[17].cur, 100, "and the key puts it on")
	Combat(false); Advance(1)
	NoErrors("no error at a merchant in a fight")

	-- without a ready slot the key has its own list: there the press closes the window first
	Reset(); Shields(); W.blockEquip = true; W.key = "F5"
	Login({ stage = false, combatBlocked = "x" })
	Combat(true)
	Wear(3); Advance(1)
	Merchant(true); Advance(1)
	PressAbility()
	ok(W.merchant, "an ability press that points at nothing leaves the merchant window alone")
	PressKey(); Advance(1)
	ok(not W.merchant, "the swap key closes the merchant window before it acts")
	ok(Chat("closed the merchant window"), "and says so")
	eq(#W.sold, 0, "so nothing is sold")
	eq(W.worn[17].cur, 100, "and the shield is put on")
	Combat(false); Advance(1)

	-- full bags: what lies in the ready slot cannot leave it; an ability press closes the window
	Reset(); Shields(); W.blockEquip = true
	Put(0, 3, 200, 20); Put(0, 4, 200, 20)
	Login({ stage = true, combatBlocked = "x" })
	Combat(true)
	for s = 5, 8 do Put(0, s, 202, 5) end
	for s = 1, 6 do if s ~= 3 then Put(1, s, 202, 5) end end
	Fire("BAG_UPDATE", 1); Fire("BAG_UPDATE_DELAYED"); Advance(2)
	Merchant(true); Advance(1)
	PressAbility(); Advance(1)
	ok(not W.merchant, "full bags: the ability press closes the merchant window")
	eq(#W.sold, 0, "and sells nothing")
	Combat(false); Advance(1)
	NoErrors("no error with full bags at a merchant")
end

do  -- the game refuses both automatic ways (as seen on 2026-12-10): the ability macro takes the next shield once none is sound
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	W.brokenCounts = false                           -- this client does not call a broken shield "worn"
	Login({ stage = true, combatBlocked = "blocked: EquipCursorItem()", stageBlocked = "blocked: PickupContainerItem()" })
	local A = AoEFarm
	A.MakeAbilityMacro("Consecration"); W.cursor = nil
	eq(A.Launch(), nil, "laying ready is refused: no launch slot")
	eq(AoEFarmAuto.attr.aoeworn, "[noworn:Shields] 1", "the ability button asks the game whether a sound shield is on")
	eq(AoEFarmAuto.attr.aoemt1, "/use [combat] 0 1", "and has the list of fresh shields")
	PressAbility()
	eq(#W.used, 0, "outside a fight an ability press does nothing")
	Combat(true)
	PressAbility(); PressAbility(); PressAbility()
	eq(W.worn[17].cur, 50, "in a fight with a sound shield ability presses change nothing")
	Wear(1); Advance(1)
	PressAbility(); PressAbility()
	eq(W.worn[17].cur, 1, "nor with a shield that is nearly worn out: the game still calls it worn")
	eq(A.AlertText(), "SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS", "there the warning asks for the player")
	Wear(0); Advance(1)
	eq(AoEFarmDB.brokenWorn, false, "the shield breaks: noted that the game no longer calls it worn")
	eq(A.AlertText(), "SWAP SHIELD - PRESS YOUR MACRO", "and the warning points at the macro")
	PressAbility(); Advance(1)
	eq(W.worn[17].cur, 100, "the next ability press puts the freshest shield on")
	ok(Chat("shield swapped"), "and the change is announced")
	eq(AoEFarmDB.diag.auto and AoEFarmDB.diag.auto.used, 1, "noted for later")
	PressAbility(); PressAbility(); PressAbility()
	eq(W.worn[17].cur, 100, "more presses change nothing")
	W.worn[17].cur = 0; Fire("UPDATE_INVENTORY_DURABILITY"); Advance(1)
	PressAbility(); Advance(1)
	eq(W.worn[17].id, 101, "that one breaks too: the next of the list")
	W.worn[17].cur = 0; Fire("UPDATE_INVENTORY_DURABILITY"); Advance(1)
	PressAbility(); PressAbility(); PressAbility(); Advance(1)
	eq(W.worn[17].cur, 0, "the list is used up: nothing more, and never the broken ones again")
	eq(#W.used, 0, "nothing else was ever used")
	Combat(false); Advance(2)
	NoErrors("no error with the ability macro's list")

	-- a press that comes before the swap has arrived does not take the next shield as well
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.brokenCounts = false
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	Combat(true)
	Wear(0); Advance(1)
	local b = AoEFarmAuto
	b.inSnippet = true
	b.snippet(b, "LeftButton", true); local first = b.attr.macrotext
	b.snippet(b, "LeftButton", true); local second = b.attr.macrotext
	b.snippet(b, "LeftButton", true); local third = b.attr.macrotext
	b.inSnippet = false
	eq(first, "/use [combat] 0 1", "the first press with a broken shield takes the first of the list")
	eq(second, "", "the press right after it only waits")
	eq(third, "/use [combat] 0 2", "and only the one after that goes on")
	Combat(false); Advance(2)

	-- a client that still calls a broken shield worn: the macro can do nothing, and nothing happens
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.brokenCounts = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	AoEFarm.MakeAbilityMacro("Consecration"); W.cursor = nil
	Combat(true)
	Wear(0); Advance(1)
	eq(AoEFarmDB.brokenWorn, true, "a client that calls a broken shield worn: noted")
	PressAbility(); PressAbility(); PressAbility()
	eq(W.worn[17].cur, 0, "there the ability macro swaps nothing")
	eq(AoEFarm.AlertText(), "SHIELD BROKEN - REPAIR" == nil or "SWAP SHIELD - RIGHT-CLICK IT IN YOUR BAGS", "and the warning asks for the player")
	Combat(false); Advance(2)
	eq(W.worn[17].cur, 100, "after the fight the addon swaps by itself, as always")

	-- a client that does not know the word at all: the list must never be handed to the macro
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.wornUnknown = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	eq(AoEFarmAuto.attr.aoeworn, nil, "the game does not know the condition: the ability button gets no list to go through")
	Combat(true)
	PressAbility(); PressAbility(); PressAbility()
	eq(W.worn[17].cur, 50, "so ability presses never swap a sound shield away")
	Combat(false); Advance(1)
	NoErrors("no error on such clients")
end

do  -- what a press of the swap key in a fight came to is noted, and said when it came to nothing
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"
	Login({ stage = true, combatBlocked = "blocked: EquipCursorItem()", stageBlocked = "blocked: PickupContainerItem()" })
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1)
	eq(W.worn[17].cur, 100, "the swap key puts the fresh shield on")
	local k = AoEFarmDB.diag.key
	eq(k and k.pressed, 1, "the press is noted")
	eq(k and k.ok, 1, "and that it worked")
	eq(k and k.failed, nil, "nothing failed")
	Combat(false); Advance(2)

	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"; W.blockUse = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	Combat(true); Wear(1); Advance(1.5)
	W.chat = {}
	local b = AoEFarmSwapButton
	b.scripts.PreClick(b, "LeftButton", true)
	b.inSnippet = true; b.snippet(b, "LeftButton", true); b.inSnippet = false
	Fire("UI_ERROR_MESSAGE", 50, "You can't do that right now.")
	b.scripts.PostClick(b, "LeftButton", true)
	Advance(1)
	k = AoEFarmDB.diag.key
	eq(k and k.pre, 1, "a game that puts nothing on in a fight: the press is noted as arrived")
	eq(k and k.failed, 1, "and as failed")
	eq(k and k.err, "You can't do that right now.", "with what the game said")
	ok(Chat("The game said: You can't do that right now."), "which the player is told as well")
	eq(k and k.why, "not put on: /use [combat] 0 1 (item 100)", "with what the press ran")
	ok(Chat("the game did not put the shield on"), "and the player is told")
	W.chat = {}
	PressKey(); Advance(1)
	eq(AoEFarmDB.diag.key.failed, 2, "the next failed press is noted too")
	ok(not Chat("did not put the shield on"), "but not said again right away")
	Combat(false); Advance(2)

	Reset(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"       -- no spare shield at all
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1)
	eq(AoEFarmDB.diag.key.why, "no shield in the list", "a press without a fresh shield in the bags is noted as that")
	eq(AoEFarmDB.diag.key.log[1], "1  -> no shield in the list", "and logged with the list index")
	ok(Chat("has no fresh shield for this fight"), "and said")
	Combat(false); Advance(2)

	-- the swap key is an item button from the start: the way that works on WoW Forever 1.60.1
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = false })
	local b = AoEFarmSwapButton
	eq(b.attr.type, "item", "the swap key is an item button, without macro text")
	eq(b.attr.item, nil, "that holds no item outside a fight")
	eq(b.attr.aoemt1, "0 1", "its list names the bag slots")
	eq(AoEFarmAuto.attr.type, "item", "the ability macro's button is one too")
	PressAbility()
	eq(W.outside, 0, "an ability press outside a fight uses no item")
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1)
	eq(W.worn[17].cur, 100, "in a fight the press puts the fresh shield on")
	eq(AoEFarmDB.diag.key.log[#AoEFarmDB.diag.key.log], "- (at once) -> ok", "which is logged")
	eq(AoEFarmDB.keyWay, nil, "and the way stays")
	Combat(false); Advance(2)
	PressKey()
	eq(W.outside, 0, "after the fight the button holds nothing again")
	eq(b.attr.item, nil, "its item is taken away")
	Merchant(true); PressKey(); PressAbility(); Merchant(false)
	eq(#W.sold, 0, "so nothing can be sold at a merchant outside a fight")
	NoErrors("no error with the item button")

	-- a broken shield and the ability macro, with item buttons
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.brokenCounts = false
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = false })
	Combat(true)
	PressAbility(); PressAbility()
	eq(W.worn[17].cur, 50, "a sound shield: ability presses change nothing")
	Wear(0); Advance(1)
	PressAbility(); Advance(1)
	eq(W.worn[17].cur, 100, "a broken one: the next ability press puts the freshest shield on")
	PressAbility(); PressAbility()
	eq(W.worn[17].cur, 100, "and more presses change nothing")
	Combat(false); Advance(2)
	PressAbility()
	eq(W.outside, 0, "outside a fight the ability button uses no item")

	-- a game that does nothing with an item button in a fight: "/use" is next
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"; W.blockItem = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = false })
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1)
	eq(AoEFarmDB.diag.key.why, "not put on: item 0 1 (item 100)", "an item button without effect is noted")
	eq(AoEFarmDB.keyWay, nil, "one press without effect changes nothing yet")
	PressKey(); Advance(1)
	eq(AoEFarmDB.keyWay, 2, "the second does: the next way is taken")
	ok(Chat("tries another way"), "and the player is told")
	eq(W.worn[17].cur, 1, "nothing was put on in that fight")
	Combat(false); Advance(2)
	eq(W.worn[17].cur, 100, "after the fight the addon swaps by itself")
	eq(AoEFarmSwapButton.attr.type, "macro", "the swap key runs macro text now")
	eq(AoEFarmSwapButton.attr.aoemt1, "/use [combat] 0 2", "its list is written with /use")
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1)
	eq(W.worn[17].id, 101, "in the next fight the swap key puts the shield on that way")
	eq(AoEFarmDB.keyRefused, nil, "nothing is called refused")
	Combat(false); Advance(2)

	-- "/use" without effect as well: "/equip"; and with none left it is said once and remembered
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"; W.blockUse = true; W.blockEquipLine = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = 2 })
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1); PressKey(); Advance(1)
	eq(AoEFarmDB.keyWay, 3, "/use without effect: the third way")
	Combat(false); Advance(2)
	eq(AoEFarmSwapButton.attr.aoemt1, "/equip [combat] 0 2", "the list is written with /equip")
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"; W.blockEquipLine = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = 3 })
	Combat(true); Wear(1); Advance(1.5)
	PressKey(); Advance(1); PressKey(); Advance(1)
	eq(AoEFarmDB.keyRefused, true, "no way left: remembered")
	ok(Chat("whatever the way"), "and said")
	Combat(false); Advance(2)

	-- what 1.2.6 and earlier remembered was numbered in another order: it starts anew
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = 3, keyRefused = true, wayV = 1,
		diag = { build = "1.60.1 70938", key = { log = { "1 item 0 4 -> ok" } } } })
	eq(AoEFarmDB.keyWay, nil, "an older record of the way is dropped")
	eq(AoEFarmDB.keyRefused, nil, "with what was called refused")
	eq(AoEFarmDB.diag.key.log, nil, "and the old log")
	eq(AoEFarmSwapButton.attr.type, "item", "so the swap key is an item button")
	local saved = AoEFarmDB
	saved.keyWay = 3
	saved.diag.build = "1.60.0 70001"
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login(saved)
	eq(AoEFarmDB.keyWay, nil, "after a game patch it starts with the item button again")

	-- the swap macro counts as a way to press: the warning names it
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y", keyWay = false })
	AoEFarm.MakeSwapMacro(); W.cursor = nil
	Combat(true); Wear(1); Advance(1.5)
	eq(AoEFarm.AlertText(), "SWAP SHIELD - PRESS YOUR SWAP MACRO", "no swap key, but the swap macro: the warning asks for it")
	PressKey(); Advance(1)
	eq(W.worn[17].cur, 100, "and its press puts the shield on")
	Combat(false); Advance(2)

	-- a game that does not run the button's snippet: the first shield still goes on, and it is noted
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true; W.key = "F5"
	Login({ stage = true, combatBlocked = "x", stageBlocked = "y" })
	eq(AoEFarmSwapButton.attr.macrotext, "/use [combat] 0 1", "the first shield is written into the button before the fight")
	Combat(true); Wear(1); Advance(1.5)
	b = AoEFarmSwapButton
	b.scripts.PreClick(b, "LeftButton", true)
	RunMacro(b.attr.macrotext)                       -- no snippet in between
	b.scripts.PostClick(b, "LeftButton", true)
	Advance(1)
	eq(W.worn[17].cur, 100, "without the snippet a press still puts the first shield on")
	k = AoEFarmDB.diag.key
	eq(k.nosnippet, 1, "and it is noted that the snippet did not run")
	eq(k.ok, 1, "and that the press worked")
	eq(k.log[#k.log], "- (at once) -> ok", "with a log line")
	Combat(false); Advance(2)
	NoErrors("no error noting key presses")
end

do  -- the pages of the window
	Reset(); Shields()
	Login()
	SlashCmdList.AOEFARM(""); AoEFarmWindow.ShowPage("settings"); Advance(1)
	ok(AoEFarmWindow.height < 700, "the settings page still fits a small screen, 768 high (" .. tostring(AoEFarmWindow.height) .. ")")
	AoEFarmWindow.ShowPage("bags"); Advance(1)
	ok(AoEFarmWindow.keepNote.text:find("Nothing on it yet"), "an empty keep list says how to fill it")
	SlashCmdList.AOEFARM("")
	NoErrors("no error on the pages")

	-- the Shield swap page says what the game allows, and its switches with it
	local w = AoEFarmWindow
	SlashCmdList.AOEFARM(""); w.ShowPage("swap"); Advance(1)
	eq(w.autoToggle.label.text, "Swap to the freshest shield automatically", "nothing refused yet: the first switch promises the automatic swap")
	eq(rawget(w, "retry"), nil, "the button to try again is gone")
	SlashCmdList.AOEFARM("")
	Reset(); Shields(); W.blockEquip = true; W.blockPickup = true
	Login({ stage = true, combatBlocked = "blocked: EquipCursorItem()", stageBlocked = "blocked: PickupContainerItem()" })
	SlashCmdList.AOEFARM(""); w = AoEFarmWindow
	w.ShowPage("swap"); Advance(1)
	eq(w.autoToggle.label.text, "Swap automatically outside a fight, warn in one", "the game refuses it in a fight: the switch says so")
	ok(w.fightNote.text:find("You have no swap key yet: pick one above", 1, true), "and the note asks for a swap key")
	eq(w.stageToggle.alpha, 0.4, "the switch for laying ready is dimmed: the game refused that")
	W.key = "F5"; w.ShowPage("swap"); Advance(1)
	ok(not w.fightNote.text:find("no swap key yet", 1, true), "with a key picked the note no longer asks for one")
	SlashCmdList.AOEFARM("")

	-- a font with wide letters: a button is never narrower than its text
	Reset(); Shields(); W.wide = 9
	Login()
	SlashCmdList.AOEFARM(""); w = AoEFarmWindow
	Advance(1)
	for _, page in ipairs({ "loot", "swap", "bags", "settings", "overview" }) do w.ShowPage(page); Advance(1) end
	local tight, seen = {}, 0
	for i = 1, #frames do
		local b = frames[i]
		local label = rawget(b, "edges") and rawget(b, "label")
		if label and (label.text or "") ~= "" then                     -- a flat button of the window
			seen = seen + 1
			if b.width < #b.label.text * 9 + 10 then tight[#tight + 1] = b.label.text end
		end
	end
	ok(seen >= 12, "the window's buttons were looked at (" .. seen .. ")")
	eq(table.concat(tight, ", "), "", "none of them is narrower than its text")
	SlashCmdList.AOEFARM("")
	NoErrors("no error with a wide font")
end

eq(table.concat(strays, " "), "", "no global name written while running")
print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " test(s) failed") end
