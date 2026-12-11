-- What the person does to the files: move and copy (names that are taken are never written over unless the person
-- said so, and then what was there goes to the trash, so that undo brings both back), the trash, new folders,
-- names, what is dropped on the view, and what is opened elsewhere (an editor, a terminal, the system's own
-- program). Every change that was done can be taken back, and done again, by `undo` and `redo`.
-- The words and fields of the calls are in docs/calls.md.

local pencere = require("@pencere")
local fs, files, path, process, text = pencere.fs, pencere.files, pencere.path, pencere.process, pencere.text

local ops = {}

-- The few things that leave the program, as fields so that a test puts its own in their place: nothing of a test
-- reaches the person's trash, their editor or their terminal.
ops.trash = function(where: string): any
	return fs.trash(where)
end
ops.untrash = function(entry: any)
	fs.untrash(entry)
end
ops.receive = function(handle: any, to: string, options: any): number
	return files.receive(handle, to, options)
end
ops.send = function(handle: any, from: string, options: any?): number
	return files.send(handle, from, options)
end
ops.send_folder = function(handle: any, from: string, options: any?): any
	return files.send_folder(handle, from, options)
end
ops.run = function(argv: { string }, cwd: string?): any
	return process.run({ argv = argv, cwd = cwd, timeout = 10 })
end
ops.handoff = function(options: any): any
	return pencere.handoff(options)
end
ops.which = function(name: string): string?
	return process.which(name)
end
ops.getenv = function(name: string): string?
	return pencere.env.get(name)
end

local function failure(code: string, message: string)
	return pencere.failure(code, message)
end

-- What `code` and `message` of a failure of the files are, as the words a person is told.
local function why(err: any): (string, string)
	if type(err) == "table" then
		return err.code or "io", err.message or tostring(err.code)
	end
	return "io", tostring(err)
end

-- --- What an application is given of a drag out of the view ---------------------------------------------------------

-- How long, in seconds, the page is left between two tellings of how far a delivery is: a file or a folder in many parts
-- does not make as many messages, and the page is drawn again a few times a second, not at every part.
local REPORT_EVERY = 0.25

-- How long the bytes of a folder are counted for at the most, in seconds: the terminal gives a place up that hears nothing
-- for a while, and the count comes before the first thing is sent. A folder that takes longer is sent with its bytes not told.
ops.count_seconds = 2

-- What the page is told of the left out of a folder, at the most (an answer is no more than a message may hold).
local LEFT_OUT_TOLD = 200

-- What tells the page how far a delivery is from the bytes sent (`total` of them in all, where it is known), and says
-- `false` once the page gave the call up, which gives a folder up.
local function reporter(call: any, total: number?): (number) -> boolean
	local told, last = nil, nil
	return function(sent: number): boolean
		if call.cancelled then
			return false
		end
		-- The terminal's program asks before each entry of a folder, with the bytes out so far: the same number again
		-- is nothing new, and a tree of many small entries is not a message for each.
		if sent == last then
			return true
		end
		local now = pencere.time.monotonic()
		if told == nil or now - told >= REPORT_EVERY or sent == total then
			told, last = now, sent
			call:progress(sent, total)
		end
		return true
	end
end

-- Writes the plain file at `from`, `size` bytes, to the place `handle` names.
function ops.deliver_file(handle: any, from: string, size: number, call: any): number
	return ops.send(handle, from, { progress = reporter(call, size) })
end

-- Writes the folder at `from` to the place `handle` names, with what is in it. Its bytes in all are counted first
-- (a link is no more than a link, and what cannot be read is not counted), so that the page can say how far it is;
-- where they cannot be counted in `ops.count_seconds` they are not told. What the terminal did not take, or this program could not read, is
-- in `left_out`, as `{ path, reason }` (the first of them, and how many there were in all).
function ops.deliver_folder(handle: any, from: string, call: any): any
	local began = pencere.time.monotonic()
	local bytes = 0
	local counted = pcall(fs.walk, from, {
		on_entries = function(entries)
			-- What is sent is the bytes of the files: a link's own size and a folder's are not among them.
			for _, entry in entries do
				if entry.kind == "file" and entry.size ~= nil then
					bytes += entry.size
				end
			end
			return not call.cancelled and pencere.time.monotonic() - began < ops.count_seconds
		end,
	})
	local total = if counted then bytes else nil
	local sent = ops.send_folder(handle, from, { progress = reporter(call, total) })
	local left = {}
	for index, each in sent.left_out or {} do
		if index > LEFT_OUT_TOLD then
			break
		end
		left[index] = { path = text.to_wire(each.path), reason = each.reason }
	end
	return {
		folder = true,
		bytes = sent.bytes,
		files = sent.files,
		folders = sent.folders,
		links = sent.links,
		left_out = left,
		left_out_count = sent.left_out ~= nil and #sent.left_out or 0,
	}
end

local function taken(where: string): boolean
	local ok, stat = pcall(fs.lstat, where)
	return ok and stat ~= nil
end

-- A name made of one part that names a file: no slash, not `.` or `..`, nothing the system cannot hold.
function ops.valid_name(name: any): boolean
	if type(name) ~= "string" or name == "" or name == "." or name == ".." or #name > 255 then
		return false
	end
	return string.find(name, "[%z\1-\31/\127]") == nil
end

-- A name that is not taken in `dir`, as near `name` as it can be: "a.txt" is "a 2.txt", then "a 3.txt".
local function free_name(dir: string, name: string): string
	local stem, ext = string.match(name, "^(.+)(%.[^.]+)$")
	if stem == nil then
		stem, ext = name, ""
	end
	local number = 2
	while true do
		local candidate = stem .. " " .. number .. ext
		if not taken(path.join(dir, candidate)) then
			return candidate
		end
		number += 1
	end
end

type Record = { title: string, undo: () -> (), redo: () -> () }

-- The history of one program: what was done, and what was undone and may be done again.
function ops.history()
	local past: { Record } = {}
	local future: { Record } = {}
	local history = {}

	-- A change that was done: it can be taken back, and a new change ends what was undone.
	function history.record(record: Record)
		table.insert(past, record)
		future = {}
	end

	-- Takes back the last change, or says there is none: `{ none = true }`. A change that could not be taken back as a
	-- whole stays where it was, with what was taken back left so (the names that are back are not asked again), and the
	-- failure is raised.
	function history.undo(): any
		local record = table.remove(past)
		if record == nil then
			return { none = true }
		end
		local ok, err = pcall(record.undo)
		if not ok then
			table.insert(past, record)
			error(err, 0)
		end
		table.insert(future, record)
		return { title = record.title }
	end

	function history.redo(): any
		local record = table.remove(future)
		if record == nil then
			return { none = true }
		end
		local ok, err = pcall(record.redo)
		if not ok then
			table.insert(future, record)
			error(err, 0)
		end
		table.insert(past, record)
		return { title = record.title }
	end

	function history.depth(): (number, number)
		return #past, #future
	end

	return history
end

-- What was put where, as the page is told it.
local function wire_pairs(list: { { from: string, to: string } }): { any }
	local out = {}
	for _, each in list do
		table.insert(out, { from = text.to_wire(each.from), to = text.to_wire(each.to) })
	end
	return out
end

local function many(count: number, word: string): string
	return count == 1 and ("1 " .. word) or (count .. " " .. word .. "s")
end

-- Puts every name of `moves` ({ from, to, was? }) to rights again, in the other direction: `from` is where it is.
local function put_back(list: { { from: string, to: string, was: any } })
	local first = nil
	for index = #list, 1, -1 do
		local each = list[index]
		-- A name that is back already (an undo that stopped halfway) is not moved again; one that cannot be moved leaves
		-- the others to be, and its failure is raised at the end.
		local ok, err = pcall(function()
			if taken(each.to) then
				fs.move(each.to, each.from)
			end
			if each.was ~= nil then
				ops.untrash(each.was)
				each.was = nil
			end
		end)
		if not ok and first == nil then
			first = err
		end
	end
	if first ~= nil then
		error(first, 0)
	end
end

-- Whether `inner` is `outer` or stands inside it, by the way the two are written and by the files they are.
local function within(inner: string, outer: string): boolean
	if inner == outer or string.sub(inner, 1, #outer + 1) == outer .. "/" then
		return true
	end
	return taken(inner) and taken(outer) and fs.same(inner, outer)
end

-- What a name that was copied or moved and has not come to be is left as: the half of it a failed copy left where
-- the name was to go is put in the trash (nothing is lost with it), and what was replaced is put back.
local function clean_up(from: string, target: string, was: any, copy: boolean): string?
	if taken(target) and (copy or taken(from)) then
		pcall(ops.trash, target)
	end
	if was ~= nil then
		local ok = pcall(ops.untrash, was)
		if not ok then
			return " What was there is in the trash."
		end
	end
	return nil
end

-- What is done again of names that were copied, each `{ from, to, was?, replaced, copied, gone? }`: it is put back out
-- of the trash where undo put it, else copied from where it came from (a name that only came by its bytes is not).
local function undo_copies(done: { any })
	for _, each in done do
		if each.copied ~= false then
			if taken(each.to) then
				each.gone = ops.trash(each.to)
			end
			each.copied = false
		end
		if each.was ~= nil then
			ops.untrash(each.was)
			each.was = nil
		end
	end
end

local function redo_copies(done: { any })
	for _, each in done do
		if each.copied == false then
			-- What the first time replaced is replaced again; a name that has come to be there since is not written over.
			if each.replaced and taken(each.to) then
				each.was = ops.trash(each.to)
			end
			local ok, err = pcall(function()
				if each.gone ~= nil then
					ops.untrash(each.gone)
				elseif each.from ~= "" and taken(each.from) then
					fs.copy(each.from, each.to)
				else
					error(failure("not-found", "There is nothing left to copy it from."))
				end
			end)
			if not ok then
				if each.was ~= nil then
					pcall(ops.untrash, each.was)
					each.was = nil
				end
				error(err, 0)
			end
			each.gone = nil
			each.copied = true
		end
	end
end

-- Where the transferred names go: the names of `sources` in the folder `to`, moved or copied. `options`: `copy`;
-- `replace` (what is in the way goes to the trash first); `keep_both` (the name is changed to one that is free);
-- neither, and a name that is taken is left alone and told in `exists`. `call` hears how far it is and whether the
-- person gave it up. The answer: { done = { { from, to } }, exists = { { name, path } }, failed = { { name, code,
-- message } }, stopped }.
function ops.transfer(history: any, sources: { string }, to: string, options: any, call: any): any
	local copy = options.copy == true
	local done, exists, failed = {}, {}, {}
	local stopped = false
	for index, from in sources do
		local name = path.basename(from)
		local target = path.join(to, name)
		local was = nil
		local skip = false
		if within(to, from) then
			-- A folder is not put into itself, and what is put into a folder that holds it is not replaced by itself.
			table.insert(failed, {
				name = text.to_wire(name),
				code = "invalid",
				message = "A folder cannot be put into itself.",
			})
			skip = true
		elseif path.dirname(from) == to then
			if copy then
				target = path.join(to, free_name(to, name))
			else
				-- Moved where it already is: nothing to do.
				skip = true
			end
		elseif taken(target) then
			if options.keep_both then
				target = path.join(to, free_name(to, name))
			elseif options.replace and within(from, target) then
				-- What is to be replaced is the name itself, or holds it: it is left, and told.
				table.insert(failed, {
					name = text.to_wire(name),
					code = "invalid",
					message = "That name is the one that would be replaced, or is in it.",
				})
				skip = true
			elseif options.replace then
				local ok, entry = pcall(ops.trash, target)
				if ok then
					was = entry
				else
					local code, message = why(entry)
					table.insert(failed, { name = text.to_wire(name), code = code, message = message })
					skip = true
				end
			else
				table.insert(exists, { name = text.to_wire(name), path = text.to_wire(from) })
				skip = true
			end
		end
		if not skip then
			call:progress(index - 1, #sources, text.to_wire(name))
			local function advance(report: any): boolean
				if report ~= nil and report.total ~= nil and report.total > 0 then
					call:progress(index - 1 + report.done / report.total, #sources, text.to_wire(name))
				end
				return not call.cancelled
			end
			local ok, err
			if copy then
				ok, err = pcall(fs.copy, from, target, { progress = advance })
			else
				ok, err = pcall(fs.move, from, target, { progress = advance })
			end
			if ok then
				table.insert(done, { from = from, to = target, was = was, replaced = was ~= nil, copied = true })
			else
				local code, message = why(err)
				local left = clean_up(from, target, was, copy)
				if code == "stopped" or call.cancelled then
					stopped = true
					break
				end
				table.insert(failed, { name = text.to_wire(name), code = code, message = message .. (left or "") })
			end
		end
		if call.cancelled then
			stopped = true
			break
		end
	end
	if #done > 0 then
		local title = (copy and "Copied " or "Moved ") .. many(#done, "name")
		history.record({
			title = title,
			undo = function()
				if copy then
					undo_copies(done)
				else
					put_back(done)
				end
			end,
			redo = function()
				if copy then
					redo_copies(done)
					return
				end
				for _, each in done do
					-- A name that is where it was to go has been done again (a redo that stopped halfway).
					if taken(each.from) then
						-- What the first time replaced is replaced again; a name that has come to be there since is
						-- not written over (the failure `exists` is raised).
						if each.replaced and taken(each.to) then
							each.was = ops.trash(each.to)
						end
						local ok, err = pcall(fs.move, each.from, each.to)
						if not ok then
							if each.was ~= nil then
								pcall(ops.untrash, each.was)
								each.was = nil
							end
							error(err, 0)
						end
					elseif not taken(each.to) then
						error(failure("not-found", "A name that was moved is not there any more."))
					end
				end
			end,
		})
	end
	return {
		done = wire_pairs(done),
		exists = exists,
		failed = failed,
		stopped = stopped,
		copy = copy,
	}
end

-- Puts the names in the trash; what went is told, and a name that could not goes in `failed`.
function ops.to_trash(history: any, paths: { string }): any
	local gone, failed = {}, {}
	for _, where in paths do
		local ok, entry = pcall(ops.trash, where)
		if ok then
			table.insert(gone, entry)
		else
			local code, message = why(entry)
			table.insert(failed, { name = text.to_wire(path.basename(where)), code = code, message = message })
		end
	end
	if #gone > 0 then
		history.record({
			title = "Moved " .. many(#gone, "name") .. " to the trash",
			undo = function()
				for index = #gone, 1, -1 do
					ops.untrash(gone[index])
				end
			end,
			redo = function()
				for index, entry in gone do
					gone[index] = ops.trash(entry.from)
				end
			end,
		})
	end
	return { trashed = #gone, failed = failed }
end

-- A folder of the name `name` in `dir`.
function ops.make_folder(history: any, dir: string, name: string): any
	if not ops.valid_name(name) then
		error(failure("invalid", "That is not a name a folder can have."))
	end
	local made = path.join(dir, name)
	fs.mkdir(made, { parents = false, exclusive = true })
	history.record({
		title = "Made the folder " .. name,
		undo = function()
			fs.remove(made)
		end,
		redo = function()
			fs.mkdir(made, { parents = false, exclusive = true })
		end,
	})
	return { path = text.to_wire(made) }
end

-- The name `from` has, changed to `name` where it is: a name that is taken is left alone.
function ops.rename(history: any, from: string, name: string): any
	if not ops.valid_name(name) then
		error(failure("invalid", "That is not a name a file can have."))
	end
	local to = path.join(path.dirname(from), name)
	if to == from then
		return { path = text.to_wire(to) }
	end
	-- The same file under another way of writing the name (a capital) is the one being renamed, not one in the way.
	if taken(to) and not fs.same(from, to) then
		error(failure("exists", "A name \u{201C}" .. name .. "\u{201D} is there already."))
	end
	fs.rename(from, to)
	history.record({
		title = "Renamed " .. path.basename(from),
		undo = function()
			fs.rename(to, from)
		end,
		redo = function()
			fs.rename(from, to)
		end,
	})
	return { path = text.to_wire(to) }
end

-- Writes what the person dropped on the view into `to`. Each of `given` is `{ handle?, name, size?, path? }`:
-- where `path` is known (a program of the person's machine) the file, or the folder, is copied from there. The
-- answer is that of `transfer`.
function ops.receive_files(history: any, given: { any }, to: string, options: any, call: any): any
	local done, exists, failed = {}, {}, {}
	local stopped = false
	for index, each in given do
		local wanted = text.from_wire(each.name or "")
		local name = files.safe_name(wanted)
		local target = path.join(to, name)
		local was = nil
		local skip = false
		if taken(target) then
			if options.keep_both then
				target = path.join(to, free_name(to, name))
			elseif options.replace then
				local ok, entry = pcall(ops.trash, target)
				if ok then
					was = entry
				else
					local code, message = why(entry)
					table.insert(failed, { name = text.to_wire(name), code = code, message = message })
					skip = true
				end
			else
				table.insert(exists, { name = text.to_wire(name), index = index })
				skip = true
			end
		end
		if not skip then
			call:progress(index - 1, #given, text.to_wire(name))
			local ok, err
			if each.handle ~= nil then
				ok, err = pcall(ops.receive, each.handle, target, {
					path = each.path ~= nil and text.from_wire(each.path) or nil,
					size = each.size,
					progress = function(_: number): boolean
						return not call.cancelled
					end,
				})
			elseif each.path ~= nil and ops.getenv("SSH_CONNECTION") ~= nil then
				-- The path is one of the machine of the person, which this one over a connection does not have.
				ok, err =
					false, { code = "unsupported", message = "A folder cannot be dropped on a pane over a connection." }
			elseif each.path ~= nil then
				ok, err = pcall(fs.copy, text.from_wire(each.path), target)
			else
				ok, err = false, { code = "unsupported", message = "Only the name of it came." }
			end
			if ok then
				table.insert(done, {
					from = text.from_wire(each.path or ""),
					to = target,
					was = was,
					replaced = was ~= nil,
					copied = true,
				})
			else
				local code, message = why(err)
				local left = clean_up("", target, was, true)
				if code == "stopped" or code == "cancelled" or call.cancelled then
					stopped = true
					break
				end
				table.insert(failed, { name = text.to_wire(name), code = code, message = message .. (left or "") })
			end
		end
	end
	if #done > 0 then
		history.record({
			title = "Added " .. many(#done, "name"),
			undo = function()
				undo_copies(done)
			end,
			redo = function()
				redo_copies(done)
			end,
		})
	end
	return { done = wire_pairs(done), exists = exists, failed = failed, stopped = stopped, copy = true }
end

-- --- What is opened elsewhere ---------------------------------------------------------------------------------

-- Whether the pane is one of bateri's, which can put a pane beside this one.
local function in_bateri(): boolean
	local url = ops.getenv("BATERI_TAB_URL") or ops.getenv("LC_BATERI_TAB_URL")
	return url ~= nil and url ~= "" and ops.which("bateri") ~= nil
end

-- Whether `where` is text a person reads: its first bytes are valid text.
function ops.is_text(where: string): boolean
	local ok, head = pcall(fs.read, where, { length = 8192 })
	if not ok then
		return false
	end
	local whole, valid = text.valid(head)
	return whole or #head - valid <= 3
end

-- A command line as words: what `$EDITOR` says ("code -w") is the program and what it is given.
local function words_of(line: string): { string }
	local out = {}
	for word in string.gmatch(line, "%S+") do
		table.insert(out, word)
	end
	return out
end

-- Opens the file `where` in an editor: textpen beside this pane in bateri, else the terminal given to the editor
-- until it ends (textpen, `$VISUAL`, `$EDITOR`). The program is the one named; the path comes after `--`.
function ops.edit(where: string, dir: string): any
	if in_bateri() and ops.which("textpen") ~= nil then
		local ran = ops.run({ "bateri", "split", "--right", "--focus", "--cwd", dir, "--", "textpen", where }, dir)
		if not ran.ok then
			error(failure("io", "bateri could not open a pane: " .. (ran.stderr or "")))
		end
		return { how = "split" }
	end
	local argv = nil
	if ops.which("textpen") ~= nil then
		argv = { "textpen", where }
	else
		local editor = ops.getenv("VISUAL") or ops.getenv("EDITOR")
		if editor ~= nil and editor ~= "" then
			argv = words_of(editor)
			table.insert(argv, where)
		end
	end
	if argv == nil then
		error(failure("unsupported", "There is no editor: install textpen or set $EDITOR."))
	end
	ops.handoff({ argv = argv, cwd = dir })
	return { how = "handoff" }
end

-- A terminal in `dir`: a pane of bateri's below this one, else the shell, given the terminal until it ends.
function ops.terminal(dir: string): any
	if in_bateri() then
		local ran = ops.run({ "bateri", "split", "--below", "--focus", "--cwd", dir }, dir)
		if not ran.ok then
			error(failure("io", "bateri could not open a pane: " .. (ran.stderr or "")))
		end
		return { how = "split" }
	end
	local shell = ops.getenv("SHELL")
	if shell == nil or shell == "" then
		shell = "/bin/sh"
	end
	ops.handoff({ argv = { shell }, cwd = dir })
	return { how = "handoff" }
end

-- Opens the file in the program the system has for it (on this machine only: from a server it is sent to the
-- machine of the person, which is the page's and the terminal's affair).
function ops.open_with_system(where: string): any
	local opener = ops.which("open") or ops.which("xdg-open")
	if opener == nil then
		error(failure("unsupported", "This machine has no program that opens files."))
	end
	local ran = ops.run({ opener, where }, nil)
	if not ran.ok then
		error(failure("io", "It could not be opened."))
	end
	return { how = "system" }
end

return ops
