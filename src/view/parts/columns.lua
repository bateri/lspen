-- The folder as columns: the folders on the way to the one that is open, each a list with the cursor on the one the
-- way goes through, and the open folder last, where the keyboard is. A press on a name of a column before it opens
-- that folder (a file: the folder it is in, with the cursor on it). The right arrow goes into the folder the
-- cursor is on, the left arrow out of the folder that is open. What the cursor is on is in the preview.

local kit = require("../lib/kit")
local list = require("./list")
local nav = require("./nav")
local files = require("./files")

local b, u, S, SIZE, act = kit.b, kit.u, kit.S, kit.SIZE, kit.act

local columns = {}

local WIDTH = 230

-- The state of a column before the open one, by its depth, and what a column is of by its name.
local states, owner = {}, {}

-- The folders on the way to `dir`, each with the name the way goes by in it: { dir = "/home", child = "me" }.
local function way(dir)
	local out, at = {}, "/"
	for name in string.gmatch(dir, "[^/]+") do
		out[#out + 1] = { dir = at, child = name }
		at = nav.join(at, name)
	end
	return out
end

local function before(depth, step, room)
	local id = "column" .. depth
	owner[id] = step
	local kids = S.kids[step.dir]
	local state = states[depth]
	if state == nil then
		state = { cursor = nil, marks = {} }
		states[depth] = state
	end
	state.cursor = step.child
	local box = b.div():w(WIDTH):no_shrink():col():min_h(0):h_full()
	if kids == nil then
		nav.children(step.dir, false)
		return box:child(b.div():grow(1):items_center():justify_center():child(u:spinner(20)))
	end
	local props = {
		items = kids.entries,
		count = #kids.entries,
		state = state,
		height = SIZE.row,
		row = list.row_of({}, true),
		inset = 4,
		focusable = false,
		container_name = "Folder " .. step.dir,
	}
	-- A folder of a column before the open one takes what is dragged onto it (names of the open folder, or files from
	-- another program), but the open folder itself, where they already are.
	if kit.takes_anywhere() then
		kit.note_column(id, step.dir)
		props.drop = function(item)
			return item.dir == true and item.path ~= S.here.dir
		end
	end
	box:child(u:list(id, props))
	return box
end

-- The columns that the `room` holds: the last of the way, and the open folder.
function columns.view(room)
	if S.here == nil then
		return b.div():grow(1)
	end
	local steps = way(S.here.dir)
	local fit = math.max(math.floor(room / WIDTH), 1)
	local first = math.max(#steps - (fit - 1) + 1, 1)
	local row = b.div():row():grow(1):min_w(0):min_h(0)
	for depth = first, #steps do
		row:child(before(depth, steps[depth], room))
		row:child(b.div():w(1):h_full():no_shrink():bg("border"))
	end
	row:child(list.view(WIDTH, true))
	return row
end

-- The folder of a column before the open one that the files from another program are over at `at` (a point of the page):
-- its path, the state that marks it, and its key; nil where they are over none.
files.takes_drops(function(at)
	for id, step in owner do
		local key = u:row_at(id, at)
		local entry = key ~= nil and S.kids[step.dir] ~= nil and S.kids[step.dir].by_name[key] or nil
		if entry ~= nil and entry.dir then
			for depth, each in states do
				if "column" .. depth == id then
					return entry.path, each, key
				end
			end
		end
	end
	return nil
end, function()
	for _, each in states do
		each.target = nil
	end
end)

-- An action of a column before the open one: whether it was one, and its reply.
function columns.action(action)
	local step = owner[action.from]
	if step == nil or action.kind ~= "select" then
		return owner[action.from] ~= nil and true or nil
	end
	local kids = S.kids[step.dir]
	local entry = kids ~= nil and kids.by_name[action.key] or nil
	if entry == nil then
		return true
	end
	if entry.dir then
		-- Where the way goes on from the folder (the one the cursor of the next column is on), the cursor is there.
		local steps = way(S.here.dir)
		local keep = nil
		for depth, each in steps do
			if each.dir == step.dir and each.child == entry.name then
				keep = steps[depth + 1] ~= nil and steps[depth + 1].child or nil
			end
		end
		return nav.open(entry.path, "go", keep)
	end
	return nav.open(step.dir, "go", entry.name)
end

return columns
