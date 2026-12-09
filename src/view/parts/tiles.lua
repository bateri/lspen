-- The folder as icons: a tile for each name, the kind's icon (a small picture of the file where it is one), the name
-- under it and git's letter. The tiles are made as they come into view, and so are their pictures: only the files that
-- are drawn are asked for.

local kit = require("../lib/kit")
local kinds = require("../lib/kinds")
local nav = require("./nav")
local thumbs = require("./thumbs")
local files = require("./files")

local b, u, S, act = kit.b, kit.u, kit.S, kit.act

local tiles = {}

local ID = "tiles"
tiles.ID = ID

-- How many names the tiles are made of, at the most: they are given all together, and read a window at a time.
local MOST = 3000

local TILE = 104

-- The items of the tiles, made again where what they are made of changed.
local made = { version = nil, view = nil, items = nil, more = false }

local function items_of()
	local items = {}
	local total = S.here.total
	for place = 1, math.min(total, MOST) do
		local entry = S.items[place]
		if entry == nil then
			break
		end
		items[#items + 1] =
			{ key = entry.name, title = entry.name, entry = entry, tip = entry.tip or entry.name, carry = entry.carry }
	end
	return items, total > MOST
end

local function tile(item, _, _)
	local entry = item.entry
	local kind = kinds.of(entry)
	local box = b.div():col():items_center():w_full():h_full():px(6):pt(8):pb(4):gap(4)
	local picture = b.div():w_full():h(52):no_shrink():items_center():justify_center()
	local small = S.thumbs[entry.path]
	if not entry.dir then
		thumbs.want(entry.path, string.lower(string.match(entry.name, "%.([^.]+)$") or ""), entry.name)
	end
	if small ~= nil then
		picture:child(b.image(small.name):size(64, 52):fit("contain"):role("image"):label(entry.name))
	else
		picture:child(kit.icon(kind.icon, 36, entry.ignored and "quiet" or kind.color))
	end
	box:child(picture)
	local line = b.div():row():items_center():justify_center():gap(4):w_full()
	line:child(b.text(entry.name):text_size(12):truncate():min_w(0):color(entry.ignored and "quiet" or nil))
	if entry.git ~= nil then
		line:child(b.text(entry.git):color(kinds.GIT_COLOR[entry.git] or "dim"):weight(650):text_size(11):no_shrink())
	elseif entry.inside ~= nil then
		line:child(b.div():size(6, 6):rounded(3):bg(kinds.GIT_COLOR[entry.inside] or "dim"):no_shrink())
	end
	box:child(line)
	return box
end

-- The tiles of the folder that is open.
function tiles.view()
	if S.here == nil then
		return b.div():grow(1)
	end
	nav.need(1, math.min(S.here.total, MOST))
	local more = false
	if made.version ~= S.version or made.items == nil then
		made.items, more = items_of()
		made.version, made.more = S.version, more
	end
	local box = b.div():col():grow(1):min_w(0):min_h(0)
	if S.here.total == 0 then
		return box:child(act.empty_words())
	end
	local props = files.props("tiles")
	props.items = made.items
	props.state = S.list
	props.tile = tile
	props.tile_width = TILE
	props.tile_height = TILE
	props.active = true
	props.container_name = "Files"
	box:child(u:tiles(ID, props))
	if made.more then
		box:child(
			b.div():px(12):py(6):no_shrink():child(
				b.text(string.format("The first %d names are shown: the filter finds the others", MOST))
					:color("quiet")
					:text_size(12)
			)
		)
	end
	return box
end

-- An action of the tiles: whether it was one, and its reply.
function tiles.action(action)
	if action.from ~= ID then
		return nil
	end
	if action.kind == "select" then
		if action.how == "pointer" or action.how == "key" then
			files.drop_marks(action)
		end
		act.cursor_moved()
	elseif action.kind == "open" then
		return act.open_item(action.key)
	elseif action.kind == "mark" then
		act.marks_changed()
	elseif action.kind == "move" then
		return files.moved(action)
	end
	return true
end

return tiles
