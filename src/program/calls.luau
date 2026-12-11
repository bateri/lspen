-- What the page may ask of the program, and the state those calls share: the folder that is open, how it is
-- ordered and what is left out of it, and what lspen remembers. The page holds none of the folder but the
-- names it is showing: it asks for a window of them as the person scrolls.
-- The sentences, fields and failures of every call are in docs/calls.md.

local pencere = require("@pencere")
local fs, path, schema, text = pencere.fs, pencere.path, pencere.schema, pencere.text
local folder = require("folder")
local ops = require("ops")
local places = require("places")
local preview = require("preview")
local settings = require("settings")
local thumbs = require("thumbs")
local watch = require("watch")

local calls = {}

-- How many names a window has, at most, and how many `open` and `arrange` tell at once.
local WINDOW = 600
local FIRST = 300

-- How many paths `thumbs` is asked of at once.
local THUMBS = 40

type Open = {
	dir: string,
	all: { folder.Entry },
	shown: { folder.Entry },
	status: any,
}

local function failure(code: string, message: string)
	return pencere.failure(code, message)
end

-- Makes the calls and the topic of a program that remembers its settings in `options.config` (the app's
-- own folder of them where none is given) and starts in `options.start` (the home folder where none is).
function calls.new(options: { config: string?, start: string? }?)
	local given = options or {}
	local config = given.config
	if config == nil then
		local ok, dir = pcall(pencere.app.dir, "config")
		config = ok and dir or nil
	end
	local state = {
		kept = settings.load(config),
		open = nil :: Open?,
		filter = "",
		start = given.start ~= nil and path.normalize(path.absolute(path.expand(given.start) or given.start)) or nil,
	}

	-- The folder `given` names, made absolute: `~` is the home folder and a name without a path is below
	-- the folder that is open.
	local function resolve(wire: string): string
		local raw = text.from_wire(wire)
		local expanded = path.expand(raw) or raw
		local base = state.open ~= nil and state.open.dir or fs.cwd()
		return path.normalize(path.is_absolute(expanded) and expanded or path.join(base, expanded))
	end

	-- What was done to the files, to be undone and done again.
	local history = ops.history()

	local function how(): folder.Arrange
		return {
			sort = state.kept.sort,
			desc = state.kept.desc,
			hidden = state.kept.hidden,
			filter = state.filter,
		}
	end

	local function opened(): Open
		local open = state.open
		if open == nil then
			error(failure("invalid", "No folder is open."))
		end
		return open
	end

	-- What the page is told of the open folder, with the window of names that starts at `first`, moved to
	-- hold the name `keep` where it is not in it.
	local function told(first: number, keep: string?): any
		local open = opened()
		local at = nil
		if keep ~= nil then
			for index, entry in open.shown do
				if entry.name == keep then
					at = index
					break
				end
			end
			if at ~= nil and at > first + FIRST - 1 then
				first = math.max(at - FIRST // 2, 1)
			end
		end
		local up = path.dirname(open.dir)
		local status = open.status
		-- How many names the folder has that are not left out for being hidden: what a filter narrows.
		local visible = 0
		for _, entry in open.all do
			if state.kept.hidden or not entry.hidden then
				visible += 1
			end
		end
		return {
			dir = text.to_wire(open.dir),
			up = up ~= open.dir and text.to_wire(up) or nil,
			total = #open.shown,
			all = #open.all,
			visible = visible,
			first = first,
			at = at,
			entries = folder.wire(open.shown, first, first + FIRST - 1),
			git = status ~= nil and {
				branch = status.branch,
				ahead = status.ahead,
				behind = status.behind,
				changed = status.changed,
			} or nil,
			sort = state.kept.sort,
			desc = state.kept.desc,
			hidden = state.kept.hidden,
			filter = state.filter,
		}
	end

	local function read(dir: string)
		local all, status = folder.read(dir)
		state.open = { dir = dir, all = all, shown = folder.arrange(all, how()), status = status }
	end

	local served = {}

	-- The first thing the page asks: where it is, what machine it is on, and what lspen remembers.
	served.start = {
		run = function(_: any)
			local home = pencere.os.home()
			local dir = (state.open ~= nil and state.open.dir) or state.start or home or fs.cwd()
			return {
				dir = text.to_wire(dir),
				home = home ~= nil and text.to_wire(home) or nil,
				host = pencere.os.hostname(),
				user = pencere.os.username(),
				remote = ops.getenv("SSH_CONNECTION") ~= nil,
				kept = state.kept,
			}
		end,
	}

	-- Opens a folder: the names are read again, git's word with them, and the filter is cleared.
	served.open = {
		params = schema.object({ dir = schema.string(), keep = schema.optional(schema.string()) }),
		run = function(p: any)
			local dir = resolve(p.dir)
			preview.release()
			thumbs.release()
			state.filter = ""
			read(dir)
			settings.remember(state.kept, dir)
			settings.save(state.kept, config)
			return told(1, p.keep)
		end,
	}

	-- The same folder, read again (it changed), with the name `keep` kept in view.
	served.refresh = {
		params = schema.object({ keep = schema.optional(schema.string()) }),
		run = function(p: any)
			read(opened().dir)
			return told(1, p.keep)
		end,
	}

	-- The names of another folder, for the tree (the folder opened in it) and for the columns (the folders on the way
	-- to the one that is open): the first window of them, in the order and with the hidden names left out as the open
	-- folder is, with no filter. `git` asks git's word on them too.
	served.children = {
		params = schema.object({ dir = schema.string(), git = schema.optional(schema.boolean) }),
		run = function(p: any)
			local dir = resolve(p.dir)
			local all = folder.read(dir, p.git == true)
			local shown = folder.arrange(
				all,
				{ sort = state.kept.sort, desc = state.kept.desc, hidden = state.kept.hidden, filter = "" }
			)
			return {
				dir = text.to_wire(dir),
				total = #shown,
				entries = folder.wire(shown, 1, WINDOW),
			}
		end,
	}

	-- The small pictures of the files the page is drawing as tiles, `{ [path] = { name, width, height } }`.
	served.thumbs = {
		params = schema.object({ paths = schema.array(schema.string(), { max = THUMBS }) }),
		cancel = true,
		run = function(p: any)
			local paths = {}
			for _, wire in p.paths do
				table.insert(paths, text.from_wire(wire))
			end
			return { thumbs = thumbs.of(paths) }
		end,
	}

	-- A window of the names that are shown, from `first` to `last`.
	served.window = {
		params = schema.object({ first = schema.integer({ min = 1 }), last = schema.integer({ min = 1 }) }),
		run = function(p: any)
			local open = opened()
			local last = math.min(p.last, p.first + WINDOW - 1)
			return { first = p.first, entries = folder.wire(open.shown, p.first, last), total = #open.shown }
		end,
	}

	-- How the names are ordered and which are left out: the sort and its direction, whether hidden names are
	-- shown, and the filter. What is said is kept; `keep` is the name the cursor is on.
	served.arrange = {
		params = schema.object({
			sort = schema.optional(schema.enum({ "name", "modified", "size", "kind" })),
			desc = schema.optional(schema.boolean),
			hidden = schema.optional(schema.boolean),
			filter = schema.optional(schema.string()),
			keep = schema.optional(schema.string()),
		}),
		run = function(p: any)
			local open = opened()
			if p.sort ~= nil then
				state.kept.sort = p.sort
			end
			if p.desc ~= nil then
				state.kept.desc = p.desc
			end
			if p.hidden ~= nil then
				state.kept.hidden = p.hidden
			end
			if p.filter ~= nil then
				state.filter = text.from_wire(p.filter)
			end
			open.shown = folder.arrange(open.all, how())
			settings.save(state.kept, config)
			return told(1, p.keep)
		end,
	}

	-- The file the cursor is on, for the preview.
	served.preview = {
		params = schema.object({ path = schema.string() }),
		cancel = true,
		run = function(p: any)
			return preview.of(text.from_wire(p.path))
		end,
	}

	-- No preview: what the view held for it is let go.
	served.unpreview = {
		run = function(_: any)
			preview.release()
			return {}
		end,
	}

	-- The places, the projects and the disk.
	served.places = {
		run = function(_: any)
			local open = state.open
			return places.list(open ~= nil and open.dir or fs.cwd(), state.kept.recent)
		end,
	}

	-- What lspen remembers of the way it is shown: the view, the side and the preview.
	served.remember = {
		params = schema.object({
			view = schema.optional(schema.enum({ "list", "columns", "tree", "icons" })),
			side = schema.optional(schema.boolean),
			preview = schema.optional(schema.boolean),
		}),
		run = function(p: any)
			for _, name in { "view", "side", "preview" } do
				if p[name] ~= nil then
					state.kept[name] = p[name]
				end
			end
			settings.save(state.kept, config)
			return {}
		end,
	}

	-- The paths of the page (wire text) as the program reads them.
	local function paths_of(wire: { string }): { string }
		local out = {}
		for _, each in wire do
			table.insert(out, text.from_wire(each))
		end
		return out
	end

	-- Moves or copies names into a folder: what is taken there is left and told in `exists`, until the page says
	-- to `replace` it (the name in the way goes to the trash) or to `keep_both`. Given up, it stops at the next name or
	-- the next step of a copy (`call.cancelled` is asked, the task is not cancelled: what it has begun it ends, so that
	-- what was done is told to undo) and what was done stays.
	served.transfer = {
		params = schema.object({
			paths = schema.array(schema.string()),
			to = schema.string(),
			copy = schema.optional(schema.boolean),
			replace = schema.optional(schema.boolean),
			keep_both = schema.optional(schema.boolean),
		}),
		run = function(p: any, call: any)
			local to = resolve(p.to)
			return ops.transfer(
				history,
				paths_of(p.paths),
				to,
				{ copy = p.copy, replace = p.replace, keep_both = p.keep_both },
				call
			)
		end,
	}

	-- What the person dropped on the view, written into a folder. `files` are `{ handle?, name, size?, path? }`.
	served.receive = {
		params = schema.object({
			files = schema.array(schema.object({
				handle = schema.optional(schema.string()),
				name = schema.string(),
				size = schema.optional(schema.number()),
				path = schema.optional(schema.string()),
			})),
			to = schema.string(),
			replace = schema.optional(schema.boolean),
			keep_both = schema.optional(schema.boolean),
		}),
		run = function(p: any, call: any)
			return ops.receive_files(
				history,
				p.files,
				resolve(p.to),
				{ replace = p.replace, keep_both = p.keep_both },
				call
			)
		end,
	}

	served.trash = {
		params = schema.object({ paths = schema.array(schema.string()) }),
		run = function(p: any)
			return ops.to_trash(history, paths_of(p.paths))
		end,
	}

	served.mkdir = {
		params = schema.object({ dir = schema.string(), name = schema.string() }),
		run = function(p: any)
			return ops.make_folder(history, resolve(p.dir), text.from_wire(p.name))
		end,
	}

	served.rename = {
		params = schema.object({ path = schema.string(), name = schema.string() }),
		run = function(p: any)
			return ops.rename(history, text.from_wire(p.path), text.from_wire(p.name))
		end,
	}

	served.undo = {
		run = function(_: any)
			return history.undo()
		end,
	}

	served.redo = {
		run = function(_: any)
			return history.redo()
		end,
	}

	-- Opens a file or a place elsewhere: `enter` is what Enter does to a file (text in an editor, the rest in the
	-- system's program, or sent to the machine of the person from a server), `edit` the editor for any file, and
	-- `terminal` a terminal in `dir`.
	served.launch = {
		params = schema.object({
			action = schema.enum({ "enter", "edit", "terminal" }),
			path = schema.optional(schema.string()),
			dir = schema.optional(schema.string()),
		}),
		run = function(p: any)
			local dir = p.dir ~= nil and resolve(p.dir) or opened().dir
			if p.action == "terminal" then
				return ops.terminal(dir)
			end
			if p.path == nil then
				error(failure("invalid", "There is no file to open."))
			end
			-- A path that is always a whole one (it never begins with a dash), and only a plain file is read: a pipe or a
			-- device would be waited on for ever.
			local where = resolve(p.path)
			local stat = fs.stat(where)
			if stat == nil then
				error(failure("not-found", "It is not there any more."))
			elseif stat.kind == "dir" then
				error(failure("invalid", "That is a folder."))
			elseif stat.kind ~= "file" then
				error(failure("invalid", "That is not a plain file."))
			end
			if p.action == "edit" or ops.is_text(where) then
				return ops.edit(where, path.dirname(where))
			elseif ops.getenv("SSH_CONNECTION") ~= nil then
				return { how = "send" }
			end
			return ops.open_with_system(where)
		end,
	}

	-- Writes a file to the place the person chose in the Save panel of the terminal (a file of a server, taken
	-- to the machine of the person).
	served.send = {
		params = schema.object({ handle = schema.string(), path = schema.string() }),
		run = function(p: any)
			return { size = ops.send(p.handle, text.from_wire(p.path)) }
		end,
	}

	-- Writes what the person dragged out of the view to the place an application asked for (Finder, Mail): the plain
	-- file at `path` goes to the place `handle` names, which the terminal made for the view and no other, or the folder
	-- (`folder`, which the page says it carried as one) with what is in it, a link made as the link it is. The kind of
	-- the thing at `path` is looked at without following a link, so that what was a file or a folder when the drag began
	-- and is another thing now (a link to somewhere else, a file where a folder was) is turned away, not sent. The
	-- page tells how far each is (`progress`: the bytes sent and, of a folder, the bytes it has in all, read before it is
	-- sent) and gives it up (`stopped`) by cancelling the call: a folder is given up at the file it is on, and nothing of
	-- it stays; a file that is going is written whole (the terminal's writing of one cannot be stopped from here).
	served.deliver = {
		params = schema.object({
			handle = schema.string(),
			path = schema.string(),
			folder = schema.optional(schema.boolean),
		}),
		cancel = true,
		run = function(p: any, call: any)
			local where = resolve(p.path)
			local stat = fs.lstat(where)
			if stat == nil then
				error(failure("not-found", "It is not there any more."))
			end
			local is_folder = stat.kind == "dir"
			if (not is_folder and stat.kind ~= "file") or is_folder ~= (p.folder == true) then
				error(failure("invalid", "That is not what was dragged."))
			end
			if is_folder then
				return ops.deliver_folder(p.handle, where, call)
			end
			return { size = ops.deliver_file(p.handle, where, stat.size, call) }
		end,
	}

	return {
		calls = served,
		topics = { changes = { params = schema.object({ dir = schema.string() }), run = watch.run } },
	}
end

return calls
