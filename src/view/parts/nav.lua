-- Where the person is: the folder that is open and the names of it the page holds, the folders gone through (back
-- and forward), the sort and the filter, and the program's word that a folder changed. The program holds the
-- folder, orders it and filters it; the page keeps a window of the names it has been told and asks for another as
-- the list comes to rows it has not read.

local kit = require("../lib/kit")

local b, S, act = kit.b, kit.S, kit.act

local nav = {}

-- How many names are asked for at once, when the list comes to rows it has not read.
local WINDOW = 200

-- The subscription to the folder's changes, and the call of a read that is going.
local watching, reading = nil, nil

-- The entry of the wire as a row of the list: its name is its key.
local function row_of(entry)
	entry.key = entry.name
	entry.title = entry.name
	return entry
end

-- What the program said of the folder is put in the page: its names from `first`, how many there are, git's word.
local function take_folder(told)
	S.here = told
	S.failure = nil
	S.items = {}
	S.reading = {}
	for offset, entry in told.entries do
		S.items[told.first + offset - 1] = row_of(entry)
	end
	told.entries = nil
	S.kept.sort, S.kept.desc, S.kept.hidden = told.sort, told.desc, told.hidden
	S.filter.value = told.filter
end

-- The place of the name `name` among those read, or nil.
function nav.place_of(name)
	for place = 1, S.here ~= nil and S.here.total or 0 do
		local item = S.items[place]
		if item ~= nil and item.name == name then
			return place
		end
	end
	return nil
end

-- The name the cursor is on, or nil.
function nav.cursor_name()
	return S.list.cursor
end

-- The item the cursor is on, or nil.
function nav.cursor_item()
	local place = S.list.cursor ~= nil and nav.place_of(S.list.cursor) or nil
	return place ~= nil and S.items[place] or nil
end

-- The path of a name of the open folder.
function nav.path_of(name)
	local dir = S.here.dir
	return (dir == "/" and "" or dir) .. "/" .. name
end

-- Listens to the changes of the folder shown: it is asked for again (once, whatever the number of changes), with
-- the cursor kept.
local function watch(dir)
	if watching ~= nil then
		b.cancel(watching)
		watching = nil
	end
	watching = b.subscribe("changes", { dir = dir }, function()
		if S.here ~= nil and S.here.dir == dir then
			return nav.refresh()
		end
		return nil
	end)
end

-- After a folder is in the page: the cursor is where the person left it, or on the first name; the preview follows.
local function arrive(told, keep)
	take_folder(told)
	S.list.marks = {}
	S.list.anchor = nil
	local at = keep ~= nil and told.at ~= nil and keep or nil
	if at ~= nil then
		S.list.cursor = at
	elseif told.total > 0 and S.items[1] ~= nil then
		S.list.cursor = S.items[1].name
	else
		S.list.cursor = nil
	end
	watch(told.dir)
	act.cursor_moved()
end

-- Opens the folder `dir` (`how`: "go" puts the one left on the way back, "back" and "forward" move along it, "again"
-- is the same folder and changes nothing of the way); `keep` is the name the cursor goes to.
function nav.open(dir, how, keep)
	how = how or "go"
	return kit.call("open", { dir = dir, keep = keep }, function(told, err)
		if err ~= nil then
			S.failure = { dir = dir, words = kit.said(err) }
			kit.toast(kit.said(err), "bad")
			return true
		end
		local left = S.here ~= nil and S.here.dir or nil
		if how == "go" and left ~= nil and left ~= told.dir then
			table.insert(S.back, left)
			S.forward = {}
		elseif how == "back" and left ~= nil then
			table.insert(S.forward, left)
		elseif how == "forward" and left ~= nil then
			table.insert(S.back, left)
		end
		arrive(told, keep)
		act.places_changed()
		return true
	end)
end

function nav.go_back()
	local dir = table.remove(S.back)
	if dir ~= nil then
		return nav.open(dir, "back")
	end
	return true
end

function nav.go_forward()
	local dir = table.remove(S.forward)
	if dir ~= nil then
		return nav.open(dir, "forward")
	end
	return true
end

-- Goes to the folder above, with the cursor on the one that was left.
function nav.go_up()
	if S.here ~= nil and S.here.up ~= nil then
		local name = string.match(S.here.dir, "([^/]+)$")
		return nav.open(S.here.up, "go", name)
	end
	return true
end

-- The folder is read again (it changed), the cursor kept where it was.
function nav.refresh()
	if S.here == nil or reading ~= nil then
		return nil
	end
	local keep = S.list.cursor
	reading = kit.call("refresh", { keep = keep }, function(told, err)
		reading = nil
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
			return true
		end
		local was = S.list.cursor
		local marks = S.list.marks
		take_folder(told)
		-- The cursor stays on its name where it is still there; else it goes to the first.
		local present = was ~= nil and told.at ~= nil
		if present then
			S.list.cursor = was
		else
			S.list.cursor = S.items[1] ~= nil and S.items[1].name or nil
		end
		S.list.marks = {}
		for name in marks do
			if nav.place_of(name) ~= nil then
				S.list.marks[name] = true
			end
		end
		act.cursor_moved()
		return true
	end)
	return true
end

-- Asks the program to order or filter the names another way (`how`: sort, desc, hidden, filter).
function nav.arrange(how)
	how.keep = S.list.cursor
	return kit.call("arrange", how, function(told, err)
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
			return true
		end
		take_folder(told)
		if S.list.cursor == nil or told.at == nil then
			S.list.cursor = S.items[1] ~= nil and S.items[1].name or nil
		end
		S.list.marks = {}
		act.cursor_moved()
		return true
	end)
end

-- A sort by the column `by`: the same column turns the direction round.
function nav.sort(by)
	if S.kept.sort == by then
		return nav.arrange({ sort = by, desc = not S.kept.desc })
	end
	return nav.arrange({ sort = by, desc = false })
end

-- The list comes to rows between `first` and `last` that it has not read: they are asked for.
function nav.need(first, last)
	if S.here == nil then
		return nil
	end
	first = math.max(first, 1)
	last = math.min(last, S.here.total)
	local from = ((first - 1) // WINDOW) * WINDOW + 1
	local to = ((last - 1) // WINDOW) * WINDOW + WINDOW
	for start = from, to, WINDOW do
		if S.reading[start] == nil and S.items[start] == nil then
			S.reading[start] = true
			local dir = S.here.dir
			kit.call("window", { first = start, last = start + WINDOW - 1 }, function(told, err)
				if err ~= nil or S.here == nil or S.here.dir ~= dir then
					return true
				end
				for offset, entry in told.entries do
					S.items[told.first + offset - 1] = row_of(entry)
				end
				S.here.total = told.total
				return true
			end)
		end
	end
	return true
end

return nav
