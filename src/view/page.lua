-- The page of lspen: a folder, read in the pane. The program holds the folder (it reads it, orders it, filters it
-- and asks git what changed); the page draws the names it is told, keeps the cursor and says what the person
-- does. It talks to the program only by the calls and the topic of docs/calls.md, and draws with the kit's library
-- (`@pencere/ui`).

local kit = require("./lib/kit")
local bar = require("./parts/bar")
local commands = require("./parts/commands")
local help = require("./parts/help")
local list = require("./parts/list")
local nav = require("./parts/nav")
local palette = require("./parts/palette")
local preview = require("./parts/preview")
local side = require("./parts/side")
local status = require("./parts/status")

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

-- --- The commands -------------------------------------------------------------------------------------------

local cmds = lib.commands(commands.for_library())

-- Remembers what the person chose of the way the folder is shown: the program keeps it for the next time.
local function remember(fields)
	kit.call("remember", fields, nil)
end

local RUN = {}

RUN.enter = function()
	local item = nav.cursor_item()
	if item ~= nil then
		return act.open_item(item.name)
	end
	return true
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
for _, view in { "list", "columns", "tree", "icons" } do
	RUN["view_" .. view] = function()
		if commands.available[view] then
			S.kept.view = view
			remember({ view = view })
		else
			kit.toast("That view is not available yet", "info")
		end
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

-- Opens the name `name` of the folder: a folder is gone into.
act.open_item = function(name)
	local place = nav.place_of(name)
	local item = place ~= nil and S.items[place] or nil
	if item ~= nil and item.dir then
		return nav.open(nav.path_of(item.name), "go")
	end
	return true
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
local filtering = nil
act.filter = function(text)
	if filtering ~= nil then
		b.cancel(filtering)
	end
	filtering = nav.arrange({ filter = text })
	return true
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
		middle:child(list.view(room))
		if preview_on then
			middle:child(rule_x())
			middle:child(preview.view(pv))
		end
		root:child(middle)
		root:child(rule_y())
		root:child(status.view(size.w))
		palette.view(root)
		help.view(root)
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

local function context(key, at)
	if key ~= nil then
		S.list.cursor = key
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
			if id ~= "enter" or key ~= nil then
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
	elseif from == list.ID and kind == "context" then
		return context(action.key, action.at)
	end
	local result = nil
	for _, part in { palette, help, bar, list, preview } do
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
	if kind == "key" and S.overlay == nil and u.holder == "page" and u:target() == nil then
		freed = u:focus(list.ID)
	end
	local reply, actions, taken = u:handle(event)
	reply = b.merge(freed, reply)
	for _, action in actions do
		reply = b.merge(reply, on_action(action))
	end
	reply = b.merge(reply, preview.event(event))
	local over = nil
	if POINTER[kind] then
		over = b.layout.hit({ x = event.x, y = event.y })
	end
	if kind == "press" then
		if (event.button or "left") == "left" then
			S.armed = over
		end
		if not taken then
			reply = b.merge(reply, preview.handle(event))
		end
	elseif kind == "release" then
		local armed = S.armed
		S.armed = nil
		local fn = armed ~= nil and armed == over and kit.pressed(armed) or nil
		if fn ~= nil and (event.button or "left") == "left" then
			reply = b.merge(reply, fn())
		elseif not taken then
			reply = b.merge(reply, preview.handle(event))
		end
	elseif kind == "key" and not taken and S.overlay == nil then
		if event.key == "escape" and S.filter.value ~= "" then
			reply = b.merge(reply, act.clear_filter())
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
	nav.open(told.dir, "again")
	return true
end)

return {
	render = render,
	settle = function()
		return u:settle() or preview.settle()
	end,
	handle = handle,
}
