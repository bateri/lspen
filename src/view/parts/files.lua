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

-- The entries among `paths` that a drag may say it carries for the applications that take files: the plain files, by
-- name and size, and (where the kit has folders) the folders, by name alone, and where each of them is, in the same
-- order. A link is neither (it has the size of the link, not of what it leads to, and a folder that is a link is not
-- walked), and a name that cannot be in a line is none the kit takes.
local function files_of(paths)
	local said, where = {}, {}
	local folders = kit.carries("element.carry_folders")
	for _, path in paths do
		local entry = nav.entry_of_path(path)
		if
			entry ~= nil
			and not entry.link
			and #said < MOST_FILES
			and #entry.name <= LONGEST_NAME
			and carriable(entry.name)
		then
			if entry.dir then
				if folders then
					said[#said + 1] = { name = entry.name, folder = true }
					where[#where + 1] = path
				end
			elseif type(entry.size) == "number" then
				said[#said + 1] = { name = entry.name, size = math.floor(entry.size) }
				where[#where + 1] = path
			end
		end
	end
	return said, where
end

-- What a drag of the name at `where` carries out of the view: the names marked, where it is one of them, else itself.
-- A terminal is given the line of all of them; an application that takes files is given the plain files among them,
-- and the folders where the kit takes them (where the kit has files), which it is never given as words.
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
-- The drags that are going out are not this: each has its Stop, and the palette has one for all of them.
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

-- What the person dragged out, as the page had it when the drag began, by the element that was dragged: what the
-- application was told it was given (`said`, the entries by name, size and whether it is a folder) and where each is
-- (`paths`). An application asks for the files when it is let go on, which may be before the drag is over and may be long
-- after it, and the page may be made again by then (a name that was marked is gone, the folder was read again, the
-- person went into another folder), so a path is never worked out again from the folder that is open: it is the one the
-- page had where the kit took the drag, and the kit's own list of that drag (`entry`) is what it is checked against.
local frozen = {}

-- What is being written for each file an application asked for, by the element and the number of the file: the page is told
-- again, with no place, of one the person gave up, and what the program says of that one after is not an error to show.
local delivered = {}

-- The path of the name that was dragged: its key is a path in the tree, a name of the folder that is open in the others.
local function carrier_path(id)
	local part = u:part_of(id)
	if part == nil or part.key == nil or S.here == nil then
		return nil
	end
	return string.sub(part.key, 1, 1) == "/" and part.key or path_of(part.key)
end

-- What a drag of the name at `where` carried: the names marked where it is one of them, else itself.
local function drag_state(where)
	local marked = files.marked()
	local set = {}
	for _, each in marked do
		set[each] = true
	end
	local said, paths = files_of(set[where] and marked or { where })
	return { said = said, paths = paths, run = nil, stopped = false }
end

-- The drag that the last press may have begun: what the element pressed carries, as the page has it once the press is dealt
-- with (a press on a name that is not marked unmarks the rest, one on a marked name keeps them), which is what the kit takes
-- when the pointer has moved far enough. The page is told nothing of a drag the system carries, from its beginning to
-- `carried`, so the press is the nearest it has to the kit's moment: a release ends a press that was no drag, and a drag
-- that was begun has none.
local pressed = nil

function files.pressed(id)
	local where = id ~= nil and carrier_path(id) or nil
	pressed = where ~= nil and { id = tostring(id), state = drag_state(where) } or nil
end

function files.released()
	pressed = nil
end

-- The system's drag of what the page said it carries is over. What it carried is kept whether the system says something took
-- it or not: an application that was let go on asks for its files after, and the answer is what the drag carried, not the
-- page as it is by then (a drag that nothing took is never asked for, and what is kept of it is replaced by the next drag
-- of the same name). It is what the press began; where an application asked before the drag was over, it is the state that
-- ask used, with the strip it has made, and it is kept as it is.
function files.carried(event)
	local key = tostring(event.id)
	local state = frozen[key]
	if pressed ~= nil and pressed.id == key then
		state = pressed.state
	elseif state == nil or not state.beforehand then
		local where = carrier_path(event.id)
		state = where ~= nil and drag_state(where) or nil
	end
	if state ~= nil then
		state.beforehand = nil
	end
	pressed = nil
	frozen[key] = state
	return true
end

-- --- What became of a drag out, on the one line there is ----------------------------------------------------------------

-- Each drag an application takes files from is a run: the bar of how far it is and Stop while it goes, then what came of
-- it (what was sent, what could not be, what was left out of a folder, what was stopped). The runs that are going at once
-- are one line (one bar, one Stop for all of them), and the line is never more than one: the next drag out takes the
-- place of what the last came to. What came of a drag that went whole goes by itself after a few seconds; a result that
-- is not that stays, so that it is read, until the next drag out or the person's cross: the person is looking at the
-- application the files went to, not at the page.
local runs_made = 0

-- The words that say why a name of a folder was left out, by what the program tells.
local LEFT_OUT = {
	unreadable = "could not be read",
	special = "is not a file or a folder",
	name = "has a name the place does not take",
	exists = "was there already",
	link = "could not be made as a link",
	io = "could not be written",
}

-- What the lines of the result tell of what was left out at the most.
local MOST_LINES = 5

-- How long what came of a drag that went whole is shown, seconds.
local FADE = 3

-- When what a drag that went whole came to is gone from the line (the clock of the page), once it is shown.
local fade = { at = nil }

-- The line is put away: what it showed is not shown again, and a drag that asks again is a new one.
function files.close_line()
	for _, run in S.outs do
		run.closed = true
	end
	S.outs = {}
	fade.at = nil
end

local function run_of(state)
	local said = state.said
	runs_made += 1
	local run = {
		id = runs_made,
		state = state,
		name = said[1] ~= nil and said[1].name or "That file",
		total = math.max(#said, 1),
		items = {},
		slots = {},
		stamp = 0,
		settled = 0,
		inflight = 0,
		sent = 0,
		given_up = 0,
		failed = {},
		left_out = {},
		left_out_count = 0,
		stopped = false,
		stopped_files = 0,
		stopped_folders = 0,
		final = false,
		closed = false,
	}
	-- The drags that are going are one line with this; where none is, what the last came to gives its place.
	if not kit.sending() then
		files.close_line()
	end
	S.outs[#S.outs + 1] = run
	state.run = run
	return run
end

-- The run a delivery of `state` belongs to: the one it has, or a new one where it has none or the person closed it.
local function run_for(state)
	local run = state.run
	if run == nil or run.closed then
		return run_of(state)
	end
	return run
end

-- How far the drag is, from 0 to 1: what is done with, and how far each file or folder that goes is of its own bytes (a
-- folder is told as far as its bytes in all, where the program could count them).
function files.fraction(run)
	local done = run.settled
	for _, item in run.items do
		if not item.ended and item.total ~= nil and item.total > 0 then
			done += math.min(item.done / item.total, 1)
		end
	end
	return math.min(done / run.total, 1)
end

-- The run is over when what it was asked for is done with; where the application asks for no more for a while it is
-- over too (a person who gave a drag up in the application, or an application that asked for part of it).
local function settle(run)
	if run.inflight > 0 or run.stopped then
		return
	end
	if run.settled >= run.total then
		run.final = true
		return
	end
	local stamp = run.stamp
	kit.after(3, function()
		if run.stamp == stamp and run.inflight == 0 then
			run.final = true
		end
		return true
	end)
end

-- Gives the drag up: what is going is cancelled (the program gives the places up, and nothing of a folder that is not
-- whole stays), and what the application asks for after is not sent. A call that was given up is not answered, so the
-- page says it is stopped itself.
local function stop(run)
	if run.final or run.stopped then
		return
	end
	run.stopped, run.state.stopped = true, true
	for _, item in run.items do
		if not item.ended then
			item.ended = true
			if item.folder then
				run.stopped_folders += 1
			else
				run.stopped_files += 1
			end
			if item.handle ~= nil then
				b.cancel(item.handle)
			end
			if delivered[item.slot] == item then
				delivered[item.slot] = nil
			end
		end
	end
	run.inflight, run.settled, run.final = 0, run.total, true
end

-- Whether the entry the kit says the drag carried at a number is the one the page means by it. A kit that tells the
-- entry (`element.carry_folders`) is asked, and what is not the same name, the same kind and (for a file) the same size
-- is not sent: the page's list moved since the drag began, and the number is another file now. A kit that does not tell
-- it has no entry to be asked.
local function same(said, event)
	if not kit.carries("element.carry_folders") then
		return true
	end
	local entry = event.entry
	return entry ~= nil
		and entry.name == said.name
		and (entry.folder == true) == (said.folder == true)
		and (said.folder == true or entry.size == said.size)
end

-- An application the drag was let go on asks for one of its files or folders: the page is told where to write it (a place
-- the terminal made), and the program writes it there, by the path the drag had for it. The file is the `index`th of what
-- the drag carried, and what the kit says it carried there has to be the same: where it is not, nothing is sent (never
-- another file's bytes under the name the application was promised), and it is told with what failed.
function files.delivering(event)
	local key = tostring(event.carry)
	local slot = key .. "#" .. tostring(event.index)
	-- An application may ask before the system says the drag is over: it is the drag that the last press began, and not
	-- what an earlier drag of the same name left.
	if pressed ~= nil and pressed.id == key then
		pressed.state.beforehand = true
		frozen[key] = pressed.state
	end
	local state = frozen[key]
	if state == nil then
		state = { said = {}, paths = {}, stopped = false }
		frozen[key] = state
	end
	if state.stopped then
		return true
	end
	if event.handle == nil then
		local sending_item = delivered[slot]
		if sending_item ~= nil then
			-- The place is gone: what is writing to it is given up, and what the program says of that is not asked for.
			sending_item.given_up, sending_item.ended = true, true
			delivered[slot] = nil
			if sending_item.handle ~= nil then
				b.cancel(sending_item.handle)
			end
			local was = sending_item.run
			was.inflight -= 1
			was.settled += 1
			was.given_up += 1
			settle(was)
		elseif state.run ~= nil and not state.run.closed and not state.run.slots[slot] then
			local run = state.run
			run.slots[slot] = true
			run.given_up += 1
			run.settled += 1
			settle(run)
		end
		return true
	end
	local run = run_for(state)
	run.slots[slot] = true
	run.stamp += 1
	run.final = false
	local said, path = state.said[event.index], state.paths[event.index]
	if said == nil or path == nil or not same(said, event) then
		run.failed[#run.failed + 1] = {
			name = event.entry ~= nil and event.entry.name or (said ~= nil and said.name or nil),
			why = said ~= nil and "It is not what was dragged any more."
				or "The application asked for a file the drag did not have.",
		}
		run.settled += 1
		settle(run)
		return true
	end
	local item = {
		name = said.name,
		folder = said.folder == true,
		done = 0,
		total = said.size,
		given_up = false,
		ended = false,
		slot = slot,
		run = run,
	}
	delivered[slot] = item
	run.items[#run.items + 1] = item
	run.inflight += 1
	item.handle = kit.call(
		"deliver",
		{ handle = event.handle, path = path, folder = item.folder or nil },
		function(told, err)
			if item.ended then
				return true
			end
			item.ended = true
			run.inflight -= 1
			run.settled += 1
			if delivered[slot] == item then
				delivered[slot] = nil
			end
			if item.given_up or (err ~= nil and err.code == "cancelled") then
				-- Given up by the person in the application (the place is gone): no failure to tell.
				run.given_up += 1
			elseif err ~= nil then
				run.failed[#run.failed + 1] = { name = item.name, why = kit.said(err) }
			else
				run.sent += 1
				for _, each in (told ~= nil and told.left_out or {}) do
					run.left_out[#run.left_out + 1] = { path = item.name .. "/" .. each.path, reason = each.reason }
				end
				run.left_out_count += told ~= nil and told.left_out_count or 0
			end
			settle(run)
			return true
		end,
		function(report)
			if not item.ended then
				item.done = report.done or item.done
				item.total = report.total or item.total
			end
			return true
		end
	)
	return true
end

-- What a drag out came to, for the person: the tone, the words at the head and the lines under them.
function files.result(run)
	local what = run.total == 1 and run.name or (run.total .. " items")
	local tone, head = "ok", "Sent " .. what
	local lines = {}
	-- A single thing that was left out is said at the head, with where it was; more are counted there and listed below.
	local only = run.left_out_count == 1 and run.left_out[1] or nil
	for _, each in run.failed do
		lines[#lines + 1] = (run.total > 1 and each.name ~= nil and (each.name .. ": ") or "") .. each.why
	end
	if #run.failed > 0 then
		tone = "bad"
		head = #run.failed == 1 and ((run.failed[1].name or "A file") .. " could not be sent")
			or string.format("%d of %d could not be sent", #run.failed, math.max(run.total, #run.failed))
	elseif run.stopped then
		tone, head = "warn", "Stopped"
		-- What the program can give up is a folder (at the file it is on) and the files not begun; a file that is going is
		-- sent whole, since the terminal's writing of one cannot be stopped from here.
		if run.stopped_files == 0 and run.sent == 0 then
			head = "Stopped \u{2014} nothing was left where it was going"
		else
			if run.stopped_folders > 0 then
				lines[#lines + 1] = "A folder that was not whole is not left where it was going."
			end
			if run.stopped_files > 0 then
				lines[#lines + 1] = "A file that was already going may still arrive whole."
			end
		end
	elseif run.given_up > 0 then
		tone, head = "warn", "Given up in the application"
	elseif run.sent < run.total then
		-- The application asked for part of the drag and no more: the rest was not sent, and it is not said to be.
		tone, head = "warn", string.format("Sent %d of %d", run.sent, run.total)
	elseif run.left_out_count > 0 then
		tone = "warn"
		if only ~= nil then
			head = string.format(
				"Sent %s \u{2014} %s %s",
				what,
				only.path,
				LEFT_OUT[only.reason] or ("was refused (" .. tostring(only.reason) .. ")")
			)
		else
			head = string.format("Sent %s \u{2014} %d left out", what, run.left_out_count)
		end
	end
	if run.stopped and run.sent > 0 then
		table.insert(lines, 1, string.format("%d of %d was sent whole.", run.sent, run.total))
	end
	if only == nil then
		for index, each in run.left_out do
			if index > MOST_LINES then
				break
			end
			lines[#lines + 1] = each.path
				.. " "
				.. (LEFT_OUT[each.reason] or ("was refused (" .. tostring(each.reason) .. ")"))
		end
		if run.left_out_count > MOST_LINES then
			lines[#lines + 1] = string.format("and %d more left out", run.left_out_count - MOST_LINES)
		end
	end
	return tone, head, lines
end

-- What the drags of the line came to together: what one came to, or where there are several, that they were sent, or what
-- is amiss of them (the one that is, or a word for how many and a line for each).
local function together(runs)
	if #runs == 1 then
		return files.result(runs[1])
	end
	local total, amiss = 0, {}
	for _, run in runs do
		total += run.total
		local tone, head, lines = files.result(run)
		if tone ~= "ok" then
			amiss[#amiss + 1] = { tone = tone, head = head, lines = lines }
		end
	end
	if #amiss == 0 then
		return "ok", "Sent " .. total .. " items", {}
	elseif #amiss == 1 then
		return amiss[1].tone, amiss[1].head, amiss[1].lines
	end
	local tone, lines = "warn", {}
	for _, each in amiss do
		tone = each.tone == "bad" and "bad" or tone
		lines[#lines + 1] = each.head
	end
	return tone, string.format("%d of %d drags did not go whole", #amiss, #runs), lines
end

-- The words and the bar of the drags that are going, one for all: what the one that goes says, or how many items they are.
local function sending_of(going)
	local total, done = 0, 0
	for _, run in going do
		total += run.total
		done += files.fraction(run) * run.total
	end
	local words = nil
	if #going > 1 then
		words = string.format("Sending %d items", total)
	elseif total == 1 then
		words = "Sending " .. going[1].name
	else
		words = string.format("Sending %d of %d", math.min(going[1].settled + 1, total), total)
	end
	return words, total > 0 and done / total or 0
end

-- The one line of the drags out: the bar and Stop while they go, what they came to after. It goes by itself some seconds
-- after drags that went whole, stays where something is amiss until the next drag out or the person's cross.
function files.strips(root)
	if #S.outs == 0 then
		fade.at = nil
		return
	end
	local words = b.div():col():gap(4):min_w(0)
	local props = { words = words }
	local going = {}
	for _, run in S.outs do
		if not run.final then
			going[#going + 1] = run
		end
	end
	if #going > 0 then
		fade.at = nil
		local what, fraction = sending_of(going)
		words:child(b.text(what))
		words:child(u:progress(fraction, { label = "Sending" }))
		props.tone, props.actions = "info", { { key = "stop", title = "Stop" } }
	else
		local tone, head, lines = together(S.outs)
		if tone == "ok" then
			-- It is shown for a moment from when it is drawn, and the page is drawn again when the moment is over.
			fade.at = fade.at or (u.now + FADE)
			if fade.at <= u.now then
				files.close_line()
				return
			end
			u:wake_at(fade.at)
		else
			fade.at = nil
		end
		words:child(b.text(head):weight(600):wrap())
		for _, line in lines do
			words:child(b.text(line):color("dim"):text_size(12):wrap())
		end
		props.tone, props.dismiss = tone, "Close"
		props.icon = tone == "ok" and "check" or "warning"
	end
	local line = b.div():id("out-line")
	if not u.reduce_motion then
		line:motion({ seconds = 0.2, exit = { opacity = 0, seconds = 0.2 } })
	end
	root:child(line:child(u:banner("out", props)))
end

-- What the person did to the line of the drags out: Stop, or close.
function files.out_action(action)
	if action.kind == "press" and action.key == "stop" then
		files.stop_sending()
	elseif action.kind == "dismiss" then
		files.close_line()
	else
		return nil
	end
	return true
end

-- Gives up the drags that are going.
function files.stop_sending()
	for _, run in S.outs do
		stop(run)
	end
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
	if action.from == "out" then
		return files.out_action(action)
	end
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
