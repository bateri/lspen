-- The places at the side: the home folder and the folders a person goes to, the projects they were in lately, and
-- the room the disk has. A press on one opens it. The program reads them (`places`) and the page draws them.

local kit = require("../lib/kit")
local format = require("../lib/format")
local nav = require("./nav")

local b, u, S, SIZE, act = kit.b, kit.u, kit.S, kit.SIZE, kit.act

local side = {}

local ICONS = { Desktop = "device-desktop", Documents = "files-doc", Downloads = "download", Pictures = "photo" }

local function section(name)
	return b.text(string.upper(name)):color("quiet"):text_size(11):weight(650):px(10):pt(10):pb(4)
end

-- A place of the side is also where names are put down: a drag of names (or files from another program) over it marks it
-- as the folder of a list's row is marked, and puts them in it. The folder that is open takes nothing.
local function place(item, icon, current)
	local id = "place/" .. item.path
	local over = u:hovered(id)
	local on = current == item.path
	local hot = not on and kit.dropping_on(id)
	local row = b.div()
		:row()
		:items_center()
		:gap(8)
		:h(28)
		:mx(6)
		:px(8)
		:rounded(6)
		:bg((on or hot) and b.alpha("accent", 0.18) or (over and b.alpha("foreground", 0.07) or nil))
	if hot then
		row:outline(1.5, "accent", -1)
	end
	row:child(kit.icon(icon, 16, (on or hot) and "accent" or "dim"))
	row:child(b.text(item.name):truncate():min_w(0):grow(1):weight(on and 650 or 450))
	row = kit.pressable(row, id, "Open " .. item.name, function()
		if on then
			return true
		end
		return nav.open(item.path, "go")
	end)
	if not on then
		row = kit.droppable(row, id, item.path)
	end
	return row
end

-- The room the disk has: a bar and the words.
local function disk(space)
	local used = math.max(space.total - space.free, 0)
	local box = b.div():col():gap(4):p(12):pt(10)
	box:child(
		b.div():h(4):w_full():rounded(2):bg(b.alpha("foreground", 0.1)):child(
			b.div()
				:h(4)
				:w_pct(math.min(math.max(used / math.max(space.total, 1) * 100, 1), 100))
				:rounded(2)
				:bg("accent")
		)
	)
	box:child(b.text(format.size(space.free) .. " free of " .. format.size(space.total)):color("dim"):text_size(11.5))
	return box
end

-- Asks the program for the places (when the page opens and when another folder is opened).
function side.read()
	kit.call("places", {}, function(told, err)
		if err == nil then
			S.places = told
		end
		return true
	end)
end

-- The places, `height` points high.
function side.view()
	local box = b.div():id("side-pane"):col():w(SIZE.side):no_shrink():min_h(0):h_full()
	local current = S.here ~= nil and S.here.dir or nil
	local scroll = b.div():col():grow(1):min_h(0):scroll():scrollbar_width("none")
	if S.places == nil then
		return box:child(scroll)
	end
	scroll:child(section("Places"))
	for _, item in S.places.places do
		scroll:child(place(item, item.home and "home" or ICONS[item.name] and "folder" or "folder", current))
	end
	if #S.places.projects > 0 then
		scroll:child(section("Projects"))
		for _, item in S.places.projects do
			scroll:child(place(item, "git-branch", current))
		end
	end
	box:child(scroll)
	if S.places.disk ~= nil then
		box:child(disk(S.places.disk))
	end
	return box
end

-- The places that can be gone to, as the items of the palette that the command Go to a place opens.
function side.items()
	local items = {}
	if S.places ~= nil then
		for _, item in S.places.places do
			items[#items + 1] = { key = item.path, title = item.name, hint = "Place" }
		end
		for _, item in S.places.projects do
			items[#items + 1] = { key = item.path, title = item.name, hint = "Project" }
		end
	end
	return items
end

return side
