-- The page of lspen: a folder, read in the pane. The program holds the folder (it reads it, orders it, filters it
-- and asks git what changed); the page draws the names it is told, keeps the cursor and says what the person
-- does. It talks to the program only by the calls and the topic of docs/calls.md, and draws with the kit's library
-- (`@pencere/ui`).

local kit = require("./lib/kit")
local bar = require("./parts/bar")
local columns = require("./parts/columns")
local commands = require("./parts/commands")
local files = require("./parts/files")
local help = require("./parts/help")
local list = require("./parts/list")
local nav = require("./parts/nav")
local palette = require("./parts/palette")
local preview = require("./parts/preview")
local side = require("./parts/side")
local status = require("./parts/status")
local thumbs = require("./parts/thumbs")
local tiles = require("./parts/tiles")
local tree = require("./parts/tree")

local b, u, S, SIZE, act, lib = kit.b, kit.u, kit.S, kit.SIZE, kit.act, kit.lib

-- --- What the page shows, for the room it has ---------------------------------------------------------------

-- The preview goes first where the room is short, then the places: the list keeps SIZE.list points. What the
-- person switched off stays off, and the view is not changed by the room.
local function shown(width)
	local preview_on = S.kept.preview and width >= SIZE.list + SIZE.preview_least + (S.kept.side and SIZE.side or 0)
	local side_on = S.kept.side and width >= SIZE.list + SIZE.side
	return side_on, preview_on
end

local function preview_width(width, side_on)
	local room = width - (side_on and SIZE.side or 0)
	return math.max(SIZE.preview_least, math.min(math.floor(room * 0.4), 520))
end

local function rule_x()
	return b.div():w(1):h_full():no_shrink():bg("border")
end

local function rule_y()
	return b.div():h(1):w_full():no_shrink():bg("border")
end

-- --- The four views ----------------------------------------------------------------------------------------

-- Each view draws the folder that is open (`view(room)`) and says where the keyboard goes while it is the one shown.
local VIEWS = {
	list = { view = list.view, focus = list.ID },
	columns = { view = columns.view, focus = list.ID },
	tree = { view = tree.view, focus = tree.FOCUS },
	icons = { view = tiles.view, focus = tiles.ID },
}

-- The view that is shown: the one remembered, where it can be (a kit that has no tiles shows the list).
local function current()
	local view = S.kept.view
	if VIEWS[view] ~= nil and commands.available[view] then
		return view
	end
	return "list"
end
commands.current = current
act.view = current
act.typing = bar.typing

-- --- The commands -------------------------------------------------------------------------------------------

local cmds = lib.commands(commands.for_library())

-- Remembers what the person chose of the way the folder is shown: the program keeps it for the next time.
local function remember(fields)
	kit.call("remember", fields, nil)
end

local RUN = {}

RUN.enter = function()
	return act.open_entry(nav.cursor_entry())
end
RUN.move = function()
	return true
end
RUN.back = function()
	return nav.go_back()
end
RUN.forward = function()
	return nav.go_forward()
end
RUN.up = function()
	return nav.go_up()
end
RUN.home = function()
	return nav.open(S.boot.home, "go")
end
RUN.refresh = function()
	nav.refresh()
	return true
end
RUN.side = function()
	S.kept.side = not S.kept.side
	remember({ side = S.kept.side })
	return true
end
RUN.preview = function()
	S.kept.preview = not S.kept.preview
	remember({ preview = S.kept.preview })
	return true
end
RUN.hidden = function()
	return nav.arrange({ hidden = not S.kept.hidden })
end
RUN.sort_name = function()
	return nav.sort("name")
end
RUN.sort_modified = function()
	return nav.sort("modified")
end
RUN.sort_size = function()
	return nav.sort("size")
end
RUN.sort_kind = function()
	return nav.sort("kind")
end
RUN.filter = function()
	return bar.focus()
end
RUN.palette = function()
	palette.show("commands")
	return true
end
RUN.places = function()
	palette.show("places")
	return true
end
RUN.help = function()
	help.show()
	return true
end
RUN.pdf_next = function()
	return preview.page(1)
end
RUN.pdf_previous = function()
	return preview.page(-1)
end
RUN.copy = function()
	return files.copy(false)
end
RUN.cut = function()
	return files.copy(true)
end
RUN.paste = function()
	return files.paste()
end
RUN.trash = function()
	return files.trash()
end
RUN.undo = function()
	return files.undo(false)
end
RUN.redo = function()
	return files.undo(true)
end
RUN.rename = function()
	return files.rename()
end
RUN.new_folder = function()
	return files.new_folder()
end
RUN.cancel = function()
	return files.cancel()
end

RUN.stop_sending = function()
	return files.stop_sending()
end
RUN.edit = function()
	return files.edit()
end
RUN.terminal = function()
	return files.terminal()
end
RUN.into = function()
	local entry = nav.cursor_entry()
	if entry ~= nil and entry.dir then
		return nav.open(entry.path, "go")
	end
	return true
end
for _, view in { "list", "columns", "tree", "icons" } do
	RUN["view_" .. view] = function()
		if not commands.available[view] then
			return true
		end
		-- The cursor stays on the same name: each view says it in its own way. The keyboard goes to the view once it
		-- is drawn (at the next key: a view that is not on the page cannot have it).
		nav.sync_cursor(view)
		S.kept.view = view
		act.marks_changed()
		remember({ view = view })
		act.cursor_moved()
		S.refocus = true
		return true
	end
end

-- Does the command `id`, if it can be done now. The reply.
act.run = function(id)
	local command = commands.get(id)
	if command == nil or RUN[id] == nil or not commands.enabled(command) then
		return true
	end
	return RUN[id]()
end

act.label = commands.label

-- The keyboard goes to the view that is shown.
act.focus_view = function()
	return u:focus(VIEWS[current()].focus)
end

act.empty_words = list.empty
act.thumbs_reset = thumbs.reset

-- Opens the entry: a folder is gone into.
act.open_entry = function(entry)
	if entry == nil then
		return true
	elseif entry.dir then
		return nav.open(entry.path, "go")
	end
	return files.enter(entry)
end

-- Opens the name `name` of the folder that is open.
act.open_item = function(name)
	return act.open_entry(S.by_name[name])
end

act.open_place = function(path)
	return nav.open(path, "go")
end

act.cursor_moved = function()
	kit.gather(preview.follow())
end

act.places_changed = function()
	side.read()
end

-- The filter's words changed: the program narrows the names (the one asked for last is the one that stands).
act.filter = function(text)
	return nav.arrange({ filter = text })
end

act.clear_filter = function()
	act.filter("")
	return b.merge(bar.put(""), bar.leave())
end

-- --- Drawing ------------------------------------------------------------------------------------------------

local function booting()
	local box = b.div():grow(1):col():items_center():justify_center():gap(8):p(16)
	if S.boot_error ~= nil then
		box:child(b.text("lspen could not start"):weight(650))
		box:child(b.text(S.boot_error):color("dim"):align("center"))
	else
		box:child(u:spinner(20))
	end
	return box
end

local function render(size, now, reduce_motion)
	u:begin(size, now, reduce_motion)
	kit.forget_pressables()
	S.now, S.width, S.height = now, size.w, size.h
	local side_on, preview_on = shown(size.w)
	S.side_on = side_on
	if preview_on ~= S.preview_on then
		S.preview_on = preview_on
		if S.here ~= nil then
			if preview_on then
				preview.follow()
			else
				preview.hide()
			end
		end
	end
	local root = b.div():size_full():col():bg("background"):color("foreground"):family("terminal")
	if S.boot == nil then
		root:child(booting())
	else
		root:child(bar.view(size.w))
		root:child(rule_y())
		local middle = b.div():row():grow(1):min_h(0)
		if side_on then
			middle:child(side.view())
			middle:child(rule_x())
		end
		local pv = preview_on and preview_width(size.w, side_on) or 0
		local room = size.w - (side_on and SIZE.side or 0) - pv
		middle:child(VIEWS[current()].view(room))
		if preview_on then
			middle:child(rule_x())
			middle:child(preview.view(pv))
		end
		root:child(middle)
		files.strips(root)
		root:child(rule_y())
		root:child(status.view(size.w))
		palette.view(root)
		help.view(root)
		files.view(root)
	end
	kit.start_toasts(u.now)
	lib.toasts_prune(S.toasts, u.now)
	if #S.toasts > 0 then
		root:child(u:toasts("toasts", { items = S.toasts }))
	end
	cmds:write(u, root)
	return u:finish(root)
end

-- --- What the person does -----------------------------------------------------------------------------------

-- What the list's right press opens: the host's menu of the commands that can be done to the folder and to the
-- name under the pointer, from the table.
local MENU = {
	"enter",
	"edit",
	"-",
	"rename",
	"copy",
	"cut",
	"paste",
	"trash",
	"-",
	"new_folder",
	"terminal",
	"-",
	"back",
	"forward",
	"up",
	"refresh",
	"-",
	"sort_name",
	"sort_modified",
	"sort_size",
	"sort_kind",
	"-",
	"hidden",
}

-- The commands of the menu that are for a name: they are not on offer where the press was on no name.
local FOR_NAME = { enter = true, edit = true, rename = true, copy = true, cut = true, trash = true }

local function context(key, at)
	if key ~= nil then
		-- A press on a name that is not one of the names marked is on that name alone.
		if not files.is_marked(key) then
			files.unmark()
		end
		if current() == "tree" then
			S.tree.cursor = key
		else
			S.list.cursor = key
		end
		act.cursor_moved()
	end
	local entries = {}
	for _, id in MENU do
		if id == "-" then
			if #entries > 0 and entries[#entries] ~= "-" then
				entries[#entries + 1] = "-"
			end
		else
			local command = commands.get(id)
			if key ~= nil or not FOR_NAME[id] then
				entries[#entries + 1] = {
					key = id,
					title = id == "enter" and "Open" or command.title,
					keys = commands.first(id),
					enabled = id == "enter" or commands.enabled(command),
				}
			end
		end
	end
	return u:menu("context", entries, { at = at })
end

local function on_action(action)
	local from, kind = action.from, action.kind
	if from == "commands" and kind == "command" then
		return act.run(action.id)
	elseif from == "context" and kind == "menu" then
		return act.run(action.entry)
	elseif (from == list.ID or from == tiles.ID or from == tree.ID) and kind == "context" then
		return context(action.key, action.at)
	end
	local result = nil
	for _, part in { palette, help, files, bar, list, tiles, tree, columns, preview } do
		result = part.action(action)
		if result ~= nil then
			return result
		end
	end
	return nil
end

local POINTER = { press = true, release = true, move = true }
local MODS = { shift = true, control = true, alt = true, command = true, meta = true, caps_lock = true }

-- A key that is a character and nothing the page does with it: it goes to the filter's field, so that a name is
-- found by typing it where the list is.
local function typed(event)
	local mods = event.mods or {}
	if mods.command or mods.control or mods.alt then
		return false
	end
	local key = event.key
	return type(key) == "string" and utf8.len(key) == 1 and key ~= " " and not MODS[key] and string.byte(key) >= 32
end

local function handle(event)
	local kind = event.type
	if S.boot == nil then
		return kit.take(nil)
	end
	-- A key is the list's unless the keyboard is in a field or an element has it: a press on a place or on a head
	-- gave the keyboard to nothing, and the arrows are still the list's.
	local freed = nil
	if kind == "key" and S.overlay == nil and u.holder == "page" and (S.refocus or u:target() == nil) then
		S.refocus = false
		freed = act.focus_view()
	end
	local reply, actions, taken = u:handle(event)
	reply = b.merge(freed, reply)
	for _, action in actions do
		reply = b.merge(reply, on_action(action))
	end
	reply = b.merge(reply, preview.event(event))
	if kind == "files_over" then
		reply = b.merge(reply, files.over(event))
	elseif kind == "files_left" then
		reply = b.merge(reply, files.left())
	elseif kind == "files" then
		reply = b.merge(reply, files.dropped(event))
	elseif kind == "saving" then
		reply = b.merge(reply, files.saving(event))
	elseif kind == "carried" then
		reply = b.merge(reply, files.carried(event))
	elseif kind == "delivering" then
		reply = b.merge(reply, files.delivering(event))
	end
	local over = nil
	if POINTER[kind] then
		over = b.layout.hit({ x = event.x, y = event.y })
	end
	if kind == "press" then
		if (event.button or "left") == "left" then
			S.armed = over
			files.pressed(over)
		end
		if not taken then
			reply = b.merge(reply, preview.handle(event))
		end
	elseif kind == "release" then
		local armed = S.armed
		S.armed = nil
		files.released()
		local fn = armed ~= nil and armed == over and kit.pressed(armed) or nil
		if fn ~= nil and (event.button or "left") == "left" then
			reply = b.merge(reply, fn())
		elseif not taken then
			reply = b.merge(reply, preview.handle(event))
		end
	elseif kind == "key" and not taken and S.overlay == nil then
		if event.key == "escape" and S.filter.value ~= "" then
			reply = b.merge(reply, act.clear_filter())
		elseif
			current() == "columns"
			and (event.key == "left" or event.key == "right")
			and not (event.mods or {}).command
		then
			reply = b.merge(reply, event.key == "left" and nav.go_up() or RUN.into())
		elseif typed(event) and not bar.typing() then
			reply = b.merge(reply, bar.focus(), bar.put(S.filter.value .. event.key), act.filter(S.filter.value))
		end
	end
	if kind == "move" and kit.pressed(over) ~= nil and not (type(reply) == "table" and reply.cursor ~= nil) then
		reply = b.merge(reply, { cursor = "pointer" })
	end
	return kit.take(reply)
end

-- --- Starting -----------------------------------------------------------------------------------------------

kit.call("start", {}, function(told, err)
	if err ~= nil then
		S.boot_error = kit.said(err)
		return true
	end
	S.boot = told
	for name, value in told.kept do
		S.kept[name] = value
	end
	-- A view the kit cannot draw is not on offer: the tiles are new (`ui.tiles`).
	commands.available.columns = true
	commands.available.tree = true
	commands.available.icons = kit.carries("ui.tiles")
	nav.open(told.dir, "again")
	return true
end)

return {
	render = render,
	settle = function()
		-- The page was laid out: the tiles that were made are the ones in view, and they say whose picture they want.
		if thumbs.ask() then
			-- The tiles were made in the frame that is laid out now: what is where is known a frame later.
			kit.after(0.02, function()
				return true
			end)
		end
		return u:settle() or preview.settle()
	end,
	handle = handle,
}
