-- The folder as a list: a row for each name, with the kind's icon, git's word, when it changed, its size and its
-- kind, and a head whose columns sort. The names are the program's (`open` and `window` told them); the list asks for
-- the rows it comes to that it has not read.

local kit = require("../lib/kit")
local kinds = require("../lib/kinds")
local format = require("../lib/format")
local nav = require("./nav")
local files = require("./files")

local b, u, S, SIZE, act = kit.b, kit.u, kit.S, kit.SIZE, kit.act

local list = {}

local LIST = kit.LIST

-- The columns after the name, each as wide as it is, and the room the list needs to show it.
local COLUMNS = {
	{ key = "modified", title = "Modified", width = 112, need = 380 },
	{ key = "size", title = "Size", width = 72, need = 520, right = true },
	{ key = "kind", title = "Kind", width = 120, need = 660 },
}
local GIT = 22

-- The columns the list's room has room for.
local function shown(room)
	local out = {}
	for _, column in COLUMNS do
		if room >= column.need then
			out[#out + 1] = column
		end
	end
	return out
end

-- A cell of a column: its words, dim.
local function cell(column, words)
	local text = b.text(words):color("dim"):truncate():w_full()
	if column.right then
		text:align("end")
	end
	return b.div():w(column.width):no_shrink():child(text)
end

-- The letter or the dot git says of a name.
local function git_cell(item)
	local box = b.div():w(GIT):no_shrink():row():items_center():justify_center()
	if item.git ~= nil then
		box:child(b.text(item.git):color(kinds.GIT_COLOR[item.git] or "dim"):weight(650):text_size(12))
	elseif item.inside ~= nil then
		box:child(b.div():size(6, 6):rounded(3):bg(kinds.GIT_COLOR[item.inside] or "dim"))
	end
	return box
end

-- What makes a row of the list: the icon of the kind, the name, git's word and the `columns` (none in the columns
-- view, where a folder says it goes on with an arrow).
local function row_of(columns, arrows)
	local seconds, offset = kit.wall()
	return function(item, _, _)
		local kind = kinds.of(item)
		local ink = item.ignored and "quiet" or (item.hidden and "dim" or nil)
		local line = b.div():row():items_center():gap(8):w_full():h_full():px(6)
		line:child(kit.icon(kind.icon, 16, item.ignored and "quiet" or kind.color))
		line:child(b.text(item.name):color(ink):truncate():grow(1):min_w(0))
		if item.ignored then
			line:child(b.text("ignored"):color("quiet"):text_size(11):no_shrink())
		end
		line:child(git_cell(item))
		if arrows and item.dir then
			line:child(kit.icon("chevron-right", 12, "quiet"))
		end
		for _, column in columns do
			local words = ""
			if column.key == "modified" then
				words = format.when(item.modified, seconds, offset)
			elseif column.key == "size" then
				words = item.dir and "" or format.size(item.size)
			elseif column.key == "kind" then
				words = kinds.words(item)
			end
			line:child(cell(column, words))
		end
		return line
	end
end

-- A name of the head: pressing it sorts by it, and the arrow says which way.
local function head_cell(column, name, grow)
	local active = S.kept.sort == column
	local over = u:hovered("head/" .. column)
	local line = b.div():row():items_center():gap(4):h_full():px(grow and 6 or 0)
	line:child(b.text(name):color(active and "foreground" or "dim"):text_size(12):weight(active and 650 or 500))
	if active then
		line:child(kit.icon(S.kept.desc and "chevron-down" or "chevron-up", 12, "dim"))
	end
	local box =
		b.div():row():items_center():h_full():rounded(4):bg(over and b.alpha("foreground", 0.06) or nil):child(line)
	if grow then
		box:grow(1):min_w(0)
	else
		box:no_shrink()
	end
	return kit.pressable(box, "head/" .. column, "Sort by " .. name, function()
		return nav.sort(column)
	end)
end

local function head(columns)
	local row = b.div():row():items_center():gap(8):h(26):no_shrink():px(10)
	row:child(b.div():w(16):no_shrink())
	row:child(head_cell("name", "Name", true))
	row:child(b.div():w(GIT):no_shrink())
	for _, column in columns do
		local cellbox = b.div():w(column.width):no_shrink():row():h_full()
		if column.right then
			cellbox:justify_end()
		end
		row:child(cellbox:child(head_cell(column.key, column.title, false)))
	end
	return row
end

-- Words where there is no list: a folder with nothing in it, one that does not open.
local function empty(words, more)
	local box = b.div():grow(1):col():items_center():justify_center():gap(6):p(16)
	box:child(b.text(words):color("dim"):align("center"))
	if more ~= nil then
		box:child(b.text(more):color("quiet"):text_size(12):align("center"))
	end
	return box
end

-- What is said where the folder has no name to show: the filter finds none, only hidden names, or nothing.
function list.empty()
	if S.here.filter ~= "" then
		return empty("No name has \u{201C}" .. S.here.filter .. "\u{201D}", "Esc clears the filter")
	elseif S.here.all > S.here.visible then
		return empty("This folder has only hidden names", "Show them with " .. (act.label("hidden") or "the commands"))
	end
	return empty("This folder is empty")
end

list.row_of = row_of

-- The list of the folder that is open, `room` points wide. `compact` is the one of the columns' view: no head, no
-- columns of the list.
function list.view(room, compact)
	if S.failure ~= nil and S.here == nil then
		return empty("This folder did not open", S.failure.words)
	end
	if S.here == nil then
		return b.div():grow(1):col():items_center():justify_center():child(u:spinner(20))
	end
	local columns = compact and {} or shown(room)
	local box = b.div():col():grow(1):min_w(0):min_h(0)
	if not compact then
		box:child(head(columns))
		box:child(b.div():h(1):w_full():no_shrink():bg("border"))
	end
	if S.here.total == 0 then
		box:child(list.empty())
		return box
	end
	local props = files.props("list")
	props.items = S.items
	props.count = S.here.total
	props.state = S.list
	props.height = SIZE.row
	props.row = row_of(columns, compact)
	props.container_name = "Files"
	props.inset = 4
	props.active = true
	box:child(u:list(LIST, props))
	return box
end

-- An action of the list: whether it was one, and its reply.
function list.action(action)
	if action.from ~= LIST then
		return nil
	end
	if action.kind == "select" then
		if action.how == "pointer" or action.how == "key" then
			files.drop_marks(action)
		end
		act.cursor_moved()
		return true
	elseif action.kind == "open" then
		return act.open_item(action.key)
	elseif action.kind == "need" then
		return nav.need(action.first, action.last)
	elseif action.kind == "mark" then
		act.marks_changed()
	elseif action.kind == "move" then
		return files.moved(action)
	end
	return true
end

list.ID = LIST

return list
