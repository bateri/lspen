-- The commands of the page, once: the id, the title, the group and the keys each has. The palette (F1), the card
-- of keys (⌘?) and the menu of a right click are made of this table, and so is the host's list of commands, so
-- that a key is written in one place. `native` are the keys the page reads itself from the keyboard (the list's
-- cursor): they are listed and shown, but not given to the host, which would take them from a field that has the
-- keyboard. `when` says whether the command can be done now.

local kit = require("../lib/kit")
local files = require("./files")
local nav = require("./nav")

local S, act = kit.S, kit.act

local commands = {}

local function folder()
	return S.here ~= nil and S.boot ~= nil and S.overlay == nil
end

-- Whether a field has the keyboard: the keys that edit a field's text are the field's, and the commands that use the
-- same keys wait.
local function typing()
	return act.typing ~= nil and act.typing()
end

-- The folder is shown and no field has the keyboard.
local function acting()
	return folder() and not typing()
end

-- There is a name to act on: the names marked, or the one the cursor is on.
local function has_targets()
	return acting() and #files.targets() > 0
end

local function has_view(name)
	return function()
		return folder() and commands.available[name] == true
	end
end

-- The views that can be shown now: the others are in the table and not on offer.
commands.available = { list = true, columns = false, tree = false, icons = false }

local TABLE = {
	{ id = "move", title = "Move the cursor", group = "Go", keys = { "up", "down" }, native = true },
	{ id = "enter", title = "Open the folder", hint = "Open", group = "Go", keys = { "enter" }, native = true },
	{
		id = "into",
		title = "Go into the folder",
		group = "Go",
		keys = { "cmd+down" },
		when = function()
			local entry = folder() and nav.cursor_entry() or nil
			return entry ~= nil and entry.dir == true
		end,
	},
	{
		id = "column_out",
		title = "Out of the folder",
		group = "Go",
		keys = { "left" },
		native = true,
		only = "columns",
	},
	{ id = "column_in", title = "Into the folder", group = "Go", keys = { "right" }, native = true, only = "columns" },
	{
		id = "back",
		title = "Back",
		group = "Go",
		keys = { "cmd+left" },
		when = function()
			return folder() and #S.back > 0
		end,
	},
	{
		id = "forward",
		title = "Forward",
		group = "Go",
		keys = { "cmd+right" },
		when = function()
			return folder() and #S.forward > 0
		end,
	},
	{
		id = "up",
		title = "Enclosing folder",
		group = "Go",
		keys = { "cmd+up" },
		when = function()
			return folder() and S.here.up ~= nil
		end,
	},
	{ id = "places", title = "Go to a place", group = "Go", keys = { "cmd+g" }, when = folder },
	{
		id = "home",
		title = "Home folder",
		group = "Go",
		keys = { "cmd+shift+h" },
		when = function()
			return folder() and S.boot.home ~= nil
		end,
	},
	{ id = "refresh", title = "Read the folder again", group = "Go", keys = { "cmd+r" }, when = folder },
	{ id = "view_list", title = "Show as a list", group = "View", when = has_view("list") },
	{ id = "view_columns", title = "Show as columns", group = "View", when = has_view("columns") },
	{ id = "view_tree", title = "Show as a tree", group = "View", when = has_view("tree") },
	{ id = "view_icons", title = "Show as icons", group = "View", when = has_view("icons") },
	{ id = "side", title = "Show or hide the places", group = "View", keys = { "cmd+b" }, when = folder },
	{ id = "preview", title = "Show or hide the preview", group = "View", keys = { "cmd+shift+v" }, when = folder },
	{ id = "hidden", title = "Show or hide hidden names", group = "View", keys = { "cmd+shift+i" }, when = folder },
	{ id = "sort_name", title = "Sort by name", group = "Sort", when = folder },
	{ id = "sort_modified", title = "Sort by date modified", group = "Sort", when = folder },
	{ id = "sort_size", title = "Sort by size", group = "Sort", when = folder },
	{ id = "sort_kind", title = "Sort by kind", group = "Sort", when = folder },
	{ id = "filter", title = "Filter this folder", group = "Find", keys = { "cmd+f" }, when = folder },
	{
		id = "pdf_next",
		title = "Next page of the PDF",
		group = "Preview",
		keys = { "cmd+shift+down" },
		when = function()
			return folder() and commands.pdf_page(1)
		end,
	},
	{
		id = "pdf_previous",
		title = "Previous page of the PDF",
		group = "Preview",
		keys = { "cmd+shift+up" },
		when = function()
			return folder() and commands.pdf_page(-1)
		end,
	},
	{ id = "copy", title = "Copy", group = "Edit", keys = { "cmd+c" }, when = has_targets },
	{ id = "cut", title = "Cut", group = "Edit", keys = { "cmd+x" }, when = has_targets },
	{
		id = "paste",
		title = "Paste",
		group = "Edit",
		keys = { "cmd+v" },
		when = function()
			return acting() and S.clip ~= nil
		end,
	},
	{ id = "trash", title = "Move to the trash", group = "Edit", keys = { "cmd+backspace" }, when = has_targets },
	{ id = "undo", title = "Undo", group = "Edit", keys = { "cmd+z" }, when = acting },
	{ id = "redo", title = "Redo", group = "Edit", keys = { "cmd+shift+z" }, when = acting },
	{
		id = "rename",
		title = "Rename",
		group = "Edit",
		keys = { "f2" },
		when = function()
			return acting() and nav.cursor_entry() ~= nil
		end,
	},
	{ id = "new_folder", title = "New folder", group = "Edit", keys = { "cmd+alt+n" }, when = acting },
	{
		id = "cancel",
		title = "Cancel the work",
		hint = "Cancel",
		group = "Edit",
		keys = { "escape" },
		global = true,
		when = function()
			return S.busy ~= nil
		end,
	},
	-- A drag going out is stopped by the button of its strip and by this command, not by Escape: Escape leaves the field and
	-- closes what is open, one key and one meaning, and what is stopped is not brought back.
	{
		id = "stop_sending",
		title = "Stop sending",
		group = "Edit",
		when = function()
			return kit.sending()
		end,
	},
	{
		id = "edit",
		title = "Edit in textpen",
		group = "Open",
		keys = { "cmd+e" },
		when = function()
			local entry = acting() and nav.cursor_entry() or nil
			return entry ~= nil and not entry.dir
		end,
	},
	{ id = "terminal", title = "Terminal here", group = "Open", keys = { "cmd+j" }, when = acting },
	{ id = "palette", title = "Commands", hint = "Commands", group = "Help", keys = { "f1" }, global = true },
	{
		id = "help",
		title = "Keys",
		hint = "Keys",
		group = "Help",
		keys = { "cmd+?" },
		when = function()
			return S.boot ~= nil
		end,
	},
}

-- Whether the PDF in the preview has a page `by` pages from the one shown (set by the preview).
commands.pdf_page = function(_)
	return false
end

function commands.all()
	return TABLE
end

function commands.get(id)
	for _, command in TABLE do
		if command.id == id then
			return command
		end
	end
	return nil
end

-- The words of the first key of `id`, or nil.
function commands.first(id)
	local command = commands.get(id)
	return command ~= nil and command.keys ~= nil and command.keys[1] or nil
end

-- The first key of `id` as this keyboard writes it.
function commands.label(id)
	local first = commands.first(id)
	return first ~= nil and kit.keys_of(first) or nil
end

-- Whether `command` can be done now.
function commands.enabled(command)
	return command.when == nil or command.when() == true
end

-- The list for the library's `ui.commands`: what the host is given.
function commands.for_library()
	local out = {}
	for _, command in TABLE do
		if not command.native then
			out[#out + 1] = {
				id = command.id,
				title = command.title,
				group = command.group,
				keys = command.keys,
				global = command.global,
				when = function()
					return commands.enabled(command)
				end,
			}
		end
	end
	return out
end

-- The commands that can be done now and are not the cursor's keys, as the items of the palette.
function commands.items()
	local items = {}
	for _, command in TABLE do
		if not command.native and commands.enabled(command) then
			items[#items + 1] = { key = command.id, title = command.title, hint = command.group, keys = command.keys }
		end
	end
	return items
end

return commands
