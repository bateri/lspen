-- What every part of the page shares: the kit's builders, the one context of the library (`u`), the page's state,
-- the reply that what the page does is gathered into, and the few pieces the page is made of more than once (an
-- icon, a note that comes and goes). The program holds the folder; the page holds the names it is showing.

local keys = require("@pencere/keys")
local lib = require("@pencere/ui")

local b = pencere
local u = lib.new({ density = "compact" })

-- The page's state, in one place, so that `render` is a function of it.
local S = {
	now = 0,
	width = 1000,
	height = 700,
	-- What `start` said (the machine, the home folder and where to start), and why there is none.
	boot = nil,
	boot_error = nil,
	-- What lspen remembers: the view, the side and the preview, the sort and the hidden names.
	kept = { view = "list", side = true, preview = true, hidden = false, sort = "name", desc = false, recent = {} },
	-- The folder that is open as the program told it: { dir =, up =, total =, all =, git =, sort =, ... }, and why a
	-- folder could not be opened.
	here = nil,
	failure = nil,
	-- The names of the folder as it is shown, by their place in it (a window of them is read at a time):
	-- { key = name, name =, dir =, size =, modified =, git =, ... }. `reading` is the windows asked for.
	items = {},
	by_name = {},
	reading = {},
	-- What the views that go into a folder hold: the names of the folders opened in the tree and on the way to the one
	-- that is open (the columns), by path; the tree's own state; the small pictures the program made, by path.
	kids = {},
	tree = { expanded = {}, cursor = nil, marks = {} },
	thumbs = {},
	-- Counts what the views build their items from: what changes, a view builds its items again.
	version = 0,
	-- The list's own state (the cursor's name and the marks) and the field the person filters by.
	list = { cursor = nil, marks = {}, anchor = nil, target = nil },
	-- What files from another program are over besides a row of the view: `target` is the name of a place of the side or
	-- a part of the path (it is the `target` of a list's state, as a row's is).
	outside = { target = nil },
	filter = { value = "" },
	-- Where the person has been: the folders to go back to and to go forward to.
	back = {},
	forward = {},
	-- The places, projects and the disk, once the program told them.
	places = nil,
	-- What is over the page: "palette", "help" or "ask" (a question: a name taken, a new name, a file to save).
	overlay = nil,
	-- What was copied or cut (`{ paths, cut }`), the work that is going (`{ words, done, total, note, handle }`), the
	-- question that is asked (`{ kind, ... }`) and the file of a server that is being saved on this computer.
	clip = nil,
	busy = nil,
	ask = nil,
	sending = nil,
	toasts = {},
	-- The drags out that an application takes files from, each a strip with its bar and its result until it is closed.
	outs = {},
	-- Whether the places and the preview are on the page, as the room allows (what the person switched on may not fit).
	side_on = true,
	preview_on = nil,
}

-- The name of the list of the folder: where the keyboard is when nothing else has it.
local LIST = "files"

local SIZE = {
	bar = 44,
	status = 28,
	row = 28,
	side = 208,
	preview = 340,
	-- The room the list keeps at the least, points: the preview goes first where it is short, then the places.
	list = 380,
	preview_least = 320,
}

-- --- What the page does is gathered into one reply ---------------------------------------------------------

local gathered = nil
local askers = {}

local function gather(reply)
	gathered = b.merge(gathered, reply)
end

-- What asks of the editors that are made go first in a reply (the languages' colours).
local function asking(fn)
	table.insert(askers, fn)
end

-- The reply of a way into the page: `reply` with what was gathered and what the editors' languages ask.
local function take(reply)
	local out = nil
	for _, ask in askers do
		out = b.merge(out, ask())
	end
	out = b.merge(out, gathered)
	gathered = nil
	return b.merge(out, reply)
end

-- Asks the program to do `method`; `done(result, err)` is called with its answer (`err` is { code =, message = }),
-- and what it gathered goes out with that answer's reply; `progress(report)` hears how far it is. Gives what
-- `pencere.call` gives, to cancel it with.
local function call(method, params, done, progress)
	return b.call(method, params, function(result, err)
		local reply = nil
		if done then
			reply = done(result, err)
		end
		return take(reply == nil and true or reply)
	end, progress ~= nil and function(report)
		local reply = progress(report)
		return take(reply == nil and true or reply)
	end or nil)
end

-- Runs `fn` `seconds` from now; what it gathers goes out with the wake's reply.
local function after(seconds, fn)
	return b.time.after(seconds, function()
		local reply = fn()
		return take(reply == nil and true or reply)
	end)
end

-- --- Words and pieces --------------------------------------------------------------------------------------

-- One of the pictures of src/assets/icons (Tabler's, MIT), `size` points, in a colour of the theme.
local function icon(name, size, color)
	size = size or 16
	return b.image("assets/icons/" .. name .. ".svg"):size(size, size):tint(color or "dim"):no_shrink()
end

-- The keys of a command as the host's keyboard writes them (`@pencere/keys`: "cmd+shift+k" is "⇧⌘K" on a Mac).
local function keys_of(spec)
	if type(spec) == "table" then
		spec = spec[1]
	end
	return spec ~= nil and keys.label(spec) or nil
end

-- What is said for a moment: the library's toasts. The kit's `pencere.time.now()` is the time the host last gave the
-- page, which a page left idle is far behind (a toast made then would have run out when it is drawn), so the toast
-- has no end until it is drawn, and its seconds run from that frame (`start_toasts`).
local function toast(words, tone, seconds)
	local item = lib.toast(S.toasts, words, tone, 0)
	item.lasts = seconds or 4
	gather(true)
	return item
end

local function start_toasts(now)
	for _, item in S.toasts do
		if item.lasts ~= nil then
			item.at, item.lasts = now + item.lasts, nil
		end
	end
end

-- The words of a failure of the program, for a person.
local function said(err)
	if err == nil then
		return ""
	elseif err.code == "not-found" then
		return "It is not there any more."
	elseif err.code == "denied" then
		return "You may not open that."
	elseif err.code == "not-a-directory" then
		return "That is not a folder."
	end
	return err.message or err.code or "It failed."
end

-- The elements of the page that are pressed with the pointer and have no component of the library's (a header of a
-- column, a place in the side): what a press that comes up on the same one does, by the name of the element, made as
-- the page is drawn.
local pressables = {}

-- Makes `element` (named `id` by the caller) a thing that is pressed: `fn` is done when the left button goes down and
-- comes up on it, and its words are `label` to a screen reader.
local function pressable(element, id, label, fn)
	pressables[id] = fn
	return element:press(id):role("button"):label(label)
end

-- What a press that came up on the element `id` does, or nil.
local function pressed(id)
	return id ~= nil and pressables[id] or nil
end

-- The page is drawn again: what it made pressable (and what takes a drop) is made again.
local forget_pressables

-- Whether the kit that draws the page has a thing, by the name `pencere.has` knows it by (a kit older than the page
-- has no `has` at all, which is as good as false). The program may say, in what `start` answers, which names the
-- page is to act as if the kit lacked (`without`): how a test of the page makes an older terminal.
local function carries(name)
	local boot = S.boot
	if boot ~= nil and boot.without ~= nil then
		for _, lacking in boot.without do
			if lacking == name then
				return false
			end
		end
	end
	local has = b.has
	return has ~= nil and has(name) == true
end

-- Whether a drag out is going (an application takes files from it and the strip of it has not come to its result), which
-- the keys that give work up are for as the page's own work is.
local function sending()
	for _, run in S.outs do
		if not run.final then
			return true
		end
	end
	return false
end

-- What a drag or files from another program may be put down on besides the rows of a list: a place of the side, a part
-- of the path. Each is a folder, by the name of the element, made as the page is drawn; `dirs` is the folder a column
-- before the open one stands for, by the name of its list.
local drops, dirs = {}, {}

-- Whether a thing may be put down on anything of the page and not only on a row (a kit that has `ui.list.drop_anywhere`);
-- an older one has the page's elements take nothing.
local function takes_anywhere()
	return carries("ui.list.drop_anywhere")
end

-- Makes `element` (named `id`, a pressable one) a place that what is dragged is put down on, and the folder `path`.
local function droppable(element, id, path)
	if not takes_anywhere() then
		return element
	end
	drops[id] = path
	return element:drop_target(id)
end

-- The folder an element that takes a drop stands for, or nil.
local function drop_path(id)
	return id ~= nil and drops[id] or nil
end

-- The folder that the rows of the list `id` are in, where it is a column before the open folder.
local function column_dir(id)
	return id ~= nil and dirs[id] or nil
end

-- A column before the open folder is drawn: its rows are in `dir`.
local function note_column(id, dir)
	dirs[id] = dir
end

-- Whether what is dragged, or the files from another program, are over the element `id` that takes a drop.
local function dropping_on(id)
	-- A kit that does not put a drop down anywhere has no `u:dragging()` either (and no element of the page takes one).
	if not takes_anywhere() then
		return false
	end
	local drag = u:dragging()
	return (drag ~= nil and drag.target == id) or S.outside.target == id
end

function forget_pressables()
	pressables = {}
	drops, dirs = {}, {}
end

-- The time of day, as the host says it: Unix seconds and how far the person's time is ahead of UTC.
local function wall()
	local seconds, offset = b.time.wall()
	if type(seconds) == "table" then
		return seconds.seconds or seconds.unix or 0, seconds.offset or 0
	end
	return seconds or 0, offset or 0
end

-- The actions of the page, by name, filled by the parts that do them: a part calls another's action through
-- here, so that no two parts require each other.
local act = {}

return {
	b = b,
	u = u,
	lib = lib,
	S = S,
	SIZE = SIZE,
	LIST = LIST,
	act = act,
	gather = gather,
	asking = asking,
	take = take,
	call = call,
	after = after,
	icon = icon,
	keys_of = keys_of,
	toast = toast,
	start_toasts = start_toasts,
	said = said,
	wall = wall,
	carries = carries,
	sending = sending,
	pressable = pressable,
	pressed = pressed,
	forget_pressables = forget_pressables,
	takes_anywhere = takes_anywhere,
	droppable = droppable,
	drop_path = drop_path,
	column_dir = column_dir,
	note_column = note_column,
	dropping_on = dropping_on,
}
