-- What is done to the files: the names marked, what is dragged (inside the view, out of it to a terminal, and in from
-- another program), the work the program does for it (move, copy, the trash, new folders, names, undo), what the
-- person is asked (a name that is taken, a name to give, a file of a server to save here) and what is opened
-- elsewhere (an editor, a terminal). The program does every change; the page only asks and tells.

local kit = require("../lib/kit")
local kinds = require("../lib/kinds")
local nav = require("./nav")

local b, u, S, act = kit.b, kit.u, kit.S, kit.act

local files = {}

-- --- The names marked, and the names the commands are done to ------------------------------------------------

-- Whether the tree is what is shown: its marks and cursor are paths, the other views' names.
local function in_tree()
	return act.view() == "tree"
end

-- The path of a key of the view that is shown.
local function path_of(key)
	return in_tree() and key or nav.path_of(key)
end

-- The paths of what is marked, in the order of the folder (the tree's by path).
function files.marked()
	local out = {}
	if S.here == nil then
		return out
	end
	if in_tree() then
		for where in S.tree.marks do
			out[#out + 1] = where
		end
		table.sort(out)
	else
		for place = 1, S.here.total do
			local entry = S.items[place]
			if entry ~= nil and S.list.marks[entry.name] then
				out[#out + 1] = entry.path
			end
		end
	end
	return out
end

-- What a command is done to: the names marked, else the one the cursor is on.
function files.targets()
	local marked = files.marked()
	if #marked > 0 then
		return marked
	end
	local entry = nav.cursor_entry()
	return entry ~= nil and { entry.path } or {}
end

-- Whether a name is marked: a key of the view that is shown.
function files.is_marked(key)
	return (in_tree() and S.tree.marks or S.list.marks)[key] == true
end

-- --- What is carried out of the view ---------------------------------------------------------------------------

-- What a line the system carries may not have: no break of a line and no control character (the C0 and C1
-- characters, U+2028, U+2029, U+FEFF and the marks of the direction of text).
local BAD = {
	"[%z\1-\31\127]",
	"\194[\128-\159]",
	"\226\128[\168-\174]",
	"\226\129[\166-\169]",
	"\239\187\191",
}

local function carriable(where)
	for _, pattern in BAD do
		if string.find(where, pattern) ~= nil then
			return false
		end
	end
	return true
end

local function quoted(where)
	return "'" .. string.gsub(where, "'", "'\\''") .. "'"
end

-- The line the paths make for a terminal: each quoted, on one line; nil where a name cannot be in a line, or the
-- line is too long.
function files.line_of(paths)
	local parts = {}
	for _, where in paths do
		if not carriable(where) then
			return nil
		end
		parts[#parts + 1] = quoted(where)
	end
	local line = table.concat(parts, " ")
	if #line == 0 or #line > 65536 then
		return nil
	end
	return line
end

local WHY = "This name has a line break or a control character, so a terminal cannot be given it"

-- The most files a drag says it is, and the longest name of one: what the kit takes of a carry.
local MOST_FILES, LONGEST_NAME = 64, 255

-- The files among `paths` that a drag may say it is for the applications that take files: the plain ones, by name and
-- size (a folder is no file to write, a link has the size of the link, not of the file it leads to, and a name that
-- cannot be in a line is none the kit takes), and where each of them is, in the same order.
local function files_of(paths)
	local said, where = {}, {}
	for _, path in paths do
		local entry = nav.entry_of_path(path)
		if
			entry ~= nil
			and not entry.dir
			and not entry.link
			and #said < MOST_FILES
			and #entry.name <= LONGEST_NAME
			and carriable(entry.name)
			and type(entry.size) == "number"
		then
			said[#said + 1] = { name = entry.name, size = math.floor(entry.size) }
			where[#where + 1] = path
		end
	end
	return said, where
end

-- What a drag of the name at `where` carries out of the view: the names marked, where it is one of them, else itself.
-- A terminal is given the line of all of them; an application that takes files is given the plain files among them
-- (where the kit has them), which it is never given as words.
local group = nil
function files.carry_of(where, marked_here)
	local line, said = nil, nil
	if marked_here then
		if group == nil then
			local marked = files.marked()
			group = { line = files.line_of(marked), said = (files_of(marked)) }
		end
		line, said = group.line, group.said
	else
		line = files.line_of({ where })
		said = (files_of({ where }))
	end
	if line == nil then
		return nil
	end
	if #said == 0 or not kit.carries("element.carry_files") then
		return { text = line }
	end
	return { text = line, files = said }
end

-- What a name of the folder that is open carries out of the view, and the tip it has where it cannot.
function files.prepare(entry)
	entry.carry = files.carry_of(entry.path, S.list.marks[entry.name] == true and not in_tree())
	-- The tip is for the name that has a break of a line or a control character, not for one whose group is too long.
	entry.tip = not carriable(entry.path) and WHY or nil
end

-- The names of the folder that is open are given their carry again, as the marks are.
function files.refresh_carry()
	group = nil
	if S.here == nil then
		return
	end
	for place = 1, S.here.total do
		local entry = S.items[place]
		if entry ~= nil then
			files.prepare(entry)
		end
	end
end

-- The marks changed: what the views are made of is made again.
function files.marks_changed()
	files.refresh_carry()
	S.version += 1
end

-- A plain click on a name that is not marked chooses that name alone, as Finder's does: what was marked is marked no
-- more, and the anchor of a range stays where the list put it (on the name chosen), so that a shift-click after it marks
-- from there. A press on a name that is marked keeps the marks: it may be the start of a drag of all of them (the list
-- says the choice as the button goes down, before it can tell a click from a drag). The arrow keys keep them too: the
-- keyboard marks one name after another with the space bar as it goes.
function files.drop_marks(action)
	if action.how ~= "pointer" or files.is_marked(action.key) then
		return
	end
	if next(S.list.marks) == nil and next(S.tree.marks) == nil then
		return
	end
	S.list.marks = {}
	S.tree.marks = {}
	files.marks_changed()
end

-- Nothing is marked.
function files.unmark()
	S.list.marks = {}
	S.list.anchor = nil
	S.tree.marks = {}
	files.marks_changed()
end

-- The tip of the name at `where` where it cannot be in a line a terminal is given, else nil.
function files.uncarriable_tip(where)
	return not carriable(where) and WHY or nil
end

-- The words that say why the name the cursor is on cannot be dragged to a terminal, or nil.
function files.uncarriable()
	local entry = nav.cursor_entry()
	if entry ~= nil and not carriable(entry.path) then
		return WHY
	end
	return nil
end

-- --- What the views are given -------------------------------------------------------------------------------------

-- The entry a row of a view stands for: a list's item is the entry, a tile has it, a tree's is made of the path.
local function entry_of(item)
	if item.entry ~= nil then
		return item.entry
	elseif item.path ~= nil then
		return item
	end
	return item.key ~= nil and nav.entry_of_path(item.key) or nil
end

-- The props of a list, tiles or tree (`shown`: "tree" or anything else) that make names markable and draggable where
-- the kit can: an older kit has a single choice and no drag, and the page does as it did.
function files.props(shown)
	local props = {}
	if kit.carries(shown == "tree" and "ui.tree.multi" or "ui.list.range") then
		props.multi = true
	end
	if kit.carries("ui.list.drag") then
		props.drag = true
		props.drop = function(item)
			local entry = entry_of(item)
			return entry ~= nil and entry.dir == true
		end
		-- What goes with the pointer while names are dragged: the picture of the kind and the name (a tree makes its own
		-- of the node's).
		if shown ~= "tree" and kit.carries("ui.list.drag_card") then
			props.card = function(item)
				local entry = entry_of(item)
				if entry == nil then
					return { title = item.key }
				end
				local kind = kinds.of(entry)
				return { icon = kit.icon(kind.icon, 15, kind.color), title = entry.name }
			end
		end
	end
	return props
end

-- --- Words ----------------------------------------------------------------------------------------------------------

local function many(count)
	return count == 1 and "1 name" or (count .. " names")
end

-- --- The work -------------------------------------------------------------------------------------------------------

-- What is told when the program answers a transfer, a receive or a trash: the failures, what was done, and what
-- is in the way (which is asked about, and `again(extra)` does it again with what the person said). The reply.
local function told_of(told, err, past, again)
	if err ~= nil then
		kit.toast(kit.said(err), "bad")
		return true
	end
	if told.failed ~= nil and #told.failed > 0 then
		local first = told.failed[1]
		kit.toast(first.name .. ": " .. (first.message or first.code), "bad")
	end
	local done = told.done ~= nil and #told.done or told.trashed or 0
	if told.stopped then
		kit.toast("Stopped after " .. many(done), "warn")
	elseif done > 0 then
		kit.toast(past .. " " .. many(done), "ok")
	end
	if told.exists ~= nil and #told.exists > 0 then
		local names = {}
		for _, each in told.exists do
			names[#names + 1] = each.name
		end
		S.ask = { kind = "exists", names = names, exists = told.exists, again = again }
		S.overlay = "ask"
	end
	if done > 0 then
		files.unmark()
	end
	nav.refresh()
	return true
end

-- Hears how far the program's work has come.
local function progress(report)
	if S.busy ~= nil then
		S.busy.done, S.busy.total, S.busy.note = report.done, report.total, report.note
	end
	return true
end

-- Moves or copies the names at `paths` into the folder `to`. `how`: copy, replace, keep_both.
function files.transfer(paths, to, how)
	how = how or {}
	-- The work is noted before it is asked for: an answer that comes at once ends it, and is not noted after.
	local busy = { words = how.copy and "Copying" or "Moving", done = 0, total = #paths }
	S.busy = busy
	busy.handle = kit.call("transfer", {
		paths = paths,
		to = to,
		copy = how.copy or nil,
		replace = how.replace or nil,
		keep_both = how.keep_both or nil,
	}, function(told, err)
		if S.busy == busy then
			S.busy = nil
		end
		return told_of(told, err, how.copy and "Copied" or "Moved", function(extra)
			local rest = {}
			for _, each in told.exists do
				rest[#rest + 1] = each.path
			end
			files.transfer(rest, to, { copy = how.copy, replace = extra.replace, keep_both = extra.keep_both })
		end)
	end, progress)
	return true
end

-- Writes what was dropped on the view into the folder `to`.
function files.receive(given, to, how)
	how = how or {}
	local list = {}
	for _, each in given do
		-- A name the terminal did not give is the last part of the path it did.
		local name = each.name or (each.path ~= nil and string.match(each.path, "[^/]+$")) or nil
		if name ~= nil then
			list[#list + 1] = { handle = each.handle, name = name, size = each.size, path = each.path }
		end
	end
	if #list == 0 then
		return true
	end
	local busy = { words = "Adding", done = 0, total = #list }
	S.busy = busy
	busy.handle = kit.call("receive", {
		files = list,
		to = to,
		replace = how.replace or nil,
		keep_both = how.keep_both or nil,
	}, function(told, err)
		if S.busy == busy then
			S.busy = nil
		end
		return told_of(told, err, "Added", function(extra)
			local rest = {}
			for _, each in told.exists do
				rest[#rest + 1] = list[each.index]
			end
			files.receive(rest, to, extra)
		end)
	end, progress)
	return true
end

-- The work that is going is given up (what was done stays, and undo takes it back). What the program answers after it is
-- given up is not told, so the page says it stopped and reads the folder again itself.
function files.cancel()
	if S.busy ~= nil and S.busy.handle ~= nil then
		b.cancel(S.busy.handle)
		S.busy = nil
		kit.toast("Stopped", "warn", 2)
		files.unmark()
		nav.refresh()
	end
	return true
end

-- The folder a drag was put down on: `action` is the list's `move { keys, target, into, copy }`. A row of a column before
-- the open one says its list in `into` (the folder that list is of, and the name of the row); a place of the side and a
-- part of the path are elements of the page, and `target` is their name; a folder of the view the names are in is the
-- row `target` says.
local function put_down_on(action)
	if action.into ~= nil then
		local dir = kit.column_dir(action.into.list)
		return dir ~= nil and nav.join(dir, action.into.key) or path_of(action.into.key)
	end
	return kit.drop_path(action.target) or path_of(action.target)
end

-- A name dragged onto a folder (a row, a place, a part of the path): `action` is the list's `move`.
function files.moved(action)
	local paths = {}
	for _, key in action.keys do
		paths[#paths + 1] = path_of(key)
	end
	return files.transfer(paths, put_down_on(action), { copy = action.copy })
end

-- --- Copy, cut and paste ------------------------------------------------------------------------------------------

function files.copy(cut)
	local paths = files.targets()
	if #paths == 0 then
		return true
	end
	S.clip = { paths = paths, cut = cut == true }
	kit.toast(many(#paths) .. (cut and " cut" or " copied"), "ok", 2)
	return true
end

function files.paste()
	local clip = S.clip
	if clip == nil or S.here == nil then
		return true
	end
	if clip.cut then
		S.clip = nil
	end
	return files.transfer(clip.paths, S.here.dir, { copy = not clip.cut })
end

-- --- The trash, new folders, names and undo ---------------------------------------------------------------------

function files.trash()
	local paths = files.targets()
	if #paths == 0 then
		return true
	end
	kit.call("trash", { paths = paths }, function(told, err)
		return told_of(told, err, "Moved to the trash:", nil)
	end)
	return true
end

function files.undo(again)
	kit.call(again and "redo" or "undo", {}, function(told, err)
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
		elseif told.none then
			kit.toast(again and "There is nothing to do again" or "There is nothing to undo", "warn", 2)
		else
			kit.toast(told.title .. (again and ": done again" or ": taken back"), "ok")
			files.unmark()
			nav.refresh()
		end
		return true
	end)
	return true
end

function files.new_folder()
	S.ask = { kind = "mkdir", value = "untitled folder" }
	S.overlay = "ask"
	return true
end

function files.rename()
	local entry = nav.cursor_entry()
	if entry == nil then
		return true
	end
	S.ask = { kind = "rename", path = entry.path, value = entry.name, name = entry.name }
	S.overlay = "ask"
	return true
end

-- --- What is opened elsewhere --------------------------------------------------------------------------------------

local function launch(params)
	kit.call("launch", params, function(told, err)
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
		elseif told.how == "send" then
			local entry = nav.entry_of_path(params.path)
			S.ask = { kind = "send", path = params.path, name = entry ~= nil and entry.name or params.path }
			S.overlay = "ask"
		end
		return true
	end)
	return true
end

-- Enter on a file: text in an editor, anything else in the system's program, or saved on this computer from a server.
function files.enter(entry)
	return launch({ action = "enter", path = entry.path })
end

function files.edit()
	local entry = nav.cursor_entry()
	if entry == nil or entry.dir then
		return true
	end
	return launch({ action = "edit", path = entry.path })
end

function files.terminal()
	if S.here == nil then
		return true
	end
	return launch({ action = "terminal", dir = S.here.dir })
end

-- The place the person chose in the Save panel: the file of the server goes there.
function files.saving(event)
	local path = S.sending
	S.sending = nil
	if event.handle == nil or path == nil then
		return true
	end
	kit.call("send", { handle = event.handle, path = path }, function(_, err)
		if err ~= nil then
			kit.toast(kit.said(err), "bad")
		else
			kit.toast("Saved on this computer", "ok")
		end
		return true
	end)
	return true
end

-- What the person dragged out when the drag ended, as the page had it then: the names that were marked and, of them,
-- the plain files in the order they were said. An application asks for the files after the drag is over and the page
-- may be made again by then (a name that was marked is gone, the folder was read again), so the files are what they
-- were at the end of the drag, which is what the application was given.
local ended = nil

local function drag_state()
	local marked = files.marked()
	local set = {}
	for _, where in marked do
		set[where] = true
	end
	local _, paths = files_of(marked)
	return { set = set, paths = paths }
end

-- The system's drag of what the page said it carries is over.
function files.carried(event)
	ended = event.done ~= false and drag_state() or nil
	return true
end

-- What became of each file an application asked for, by the element and the number of the file: the page is told again,
-- with no place, of one the person gave up, and what the program says of that one after is not an error to show.
local delivered = {}

-- What the host drops from the two ends of the name of a file (the dots and the spaces at the start, the spaces at the
-- end: `.zshrc` is `zshrc`): the spaces are those of Unicode, which a Lua `%s` is not.
local SPACES = {
	"[%s]",
	"\194[\133\160]",
	"\225\154\128",
	"\226\128[\128-\138\168\169\175]",
	"\226\129\159",
	"\227\128\128",
}

local function strip(name, at_start)
	local patterns = {}
	for _, pattern in SPACES do
		patterns[#patterns + 1] = at_start and "^" .. pattern or pattern .. "$"
	end
	if at_start then
		patterns[#patterns + 1] = "^%."
	end
	local going = true
	while going do
		going = false
		for _, pattern in patterns do
			local rest, count = string.gsub(name, pattern, "", 1)
			if count > 0 then
				name, going = rest, true
			end
		end
	end
	return name
end

-- A name as the host and the page may have cut it differently.
local function plain(name)
	return strip(strip(string.match(name, "[^\\]*$"), true), false)
end

-- The path the file an application asks for was said to be: the files of the drag are in the order they were said,
-- by the name of the row that was dragged (its path, or its name in the open folder), and a file is only sent where it has
-- the name the application was given.
local function delivery_path(event)
	local part = u:part_of(event.carry)
	if part == nil or part.key == nil or S.here == nil or event.name == nil then
		return nil
	end
	local where = string.sub(part.key, 1, 1) == "/" and part.key or path_of(part.key)
	local state = ended or drag_state()
	local paths = state.paths
	if not state.set[where] then
		local _, single = files_of({ where })
		paths = single
	end
	local path = paths[event.index]
	if path == nil then
		return nil
	end
	local name = string.match(path, "[^/]+$")
	if name == nil or plain(name) ~= plain(event.name) then
		return nil
	end
	return path
end

-- An application the drag was let go on asks for one of its files: the page is told where to write it (a place the
-- terminal made), and the program writes the file there, by the path the drag had for it. Nothing is said where it went
-- well: the file is in the application, as the person asked.
function files.delivering(event)
	local slot = tostring(event.carry) .. "#" .. tostring(event.index)
	if event.handle == nil then
		local sending = delivered[slot]
		if sending ~= nil then
			sending.given_up = true
		end
		return true
	end
	local path = delivery_path(event)
	if path == nil then
		kit.toast("That file could not be sent", "bad")
		return true
	end
	local sending = { given_up = false }
	delivered[slot] = sending
	kit.call("deliver", { handle = event.handle, path = path }, function(_, err)
		if delivered[slot] == sending then
			delivered[slot] = nil
		end
		if err ~= nil and not sending.given_up then
			kit.toast(kit.said(err), "bad")
		end
		return true
	end)
	return true
end

-- --- Files dragged in from another program ---------------------------------------------------------------------

-- The view whose rows take the drop, and its state.
local function drop_view()
	local view = act.view()
	if view == "tree" then
		return "tree", S.tree
	elseif view == "icons" then
		return "tiles", S.list
	end
	return kit.LIST, S.list
end

-- What the files from another program may be put down on besides the rows of the view: the folders a column before the
-- open one has (the parts that draw them say how they find the one under a point, and how they are unmarked).
local finders, clearers = {}, {}

function files.takes_drops(find, clear)
	finders[#finders + 1] = find
	clearers[#clearers + 1] = clear
end

-- The folder the files that are over `event` (a point of the page) are over: its path, the state that marks it and the
-- key it is marked by (nil, where they are over no folder). The folder row of the view comes first; where the kit puts a drop
-- down anywhere, a folder of a column before the open one, a place of the side and a part of the path follow.
local function folder_at(event)
	if not kit.carries("ui.list.drag") or S.here == nil then
		return nil
	end
	local at = { x = event.x, y = event.y }
	local id, state = drop_view()
	local key = u:row_at(id, at)
	if key ~= nil then
		return path_of(key), state, key
	end
	if kit.takes_anywhere() then
		for _, find in finders do
			local path, marks, name = find(at)
			if path ~= nil then
				return path, marks, name
			end
		end
		local name = b.layout.drop_target(at)
		local path = kit.drop_path(name)
		if path ~= nil then
			return path, S.outside, name
		end
	end
	return nil
end

-- Files are over the page: the folder they are over is marked as the one that takes them.
function files.over(event)
	local _, marks, key = folder_at(event)
	files.left()
	if marks ~= nil then
		marks.target = key
	end
	return true
end

function files.left()
	S.list.target = nil
	S.tree.target = nil
	S.outside.target = nil
	for _, clear in clearers do
		clear()
	end
	return true
end

-- Files came down on the page: on a folder they go into that folder, anywhere else into the folder that is open.
function files.dropped(event)
	if S.here == nil or event.source == "pick" then
		return true
	end
	-- A paste has no place on the page: it goes into the folder that is open.
	local path = nil
	if event.source ~= "paste" then
		path = folder_at(event)
	end
	files.left()
	local to = path or S.here.dir
	local given = event.files
	if given == nil or #given == 0 then
		given = {}
		for _, where in event.paths or {} do
			given[#given + 1] = { path = where }
		end
	end
	return files.receive(given, to)
end

-- --- The questions ---------------------------------------------------------------------------------------------------

function files.view(root)
	local ask = S.ask
	if ask == nil then
		return
	end
	local props = nil
	if ask.kind == "exists" then
		local shown = {}
		for index, name in ask.names do
			if index > 3 then
				shown[#shown + 1] = "and " .. (#ask.names - 3) .. " more"
				break
			end
			shown[#shown + 1] = name
		end
		props = {
			title = #ask.names == 1 and "A name is taken" or (#ask.names .. " names are taken"),
			message = table.concat(shown, ", ") .. (#ask.names == 1 and " is there already." or " are there already."),
			actions = {
				{ key = "keep", title = "Keep both", primary = true },
				{ key = "replace", title = "Replace", danger = true },
				{ key = "skip", title = "Skip" },
			},
		}
	elseif ask.kind == "rename" or ask.kind == "mkdir" then
		props = {
			title = ask.kind == "rename" and "Rename" or "New folder",
			input = { value = ask.value, label = "Name" },
			actions = {
				{ key = "ok", title = ask.kind == "rename" and "Rename" or "Make", primary = true },
				{ key = "cancel", title = "Cancel" },
			},
		}
	else
		props = {
			title = "Save " .. ask.name .. " on this computer?",
			message = "This file is on a server, and nothing here can show it.",
			actions = {
				{ key = "save", title = "Save", primary = true },
				{ key = "cancel", title = "Cancel" },
			},
		}
	end
	root:child(u:dialog("ask", props))
end

-- An answer of the question that was asked: whether it was one, and its reply.
function files.action(action)
	if action.from ~= "ask" then
		return nil
	end
	local ask = S.ask
	if action.kind ~= "answer" or ask == nil then
		return nil
	end
	S.ask, S.overlay = nil, nil
	local reply = u:focus(nil)
	local key = action.key
	if ask.kind == "exists" then
		if key == "keep" then
			ask.again({ keep_both = true })
		elseif key == "replace" then
			ask.again({ replace = true })
		end
	elseif key == "ok" and ask.kind == "rename" then
		local name = action.value or ""
		if name ~= ask.name then
			kit.call("rename", { path = ask.path, name = name }, function(_, err)
				if err ~= nil then
					kit.toast(kit.said(err), "bad")
				end
				nav.refresh(err == nil and name or nil)
				return true
			end)
		end
	elseif key == "ok" and ask.kind == "mkdir" then
		local name = action.value or ""
		kit.call("mkdir", { dir = S.here.dir, name = name }, function(_, err)
			if err ~= nil then
				kit.toast(kit.said(err), "bad")
			end
			nav.refresh(err == nil and name or nil)
			return true
		end)
	elseif key == "save" and ask.kind == "send" then
		S.sending = ask.path
		reply = b.merge(reply, { save = { name = ask.name } })
	end
	return reply
end

act.prepare = files.prepare
act.marks_changed = files.marks_changed

return files
