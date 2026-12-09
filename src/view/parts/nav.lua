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

-- The path of the name `name` in the folder `dir`.
local function join(dir, name)
	return (dir == "/" and "" or dir) .. "/" .. name
end
nav.join = join

-- The folders on the way to `dir`, each with the name the way goes by in it: { dir = "/home", child = "me" }.
function nav.way(dir)
	local out, at = {}, "/"
	for name in string.gmatch(dir, "[^/]+") do
		out[#out + 1] = { dir = at, child = name }
		at = join(at, name)
	end
	return out
end

-- The entry of the wire as a row of the views: its name is its key (the tree's keys are paths: it says its path).
local function row_of(entry, dir)
	entry.key = entry.name
	entry.title = entry.name
	entry.path = join(dir, entry.name)
	return entry
end

-- A name read of the open folder is put in its place.
local function put(place, entry)
	S.items[place] = row_of(entry, S.here.dir)
	S.by_name[entry.name] = entry
	-- What a drag of it carries out of the view, and the tip of a name that cannot be carried.
	act.prepare(entry)
end

-- The names of the folder that was open as the columns before the open folder show them (as `children` tells them, with
-- no git word): all of them are in `items`, as the program ordered them, and no filter left any out; nil where they
-- are not.
local function kids_of(left, items)
	if left.filter ~= "" then
		return nil
	end
	local kids = { total = left.total, entries = {}, by_name = {} }
	for place = 1, left.total do
		local item = items[place]
		if item == nil then
			return nil
		end
		local entry = row_of({
			name = item.name,
			dir = item.dir,
			link = item.link,
			size = item.size,
			modified = item.modified,
			hidden = item.hidden,
		}, left.dir)
		kids.entries[place] = entry
		kids.by_name[entry.name] = entry
	end
	return kids
end

-- What the program said of the folder is put in the page: its names from `first`, how many there are, git's word.
local function take_folder(told)
	local same = S.here ~= nil and S.here.dir == told.dir
	local left, items = S.here, S.items
	S.here = told
	S.failure = nil
	S.items = {}
	S.by_name = {}
	S.reading = {}
	for offset, entry in told.entries do
		put(told.first + offset - 1, entry)
	end
	told.entries = nil
	S.version += 1
	if not same then
		-- Another folder: what was opened in it, and the small pictures of its files, are of the one left.
		S.tree = { expanded = {}, cursor = nil, marks = {} }
		S.thumbs = {}
		act.thumbs_reset()
		-- The names of the folders on the way stay, as the columns before the open folder show them while they are read
		-- again; the others are let go (what was open in the tree went with it), so that no more is kept than the way.
		local way = {}
		for _, step in nav.way(told.dir) do
			way[step.dir] = true
		end
		for dir in S.kids do
			if not way[dir] then
				S.kids[dir] = nil
			end
		end
		-- The folder left is a column before the open one now, where the folder went deeper: it shows what the page
		-- read of it, so that its column is not a spinner while the program is asked.
		if left ~= nil and way[left.dir] and S.kids[left.dir] == nil then
			S.kids[left.dir] = kids_of(left, items)
		end
	end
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

-- The path of a name of the open folder.
function nav.path_of(name)
	return join(S.here.dir, name)
end

-- The entry at `path`, wherever the page has read it (the open folder, a folder opened in the tree), or nil.
function nav.entry_of_path(path)
	if path == nil or S.here == nil then
		return nil
	end
	local dir, name = string.match(path, "^(.*)/([^/]+)$")
	if dir == nil then
		return nil
	end
	dir = dir == "" and "/" or dir
	if dir == S.here.dir then
		return S.by_name[name]
	end
	local kids = S.kids[dir]
	return kids ~= nil and kids.by_name[name] or nil
end

-- The entry the cursor is on, or nil: the tree's cursor is a path (and may be deep in it), the other views' a name.
function nav.cursor_entry()
	if S.here == nil then
		return nil
	elseif S.kept.view == "tree" then
		return nav.entry_of_path(S.tree.cursor)
	end
	return S.list.cursor ~= nil and S.by_name[S.list.cursor] or nil
end

-- The name of the open folder the cursor is on, whichever view: the tree's cursor deep in it is on the name of the
-- folder it is under, so that a view that is changed to has a name to be on.
function nav.cursor_name()
	if S.kept.view ~= "tree" then
		return S.list.cursor
	end
	local path = S.tree.cursor
	if path == nil or S.here == nil then
		return nil
	end
	local below = string.sub(path, #join(S.here.dir, "") + 1)
	return string.match(below, "^[^/]+")
end

-- The views are told which name is the cursor's when the view changes: the other views' is the tree's top name, and
-- the tree's the path of the other views' name.
function nav.sync_cursor(to)
	if to == "tree" and S.kept.view ~= "tree" then
		S.tree.cursor = S.list.cursor ~= nil and nav.path_of(S.list.cursor) or nil
		-- What is marked goes with it: the names are paths in the tree.
		S.tree.marks = {}
		for name in S.list.marks do
			S.tree.marks[nav.path_of(name)] = true
		end
		S.tree.anchor = S.list.anchor ~= nil and nav.path_of(S.list.anchor) or nil
	elseif to ~= "tree" and S.kept.view == "tree" then
		S.list.cursor = nav.cursor_name()
		-- Only the names of the folder that is open are marked in the other views: what is marked deeper stays in the tree.
		S.list.marks = {}
		local here = nav.join(S.here.dir, "")
		for where in S.tree.marks do
			local name = string.match(where, "^" .. string.gsub(here, "%p", "%%%0") .. "([^/]+)$")
			if name ~= nil then
				S.list.marks[name] = true
			end
		end
		S.list.anchor = nil
	end
end

-- Whether `dir` is one of the folders on the way to the open folder.
local function on_the_way(dir)
	for _, step in nav.way(S.here.dir) do
		if step.dir == dir then
			return true
		end
	end
	return false
end

-- The names of the folder `dir` that are not the open one (for the tree and the columns): asked of the program once,
-- and again where `again` says so. `git` asks git's word on them too. What is shown of it stays until the answer comes.
local asking = {}
function nav.children(dir, git, again)
	if S.here == nil or asking[dir] or (S.kids[dir] ~= nil and not again) then
		return
	end
	asking[dir] = true
	local at = S.here.dir
	kit.call("children", { dir = dir, git = git }, function(told, err)
		asking[dir] = nil
		-- The answer is of no use once the open folder is another, unless the folder is still on the way to it.
		if S.here == nil or (S.here.dir ~= at and not on_the_way(dir)) then
			return true
		end
		local kids = { total = 0, entries = {}, by_name = {} }
		if err == nil then
			kids.total = told.total
			for offset, entry in told.entries do
				row_of(entry, dir)
				kids.entries[offset] = entry
				kids.by_name[entry.name] = entry
			end
		end
		S.kids[dir] = kids
		S.version += 1
		return true
	end)
end

-- Opens the folder at `path` in the tree, or shuts it.
function nav.expand(path, open)
	if open then
		S.tree.expanded[path] = true
		nav.children(path, true)
	else
		S.tree.expanded[path] = nil
	end
	S.version += 1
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
	act.marks_changed()
	local at = keep ~= nil and told.at ~= nil and keep or nil
	if at ~= nil then
		S.list.cursor = at
	elseif told.total > 0 and S.items[1] ~= nil then
		S.list.cursor = S.items[1].name
	else
		S.list.cursor = nil
	end
	S.tree.cursor = S.list.cursor ~= nil and nav.path_of(S.list.cursor) or nil
	watch(told.dir)
	act.cursor_moved()
end

-- Opens the folder `dir` (`how`: "go" puts the one left on the way back, "back" and "forward" move along it, "again"
-- is the same folder and changes nothing of the way); `keep` is the name the cursor goes to.
function nav.open(dir, how, keep)
	how = how or "go"
	kit.call("open", { dir = dir, keep = keep }, function(told, err)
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
	return true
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

-- The folder is read again (it changed), the cursor kept where it was, or put on the name `want` where that is there.
function nav.refresh(want)
	if S.here == nil or reading ~= nil then
		return nil
	end
	local keep = want or nav.cursor_name()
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
		if want ~= nil and told.at ~= nil then
			S.list.cursor = want
			S.tree.cursor = nav.path_of(want)
		elseif present then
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
		act.marks_changed()
		-- What is open in the tree is read again too: a folder in it may have changed as well.
		for path in S.tree.expanded do
			nav.children(path, true, true)
		end
		if S.tree.cursor ~= nil and nav.entry_of_path(S.tree.cursor) == nil and S.kids[S.tree.cursor] == nil then
			S.tree.cursor = S.list.cursor ~= nil and nav.path_of(S.list.cursor) or nil
		end
		act.cursor_moved()
		return true
	end)
	return true
end

-- Asks the program to order or filter the names another way (`how`: sort, desc, hidden, filter).
local filtering = nil
function nav.arrange(how)
	how.keep = nav.cursor_name()
	-- What was typed last is the filter: the answer to what was typed before it is not waited for.
	if how.filter ~= nil and filtering ~= nil then
		b.cancel(filtering)
	end
	local sent = kit.call("arrange", how, function(told, err)
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
			return true
		end
		take_folder(told)
		if S.list.cursor == nil or told.at == nil then
			S.list.cursor = S.items[1] ~= nil and S.items[1].name or nil
		end
		S.list.marks = {}
		S.list.anchor = nil
		S.tree.marks = {}
		act.marks_changed()
		S.tree.cursor = S.list.cursor ~= nil and nav.path_of(S.list.cursor) or nil
		act.cursor_moved()
		return true
	end)
	if how.filter ~= nil then
		filtering = sent
	end
	return true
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
					put(told.first + offset - 1, entry)
				end
				S.version += 1
				S.here.total = told.total
				return true
			end)
		end
	end
	return true
end

return nav
