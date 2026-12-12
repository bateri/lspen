-- Tests of the page of lspen. `pencere test` runs every *_test.lua file in this directory: the page is opened under
-- the host with no screen (the kit's own interpreter, laid out and scrolled as a terminal does it) and the test does
-- to it what a person does. The program is a stand-in made of the calls the page makes, over a tree of names that is
-- in the test: nothing here reads a file of the person's.

local test = require("pencere.test")
local expect = test.expect
local pencere = require("pencere")
local fs, path = pencere.fs, pencere.path

-- The tree: folders by path, each with its names. A name has `dir`, `size`, `modified`, and what git or the folder
-- says of it.
local function tree()
	return {
		["/home/me"] = {
			{ name = "Documents", dir = true, size = 0, modified = 1000 },
			{ name = "Projects", dir = true, size = 0, modified = 3000 },
			{ name = "notes.md", size = 1200, modified = 2000 },
			{ name = "photo.png", size = 90000, modified = 500 },
			{ name = "archive.pdf", size = 700000, modified = 4000 },
			{ name = "main.rs", size = 300, modified = 9000, git = "M" },
			{ name = ".profile", size = 20, modified = 100, hidden = true },
		},
		["/home/me/Documents"] = {
			{ name = "report.txt", size = 5000, modified = 100 },
			{ name = "todo.md", size = 40, modified = 200 },
		},
		["/home/me/Projects"] = {},
		["/"] = { { name = "home", dir = true, size = 0, modified = 1 } },
		["/home"] = { { name = "me", dir = true, size = 0, modified = 1 } },
	}
end

local function parent(dir)
	if dir == "/" then
		return nil
	end
	local up = string.match(dir, "^(.*)/[^/]+$")
	return up == "" and "/" or up
end

-- A stand-in program: the calls of docs/calls.md over `files`, each a function of its params. `told` gives what the
-- real program would give of the folder that is open. `options.preview` is what the call `preview` answers by name.
-- The calls named in `options.hold` are not answered of themselves: each waits for the test to answer it (`answer_all`),
-- and the stand-in's own answer is in `held`, to answer it with.
local function program(options)
	options = options or {}
	local files = options.files or tree()
	local state = {
		dir = nil,
		sort = "name",
		desc = false,
		hidden = false,
		filter = "",
		kept = { view = options.view or "list", side = true, preview = true },
	}

	local function shown()
		local out = {}
		local needle = string.lower(state.filter)
		for _, entry in ipairs(files[state.dir] or {}) do
			if
				(state.hidden or not entry.hidden)
				and (needle == "" or string.find(string.lower(entry.name), needle, 1, true))
			then
				table.insert(out, entry)
			end
		end
		table.sort(out, function(a, b)
			if (a.dir or false) ~= (b.dir or false) then
				return a.dir == true
			end
			local x, y = a.name, b.name
			if state.sort == "size" and not (a.dir and b.dir) and a.size ~= b.size then
				x, y = a.size, b.size
			elseif state.sort == "modified" and a.modified ~= b.modified then
				x, y = a.modified, b.modified
			end
			if x == y then
				return a.name < b.name
			end
			if state.desc then
				return x > y
			end
			return x < y
		end)
		return out
	end

	local function told(keep)
		local list = shown()
		local at = nil
		for place, entry in ipairs(list) do
			if entry.name == keep then
				at = place
			end
		end
		local visible = 0
		for _, entry in ipairs(files[state.dir] or {}) do
			if state.hidden or not entry.hidden then
				visible += 1
			end
		end
		local entries = {}
		for _, entry in ipairs(list) do
			table.insert(entries, {
				name = entry.name,
				dir = entry.dir or false,
				size = entry.size,
				modified = entry.modified,
				hidden = entry.hidden or false,
				link = entry.link or false,
				git = entry.git,
			})
		end
		return {
			dir = state.dir,
			up = parent(state.dir),
			total = #list,
			all = #(files[state.dir] or {}),
			visible = visible,
			first = 1,
			at = at,
			entries = entries,
			git = options.git,
			sort = state.sort,
			desc = state.desc,
			hidden = state.hidden,
			filter = state.filter,
		}
	end

	local calls = {}
	function calls.start()
		return {
			dir = state.dir or options.start or "/home/me",
			home = "/home/me",
			host = "box",
			user = "me",
			remote = options.remote or false,
			kept = state.kept,
		}
	end
	function calls.open(params)
		if files[params.dir] == nil then
			error({ code = "not-found", message = "There is nothing there." })
		end
		state.dir, state.filter = params.dir, ""
		return told(params.keep)
	end
	function calls.refresh(params)
		return told(params.keep)
	end
	function calls.window(params)
		local reply = told(nil)
		return { first = params.first, entries = reply.entries, total = reply.total }
	end
	function calls.arrange(params)
		for _, name in ipairs({ "sort", "desc", "hidden", "filter" }) do
			if params[name] ~= nil then
				state[name] = params[name]
			end
		end
		return told(params.keep)
	end
	function calls.children(params)
		local list = {}
		for _, entry in ipairs(files[params.dir] or {}) do
			if state.hidden or not entry.hidden then
				table.insert(list, entry)
			end
		end
		table.sort(list, function(a, b)
			if (a.dir or false) ~= (b.dir or false) then
				return a.dir == true
			end
			return a.name < b.name
		end)
		local entries = {}
		for _, entry in ipairs(list) do
			table.insert(entries, {
				name = entry.name,
				dir = entry.dir or false,
				size = entry.size,
				modified = entry.modified,
				hidden = entry.hidden or false,
				link = entry.link or false,
				git = entry.git,
			})
		end
		return { dir = params.dir, total = #entries, entries = entries }
	end
	function calls.thumbs(params)
		local made = {}
		for _, where in ipairs(params.paths) do
			if string.find(where, "%.png$") or string.find(where, "%.pdf$") then
				made[where] = { name = "assets/icons/photo.svg", width = 10, height = 10 }
			end
		end
		return { thumbs = made }
	end
	function calls.preview(params)
		local made = options.preview and options.preview[params.path]
		if made == nil then
			return { kind = "none", name = string.match(params.path, "[^/]+$"), path = params.path, size = 0 }
		end
		made.path = params.path
		made.name = made.name or string.match(params.path, "[^/]+$")
		return made
	end
	function calls.unpreview()
		return {}
	end
	function calls.places()
		return {
			places = {
				{ name = "me", path = "/home/me", home = true },
				{ name = "Documents", path = "/home/me/Documents" },
				{ name = "gone", path = "/gone" },
			},
			projects = { { name = "lspen", path = "/home/me/Projects" } },
			disk = { total = 500000000000, free = 120000000000 },
		}
	end
	-- The work on the files: each call changes `files` as the real program changes the folders, and says what it did.
	local function split(where)
		local dir, name = string.match(where, "^(.*)/([^/]+)$")
		return dir == "" and "/" or dir, name
	end
	local function find(where)
		local dir, name = split(where)
		for index, entry in ipairs(files[dir] or {}) do
			if entry.name == name then
				return entry, index
			end
		end
		return nil
	end
	local function clone(entry)
		local copy = {}
		for name, value in pairs(entry) do
			copy[name] = value
		end
		return copy
	end
	local history = {}
	function calls.transfer(params)
		local done, exists = {}, {}
		for _, from in ipairs(params.paths) do
			local _, name = split(from)
			local target = name
			if find(params.to .. "/" .. name) ~= nil then
				if params.keep_both then
					target = name .. " 2"
				elseif params.replace then
					local _, index = find(params.to .. "/" .. name)
					table.remove(files[params.to], index)
				else
					table.insert(exists, { name = name, path = from })
					target = nil
				end
			end
			if target ~= nil then
				local entry, index = find(from)
				local moved = clone(entry)
				moved.name = target
				if not params.copy then
					table.remove(files[(split(from))], index)
				end
				table.insert(files[params.to], moved)
				table.insert(done, { from = from, to = params.to .. "/" .. target })
			end
		end
		table.insert(history, { done = done, copy = params.copy })
		return { done = done, exists = exists, failed = {}, stopped = false, copy = params.copy }
	end
	function calls.receive(params)
		local done, exists = {}, {}
		for index, each in ipairs(params.files) do
			if find(params.to .. "/" .. each.name) ~= nil and not params.replace and not params.keep_both then
				table.insert(exists, { name = each.name, index = index })
			else
				table.insert(files[params.to], { name = each.name, size = each.size or 1, modified = 1 })
				table.insert(done, { from = each.path or "", to = params.to .. "/" .. each.name })
			end
		end
		return { done = done, exists = exists, failed = {}, stopped = false, copy = true }
	end
	function calls.trash(params)
		local gone = 0
		for _, where in ipairs(params.paths) do
			local entry, index = find(where)
			if entry ~= nil then
				table.remove(files[(split(where))], index)
				gone += 1
			end
		end
		return { trashed = gone, failed = {} }
	end
	function calls.mkdir(params)
		if find(params.dir .. "/" .. params.name) ~= nil then
			error({ code = "exists", message = "A name is there already." })
		end
		table.insert(files[params.dir], { name = params.name, dir = true, size = 0, modified = 1 })
		files[params.dir .. "/" .. params.name] = {}
		return { path = params.dir .. "/" .. params.name }
	end
	function calls.rename(params)
		local entry = find(params.path)
		entry.name = params.name
		return { path = (split(params.path)) .. "/" .. params.name }
	end
	function calls.undo()
		local last = table.remove(history)
		if last == nil then
			return { none = true }
		end
		for _, each in ipairs(last.done) do
			local entry, index = find(each.to)
			local dir, name = split(each.to)
			table.remove(files[dir], index)
			if not last.copy then
				local from_dir, from_name = split(each.from)
				entry.name = from_name
				table.insert(files[from_dir], entry)
			end
		end
		return { title = last.copy and "Copied names" or "Moved names" }
	end
	function calls.redo()
		return { none = true }
	end
	function calls.launch(params)
		if options.remote and params.action == "enter" then
			return { how = "send" }
		end
		return { how = "split" }
	end
	function calls.send(params)
		return { size = 1 }
	end
	-- What an application that takes files is given: the program writes the file by the handle the terminal made;
	-- `options.refuse` says what it says of the paths it cannot write.
	function calls.deliver(params)
		local why = options.refuse ~= nil and options.refuse[params.path] or nil
		if why ~= nil then
			error(type(why) == "table" and why or { code = "io", message = why })
		end
		local told = options.told ~= nil and options.told[params.path] or nil
		return told or { size = 1 }
	end
	function calls.remember(params)
		for name, value in pairs(params) do
			state.kept[name] = value
		end
		return {}
	end
	local held = {}
	for _, method in ipairs(options.hold or {}) do
		held[method] = calls[method]
		calls[method] = nil
	end
	return { calls = calls, state = state, files = files, held = held }
end

local function open(options)
	local made = program(options)
	local page = test.open({ calls = made.calls, size = options and options.size or { 1100, 700 } })
	return page, made
end

-- The calls of `method` that wait for an answer are answered, the oldest first, as the stand-in would have: how many.
local function answer_all(page, made, method)
	local answered = 0
	for _, call in ipairs(page:calls(method)) do
		if not call.answered then
			page:answer(method, made.held[method](call.params))
			answered += 1
		end
	end
	return answered
end

-- How many calls of `method` wait for an answer.
local function waiting(page, method)
	local count = 0
	for _, call in ipairs(page:calls(method)) do
		if not call.answered then
			count += 1
		end
	end
	return count
end

local function names_of(page)
	local out = {}
	for _, words in ipairs(page:words()) do
		out[#out + 1] = words
	end
	return out
end

local function position(page, name)
	for place, words in ipairs(page:words()) do
		if words == name then
			return place
		end
	end
	return nil
end

local function press_button(page, name)
	page:get_by_role("button", { name = name }):click()
end

-- Whether the page has made the call `method` with at least `params` (the others it gave are not looked at).
local function called(page, method, params)
	for _, made in ipairs(page:calls(method)) do
		local same = true
		for name, value in pairs(params) do
			if made.params[name] ~= value then
				same = false
			end
		end
		if same then
			return true
		end
	end
	return false
end

-- The page says `words` once what moves in has come in (a toast, a card, are drawn as they fade in).
local function says(page, words)
	page:wait_for(function()
		return page:says(words)
	end)
end

-- The page has stopped saying `words` (a card that is put away fades out).
local function gone(page, words)
	page:wait_for(function()
		return not page:says(words)
	end)
end

local function switch(page, name)
	page:get_by_role("switch", { name = name }):click()
end

test("the page opens the folder it starts in, folders before files, hidden names left out", function()
	local page = open()
	expect(page):to_say("Documents")
	expect(page):to_say("notes.md")
	assert(called(page, "open", { dir = "/home/me" }), "the page asked for open")
	assert(position(page, "Projects") < position(page, "archive.pdf"), "folders come before files")
	assert(position(page, ".profile") == nil, "a hidden name is left out")
	expect(page):to_say("6 items")
end)

test("enter goes into the folder, back and forward walk the way, and a part of the path opens its folder", function()
	local page = open()
	page:press("enter")
	assert(called(page, "open", { dir = "/home/me/Documents" }), "the page asked for open")
	expect(page):to_say("report.txt")
	assert(page:says("notes.md") == false, "the names of the folder left are gone")
	press_button(page, "Back")
	expect(page):to_say("notes.md")
	press_button(page, "Forward")
	expect(page):to_say("report.txt")
	press_button(page, "Enclosing folder")
	expect(page):to_say("notes.md")
	-- The cursor is on the folder that was left.
	page:press("enter")
	expect(page):to_say("report.txt")
	page:get_by_role("button", { name = "Open me" }):first():click()
	expect(page):to_say("notes.md")
	assert(called(page, "open", { dir = "/home/me" }), "the page asked for open")
end)

test("a folder that does not open says why and stays where it is", function()
	local page = open()
	press_button(page, "Open gone")
	says(page, "It is not there any more.")
	expect(page):to_say("notes.md")
end)

test("a column head sorts by it, and the same head turns the direction round", function()
	local page = open()
	press_button(page, "Sort by Size")
	assert(called(page, "arrange", { sort = "size", desc = false }), "the page asked for arrange")
	assert(position(page, "main.rs") < position(page, "notes.md"), "the smallest file is first")
	press_button(page, "Sort by Size")
	assert(called(page, "arrange", { sort = "size", desc = true }), "the page asked for arrange")
	assert(position(page, "archive.pdf") < position(page, "main.rs"), "the largest file is first")
	assert(position(page, "Documents") < position(page, "archive.pdf"), "folders stay first")
end)

test("the places and the preview switch off and on, and the program is told", function()
	local page, made = open()
	expect(page):to_say("PLACES")
	switch(page, "Places")
	assert(called(page, "remember", { side = false }), "the page asked for remember")
	assert(page:says("PLACES") == false, "the places went")
	switch(page, "Preview")
	assert(called(page, "remember", { preview = false }), "the page asked for remember")
	switch(page, "Places")
	switch(page, "Preview")
	expect(page):to_say("PLACES")
	assert(made.state.kept.side == true and made.state.kept.preview == true)
end)

test("a narrow pane puts the preview away first and then the places, and the view is not changed", function()
	local page, made = open()
	expect(page):to_say("PLACES")
	expect(page:get_by_id("preview-pane")):to_exist()
	page:resize(800, 600)
	assert(page:get_by_id("preview-pane"):exists() == false, "the preview goes first")
	expect(page):to_say("PLACES")
	page:resize(560, 600)
	assert(page:says("PLACES") == false, "then the places")
	expect(page):to_say("notes.md")
	page:resize(1100, 700)
	expect(page):to_say("PLACES")
	expect(page:get_by_id("preview-pane")):to_exist()
	assert(
		made.state.kept.view == "list" and made.state.kept.side and made.state.kept.preview,
		"what the person chose is as it was"
	)
end)

test(
	"a name typed where the list is goes to the filter, the program narrows the names, and Escape lets them all back",
	function()
		local page = open()
		page:type("no")
		assert(called(page, "arrange", { filter = "no" }), "the page asked for arrange")
		expect(page):to_say("notes.md")
		assert(page:says("main.rs") == false, "what has no 'no' in it is gone")
		expect(page):to_say("1 of 6 items")
		page:press("escape")
		assert(called(page, "arrange", { filter = "" }), "the page asked for arrange")
		expect(page):to_say("main.rs")
	end
)

test("a filter that finds nothing says so, and entering a folder clears it", function()
	local page = open()
	page:type("zz")
	expect(page):to_say("No name has")
	page:press("escape")
	page:type("doc")
	page:press("escape")
	page:press("enter")
	expect(page:get_by_label("Filter this folder")):to_have_value("")
end)

test("the palette and the card of keys are made of the one table of commands", function()
	local page = open()
	page:press("f1")
	says(page, "Do it")
	page:type("sort")
	says(page, "Sort by date modified")
	says(page, "Sort by size")
	page:press("escape")
	gone(page, "Do it")
	page:press("f1")
	says(page, "Do it")
	page:type("hidden")
	says(page, "Show or hide hidden names")
	assert(page:says("Sort by size") == false, "what the query does not match is not offered")
	page:press("enter")
	assert(called(page, "arrange", { hidden = true }), "the page asked for arrange")
	expect(page):to_say(".profile")
	page:press("cmd+?")
	says(page, "Enclosing folder")
	page:press("escape")
	gone(page, "Enclosing folder")
end)

test("the field, the palette and the card of keys say that the filter is of this folder, in the same words", function()
	local page = open()
	expect(page:get_by_label("Filter this folder")):to_exist()
	page:press("cmd+?")
	says(page, "Filter this folder")
	page:press("escape")
	gone(page, "Enclosing folder")
	page:press("f1")
	says(page, "Do it")
	page:type("filter")
	says(page, "Filter this folder")
	assert(page:says("Filter by name") == false, "the words of the field are not another")
end)

test("a command that cannot be done now is not offered", function()
	local page = open()
	page:press("f1")
	says(page, "Do it")
	page:type("back")
	assert(page:says("Back") == false, "there is no way back yet")
	page:press("escape")
	gone(page, "Do it")
	page:press("enter")
	page:press("f1")
	says(page, "Do it")
	page:type("back")
	says(page, "Back")
end)

test("each key of a command is written once on the page", function()
	local page = open()
	local seen = {}
	for _, words in ipairs(page:words()) do
		table.insert(seen, words)
	end
	for _, tip in ipairs(page:outline().tips) do
		table.insert(seen, tip.words)
	end
	local whole = table.concat(seen, "\n")
	-- The keys of src/view/parts/commands.lua as a Mac writes them (the test host is one).
	local KEYS = {
		"\u{2318}\u{2190}",
		"\u{2318}\u{2192}",
		"\u{2318}\u{2191}",
		"\u{21E7}\u{2318}H",
		"\u{2318}R",
		"\u{2318}B",
		"\u{21E7}\u{2318}V",
		"\u{21E7}\u{2318}I",
		"\u{2318}F",
		"\u{2318}G",
		"F1",
		"\u{2318}?",
		"Enter",
		"\u{21E7}\u{2318}\u{2193}",
		"\u{21E7}\u{2318}\u{2191}",
	}
	local written = 0
	for _, label in ipairs(KEYS) do
		local count = select(2, string.gsub(whole, label:gsub("%p", "%%%0"), ""))
		assert(count <= 1, string.format("%s is written %d times", label, count))
		written += count
	end
	assert(written >= 8, "the keys are on the page, in the hints and the tips")
end)

-- The preview of what the cursor is on: the program says what it is (`preview`), the page draws it.
local function with_cursor_on(name, made)
	local page, program = open({ preview = { ["/home/me/" .. name] = made } })
	-- The cursor goes down to the name: the folders are first, then the files by name.
	local order = { "Documents", "Projects", "archive.pdf", "main.rs", "notes.md", "photo.png" }
	for place, each in ipairs(order) do
		if each == name then
			for _ = 2, place do
				page:press("down")
			end
		end
	end
	return page, program
end

test("the preview of code is the text in an editor that cannot be written in", function()
	local page = with_cursor_on(
		"main.rs",
		{ kind = "text", size = 300, modified = 9000, text = "fn main() {}\n", truncated = false, ext = "rs" }
	)
	says(page, "main.rs")
	page:wait_for(function()
		return page:editor_text("preview1") == "fn main() {}\n"
	end)
	local editors = page:get_by_role("editor")
	expect(editors):to_have_count(1)
end)

test("a long file says that only its start is shown", function()
	local page = with_cursor_on(
		"main.rs",
		{ kind = "text", size = 9000000, modified = 9000, text = "x\n", truncated = true, ext = "rs" }
	)
	says(page, "Only the start of the file is shown")
end)

test("the preview of Markdown is it as it reads", function()
	local page = with_cursor_on(
		"notes.md",
		{ kind = "markdown", size = 1200, modified = 2000, text = "# A heading\n\nSome *words* here.\n", ext = "md" }
	)
	says(page, "A heading")
	says(page, "here.")
end)

test("a file that is not text says there is nothing to show, and a folder says what it is", function()
	local page = with_cursor_on("photo.png", { kind = "binary", size = 90000, modified = 500 })
	says(page, "No preview")
	local folder = open()
	says(folder, "Open it to see what is in it")
end)

test("the preview of a picture is drawn whole, with its size", function()
	local page = with_cursor_on(
		"photo.png",
		{ kind = "image", size = 90000, modified = 500, image = { name = "attached/photo", width = 640, height = 480 } }
	)
	says(page, "640 \u{00D7} 480")
	expect(page:get_by_role("image", { name = "photo.png" })):to_exist()
end)

test("a PDF is shown a page at a time, and the buttons and the keys turn the pages", function()
	local page = with_cursor_on("archive.pdf", {
		kind = "pdf",
		size = 700000,
		modified = 4000,
		pdf = { name = "attached/archive", pages = 3, width = 600, height = 800 },
	})
	says(page, "Page 1 of 3")
	assert(page:get_by_role("button", { name = "Previous page" }):state().disabled, "there is no page before the first")
	page:get_by_role("button", { name = "Next page" }):click()
	says(page, "Page 2 of 3")
	page:press("cmd+shift+down")
	says(page, "Page 3 of 3")
	assert(page:get_by_role("button", { name = "Next page" }):state().disabled, "there is no page after the last")
	page:press("cmd+shift+up")
	says(page, "Page 2 of 3")
	-- Another file is another document: its first page.
	page:press("down")
	says(page, "main.rs")
end)

test("the preview that is off asks the program for nothing, and one that was put away lets the picture go", function()
	local page = open()
	page:press("down")
	page:press("down")
	switch(page, "Preview")
	local before = #page:calls("preview")
	page:press("down")
	assert(#page:calls("preview") == before, "no preview is read while the preview is off")
	switch(page, "Preview")
	assert(#page:calls("preview") == before + 1, "the file the cursor is on is read when it comes back")
end)

test(
	"a change of the folder the program tells of makes the page read it again, with the cursor where it was",
	function()
		local page, program = open()
		page:press("down")
		table.insert(program.files["/home/me"], { name = "zebra.txt", size = 1, modified = 5 })
		page:push("changes", { dir = "/home/me", changes = 1 })
		says(page, "zebra.txt")
		assert(called(page, "refresh", { keep = "Projects" }), "the cursor's name is kept")
	end
)

test("a right press on a name opens the menu of the commands, from the table", function()
	local page = open()
	local at = page:get_by_role("option", { name = "notes.md" }):bounds()
	page:right_click_at(at.x + 20, at.y + 10)
	local menu = page:menu()
	assert(menu ~= nil, "a menu is open")
	local titles = {}
	for _, entry in ipairs(menu.entries) do
		if entry.title then
			titles[#titles + 1] = entry.title
		end
	end
	local whole = table.concat(titles, "|")
	assert(string.find(whole, "Open", 1, true) and string.find(whole, "Sort by size", 1, true), whole)
end)

test("the git branch and the changes are in the status line, and so is where a remote folder is", function()
	local page = open({ git = { branch = "main", ahead = 1, behind = 0, changed = 3 }, remote = true })
	says(page, "main  \u{2191}1  3 changed")
	says(page, "me@box")
end)

test("a folder with only hidden names says so, and an empty one says it is empty", function()
	local files = tree()
	files["/home/me/Projects"] = { { name = ".git", dir = true, size = 0, modified = 1, hidden = true } }
	local page = open({ files = files })
	page:press("down")
	page:press("enter")
	says(page, "This folder has only hidden names")
	local again = open()
	again:press("down")
	again:press("enter")
	says(again, "This folder is empty")
end)

-- Whether the thing the locator names is the one the cursor is on.
local function chosen(locator)
	return locator:state().selected == true
end

test("the four views are in one place whatever the room, and the one shown is on", function()
	local page = open()
	for _, name in ipairs({ "List view", "Columns view", "Tree view", "Icons view" }) do
		expect(page:get_by_role("switch", { name = name })):to_exist()
	end
	expect(page:get_by_role("switch", { name = "List view" })):to_be_checked()
	page:resize(560, 600)
	expect(page:get_by_role("button", { name = "View: List" })):to_exist()
	assert(
		page:get_by_role("switch", { name = "Tree view" }):exists() == false,
		"the four are one button in a narrow pane"
	)
	page:get_by_role("button", { name = "View: List" }):click()
	local menu = page:menu()
	local titles = {}
	for _, entry in ipairs(menu.entries) do
		titles[#titles + 1] = entry.title
	end
	assert(table.concat(titles, "|") == "List|Columns|Tree|Icons", table.concat(titles, "|"))
end)

test("each view shows the same folder, and the cursor stays on the same name as the view changes", function()
	local page = open()
	page:press("down")
	page:press("down")
	assert(chosen(page:get_by_role("option", { name = "archive.pdf" })), "the list: the cursor is on archive.pdf")
	switch(page, "Tree view")
	assert(chosen(page:get_by_role("treeitem", { name = "archive.pdf" })), "the tree")
	switch(page, "Icons view")
	assert(chosen(page:get_by_role("cell", { name = "archive.pdf" })), "the icons")
	switch(page, "Columns view")
	assert(chosen(page:get_by_role("option", { name = "archive.pdf" })), "the columns")
	switch(page, "List view")
	assert(chosen(page:get_by_role("option", { name = "archive.pdf" })), "the list again")
	assert(called(page, "remember", { view = "list" }), "the person's choice is kept")
end)

test("the view that was chosen comes back when the page is opened again, and the first time it is the list", function()
	local page = open()
	expect(page:get_by_role("listbox", { name = "Files" })):to_exist()
	switch(page, "Tree view")
	assert(called(page, "remember", { view = "tree" }))
	page:reopen()
	expect(page:get_by_role("tree")):to_exist()
end)

test("in the columns the right arrow goes into the folder and the left arrow out of it", function()
	local page = open()
	switch(page, "Columns view")
	says(page, "notes.md")
	page:press("right")
	says(page, "report.txt")
	-- The folder it was in is the column before, with the way through it chosen.
	assert(chosen(page:get_by_role("option", { name = "Documents" })), "the column before has the way's folder chosen")
	assert(called(page, "children", { dir = "/home" }), "the folders on the way are read")
	page:press("left")
	says(page, "notes.md")
	assert(chosen(page:get_by_role("option", { name = "Documents" })), "the cursor is on the folder that was left")
end)

test("a press on a name of a column before opens that folder", function()
	local page = open({ start = "/home/me/Documents" })
	switch(page, "Columns view")
	says(page, "report.txt")
	page:get_by_role("option", { name = "Projects" }):click()
	says(page, "This folder is empty")
end)

-- The tree with a way that is deeper: Documents/a/b.
local function deeper()
	local files = tree()
	table.insert(files["/home/me/Documents"], { name = "a", dir = true, size = 0, modified = 300 })
	files["/home/me/Documents/a"] = { { name = "b", dir = true, size = 0, modified = 1 } }
	files["/home/me/Documents/a/b"] = { { name = "x.txt", size = 1, modified = 1 } }
	return files
end

-- The rows of the columns before the open folder that the page draws: every id of `ids` has its row.
local function drawn(page, ids)
	for _, id in ipairs(ids) do
		assert(page:get_by_id(id):exists(), id .. " is not drawn")
	end
end

test(
	"a press on a name of a column before leaves the columns on its left as they are while they are read again",
	function()
		-- Four columns fit: the three before the open folder and it.
		local page, made =
			open({ start = "/home/me/Documents", view = "columns", size = { 1800, 700 }, hold = { "children" } })
		answer_all(page, made, "children")
		drawn(page, { "column1/row/home", "column2/row/me", "column3/row/Documents", "column3/row/Projects" })
		page:get_by_id("column3/row/Projects"):click()
		says(page, "This folder is empty")
		-- The folders on the way are asked for again, and none is answered: what they showed stays until it is.
		assert(waiting(page, "children") > 0, "the folders on the way are read again")
		drawn(page, { "column1/row/home", "column2/row/me", "column3/row/Documents", "column3/row/Projects" })
		answer_all(page, made, "children")
		drawn(page, { "column1/row/home", "column2/row/me", "column3/row/Documents", "column3/row/Projects" })
	end
)

test("the columns before the open folder stay where they are when a folder of one of them is opened", function()
	-- Three columns fit: the first of the way is not drawn.
	local page = open({ start = "/home/me/Documents", view = "columns", size = { 1400, 700 } })
	assert(not page:get_by_id("column1/row/home"):exists(), "the first of the way does not fit")
	local at = page:get_by_id("column2/row/me"):bounds().x
	page:get_by_id("column2/row/me"):click()
	says(page, "notes.md")
	assert(page:get_by_id("column2/row/me"):bounds().x == at, "the column that was pressed has not moved")
	assert(not page:get_by_id("column1/row/home"):exists(), "nor does the first of the way slide in")
end)

test("the columns move as far as the open folder needs and no further, and back as far as the way reaches", function()
	local page = open({ files = deeper(), start = "/home/me", view = "columns", size = { 1400, 700 } })
	-- The way is two folders long: both are drawn, and the open folder after them.
	local first = page:get_by_id("column1/row/home"):bounds().x
	local second = page:get_by_id("column2/row/me"):bounds().x
	assert(second > first, "the columns are side by side")
	page:press("enter")
	says(page, "report.txt")
	-- The open folder needs the room of the first: it goes, and the rest move one column to the left.
	assert(not page:get_by_id("column1/row/home"):exists(), "the first of the way is out of the room")
	assert(page:get_by_id("column2/row/me"):bounds().x == first, "the second is where the first was")
	page:press("left")
	says(page, "notes.md")
	-- Out of the folder, the way still reaches the first column that is drawn: it stays.
	assert(page:get_by_id("column2/row/me"):bounds().x == first, "the columns stay as the person goes out")
	assert(not page:get_by_id("column1/row/home"):exists(), "the first of the way does not come back")
end)

test("the columns move to the left where the way no longer reaches the first that was drawn", function()
	local page = open({ files = deeper(), start = "/home/me/Documents/a/b", view = "columns", size = { 1400, 700 } })
	-- Five folders on the way and room for two of them: the last two are drawn.
	drawn(page, { "column4/row/a", "column5/row/b" })
	assert(not page:get_by_id("column3/row/Documents"):exists(), "the third is out of the room")
	page:get_by_role("button", { name = "Open me" }):first():click()
	says(page, "notes.md")
	-- The way is two folders long now: the last of them is drawn, and the one before it is not.
	drawn(page, { "column2/row/me" })
	assert(not page:get_by_id("column1/row/home"):exists(), "no further to the left than the way needs")
end)

test("the names of the folders that are off the way are not kept", function()
	local page, made =
		open({ start = "/home/me/Documents", view = "columns", size = { 1800, 700 }, hold = { "children" } })
	answer_all(page, made, "children")
	drawn(page, { "column1/row/home", "column2/row/me", "column3/row/Documents" })
	-- The way to /home is the folder "/" alone: the names of /home and of /home/me are not kept.
	page:get_by_id("column1/row/home"):click()
	answer_all(page, made, "children")
	press_button(page, "Back")
	says(page, "report.txt")
	-- The first is on both ways, as it was. /home was the open folder: its column is drawn from what the page read of it.
	-- /home/me was let go: the person waits for it.
	drawn(page, { "column1/row/home", "column2/row/me" })
	assert(not page:get_by_id("column3/row/Documents"):exists(), "the names of /home/me were let go")
	answer_all(page, made, "children")
	drawn(page, { "column1/row/home", "column2/row/me", "column3/row/Documents" })
end)

test("a folder that is gone into is drawn in its column at once, from the names the page read of it", function()
	local page, made = open({ start = "/home/me", view = "columns", size = { 1800, 700 }, hold = { "children" } })
	answer_all(page, made, "children")
	page:press("enter")
	says(page, "report.txt")
	-- No answer of the program is in: the folder that was open is the column before the open one, as it was read.
	drawn(page, { "column3/row/Documents", "column3/row/Projects", "column3/row/notes.md", "column3/row/main.rs" })
	assert(not page:get_by_id("column3/row/.profile"):exists(), "a hidden name is left out, as the program leaves it")
	assert(waiting(page, "children") > 0, "it is asked of the program all the same")
	answer_all(page, made, "children")
	drawn(page, { "column3/row/Documents", "column3/row/Projects", "column3/row/notes.md", "column3/row/main.rs" })
end)

test("a folder that was read through a filter is not drawn in its column from the names the filter left", function()
	local page, made = open({ start = "/home/me", view = "columns", size = { 1800, 700 }, hold = { "children" } })
	answer_all(page, made, "children")
	page:type("doc")
	page:press("enter")
	page:press("enter")
	says(page, "report.txt")
	assert(not page:get_by_id("column3/row/Documents"):exists(), "the column waits for the program")
	answer_all(page, made, "children")
	drawn(page, { "column3/row/Documents", "column3/row/Projects", "column3/row/notes.md" })
end)

test("in the tree a folder that is opened is read, its names are under it, and the cursor goes into them", function()
	local page = open()
	switch(page, "Tree view")
	page:press("enter")
	assert(called(page, "children", { dir = "/home/me/Documents" }), "the folder opened is asked of the program")
	says(page, "report.txt")
	assert(page:says("todo.md"), "all its names are under it")
	page:press("down")
	assert(chosen(page:get_by_role("treeitem", { name = "report.txt" })), "the cursor is in the folder")
	page:press("down")
	page:press("down")
	assert(chosen(page:get_by_role("treeitem", { name = "Projects" })), "and out of it, to the next name")
	page:press("up")
	page:press("up")
	page:press("up")
	page:press("enter")
	page:press("cmd+down")
	says(page, "todo.md")
	assert(called(page, "open", { dir = "/home/me/Documents" }), "a folder is gone into")
end)

test("the preview is of what the cursor is on in the tree, in a folder that is opened too", function()
	local page = open({
		preview = {
			["/home/me/Documents/report.txt"] = {
				kind = "text",
				size = 5000,
				modified = 100,
				text = "quarterly\n",
				ext = "txt",
			},
		},
	})
	switch(page, "Tree view")
	page:press("enter")
	says(page, "report.txt")
	page:press("down")
	assert(called(page, "preview", { path = "/home/me/Documents/report.txt" }), "the file in the folder is read")
end)

test(
	"in the icons a down arrow goes a line down, and a tile asks for its small picture only where it is drawn",
	function()
		local files = tree()
		for number = 1, 120 do
			table.insert(files["/home/me"], { name = string.format("img%03d.png", number), size = 10, modified = 1 })
		end
		local page = open({ files = files, view = "icons", size = { 480, 400 } })
		says(page, "Documents")
		page:wait_for(function()
			return #page:calls("thumbs") > 0
		end)
		local asked = {}
		for _, made in ipairs(page:calls("thumbs")) do
			for _, where in ipairs(made.params.paths) do
				assert(
					string.find(where, "%.png$") or string.find(where, "%.pdf$"),
					where .. " has no picture to be had"
				)
				asked[where] = true
			end
		end
		local count = 0
		for _ in pairs(asked) do
			count += 1
		end
		-- 400 points of tiles, 112 to a line, a few lines more than are in view: a viewport's worth, not the 121 names.
		assert(count > 0 and count <= 30, "the pictures of the tiles that are drawn are asked of: " .. count)
		-- Four tiles to a line in this room: the first line has the first four names, so the second begins at the fifth.
		page:press("down")
		assert(chosen(page:get_by_role("cell", { name = "img002.png" })), "a line down is four tiles on")
	end
)

test(
	"a small picture is drawn in place of the icon where the program made one, and none is asked of on a server",
	function()
		local page = open({ remote = true })
		switch(page, "Icons view")
		says(page, "Documents")
		assert(#page:calls("thumbs") == 0, "nothing crosses the connection for a glance")
	end
)

test("a kit that has no tiles keeps the list, and the icons button is there, faint, and does nothing", function()
	local made = program()
	local start = made.calls.start
	made.calls.start = function()
		local told = start()
		told.without = { "ui.tiles" }
		told.kept.view = "icons"
		return told
	end
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	local button = page:get_by_role("switch", { name = "Icons view needs a newer bateri: update it" })
	assert(button:state().disabled, "the icons button is faint")
	expect(page:get_by_role("listbox", { name = "Files" })):to_exist()
	expect(page:get_by_role("switch", { name = "List view" })):to_be_checked()
	expect(page):to_say("notes.md")
	local before = #page:calls("remember")
	button:click()
	assert(#page:calls("remember") == before, "a press changes nothing")
	expect(page:get_by_role("listbox", { name = "Files" })):to_exist()
end)

-- Whether a tile of the page shows a small picture (an image 64 by 52 points, which is the picture's room in a tile).
local function small_picture(page)
	return string.find(page:inspect_text(), "image %d+,%d+ 64x52", 1) ~= nil
end

test("a small picture is drawn in the tile, and the folder that is left lets the pictures go", function()
	local files = tree()
	table.insert(files["/home/me/Documents"], { name = "scan.png", size = 10, modified = 1 })
	local page = open({ files = files })
	assert(not small_picture(page), "the list has none")
	switch(page, "Icons view")
	page:wait_for(function()
		return small_picture(page)
	end)
	local first = #page:calls("thumbs")
	assert(first > 0, "the page asked for the small pictures of the tiles in view")
	page:press("enter")
	says(page, "scan.png")
	page:press("cmd+left")
	says(page, "archive.pdf")
	page:wait_for(function()
		return #page:calls("thumbs") > first + 1
	end)
end)

test("the four views are commands of the palette, and they have no keys", function()
	local page = open()
	page:press("f1")
	says(page, "Do it")
	page:type("show as")
	for _, title in ipairs({ "Show as a list", "Show as columns", "Show as a tree", "Show as icons" }) do
		says(page, title)
	end
	page:press("down")
	page:press("down")
	page:press("enter")
	assert(called(page, "remember", { view = "tree" }), "the third is the tree")
	expect(page:get_by_role("tree")):to_exist()
end)

local function mark(page, ...)
	for _, name in ipairs({ ... }) do
		local box = page:get_by_role("option", { name = name }):bounds()
		page:click_holding(box.x + 40, box.y + box.h / 2, "cmd")
	end
	page:hold("")
end

local function transfers(page)
	return page:calls("transfer")
end

local function find_in(list, name)
	for _, entry in ipairs(list) do
		if entry.name == name then
			return entry
		end
	end
	return nil
end

-- What a transfer was asked of: the names and the folder.
local function asked_of(page, method, at)
	local made = page:calls(method)
	return made[at or #made].params
end

test("two names marked are dragged onto a folder and both are moved; alt copies; undo brings them back", function()
	local page, made = open()
	mark(page, "archive.pdf", "main.rs")
	expect(page):to_say("2 marked")
	page:get_by_role("option", { name = "main.rs" }):drag_to(page:get_by_role("option", { name = "Documents" }))
	says(page, "Moved 2 names")
	local params = asked_of(page, "transfer")
	expect(params.paths):to_equal({ "/home/me/archive.pdf", "/home/me/main.rs" })
	expect(params.to):to_be("/home/me/Documents")
	assert(params.copy == nil, "a drag is a move")
	assert(#made.files["/home/me/Documents"] == 4, "both are in the folder now")
	gone(page, "2 marked")
	assert(page:get_by_role("option", { name = "archive.pdf" }):exists() == false, "and not in the list")
	page:press("cmd+z")
	says(page, "taken back")
	assert(called(page, "undo", {}), "the page asked for undo")
	page:wait_for(function()
		return page:get_by_role("option", { name = "archive.pdf" }):exists()
	end)
	-- The names are copied by the keys: the copy leaves the name where it was. (A drag with alt held is a copy too: the
	-- test host lets go of a modifier at the press of the pointer, so that is the kit's own test.)
	mark(page, "notes.md")
	page:press("cmd+c")
	page:get_by_role("option", { name = "Documents" }):click()
	page:press("enter")
	says(page, "report.txt")
	page:press("cmd+v")
	says(page, "Copied 1 name")
	expect(asked_of(page, "transfer").copy):to_be(true)
end)

test("the keyboard marks names one after another with the space bar, as the pointer does with command", function()
	local page = open()
	page:get_by_role("option", { name = "archive.pdf" }):click()
	page:press("space")
	page:press("down")
	page:press("space")
	expect(page):to_say("2 marked")
end)

test("a plain click after marking chooses one name, and what was marked is marked no more", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	expect(page):to_say("2 marked")
	-- A press on a name that is marked keeps them (it may start a drag of both); one on another name chooses it alone.
	page:get_by_role("option", { name = "main.rs" }):click()
	expect(page):to_say("2 marked")
	page:get_by_role("option", { name = "notes.md" }):click()
	gone(page, "2 marked")
	-- What the keys act on is the name chosen, not the two marked before.
	page:press("cmd+backspace")
	page:wait_for(function()
		return called(page, "trash", {})
	end)
	expect(asked_of(page, "trash").paths):to_equal({ "/home/me/notes.md" })
end)

test(
	"the four views mark names the same way, and what is marked goes with the person from one view to another",
	function()
		local page = open()
		mark(page, "archive.pdf", "notes.md")
		switch(page, "Tree view")
		expect(page):to_say("2 marked")
		switch(page, "Icons view")
		expect(page):to_say("2 marked")
		switch(page, "Columns view")
		expect(page):to_say("2 marked")
		switch(page, "List view")
		expect(page):to_say("2 marked")
		page:press("cmd+backspace")
		assert(called(page, "trash", {}), "the page asked for the trash")
		expect(asked_of(page, "trash").paths):to_equal({ "/home/me/archive.pdf", "/home/me/notes.md" })
	end
)

test("files dropped from another program go into the folder they come down on, or the open one", function()
	local page, made = open()
	page:get_by_id("files/row/Documents"):drop_files({ "/outside/x.txt", "/outside/y.txt" })
	says(page, "Added 2 names")
	local params = asked_of(page, "receive")
	expect(params.to):to_be("/home/me/Documents")
	expect(params.files[1].name):to_be("x.txt")
	assert(#made.files["/home/me/Documents"] == 4)
	-- Over a file it is no folder, and on the blank part of the list it is the open folder.
	page:get_by_id("files"):drop_files({ "/outside/z.txt" })
	page:wait_for(function()
		return #page:calls("receive") == 2
	end)
	expect(asked_of(page, "receive").to):to_be("/home/me")
end)

test("files that only pass over a folder write nothing", function()
	local page = open()
	page:get_by_id("files/row/Documents"):drag_files_over(2)
	page:get_by_id("files/row/Documents"):drag_files_over(2)
	page:drag_files_away()
	assert(#page:calls("receive") == 0, "nothing is written where files only passed")
end)

test("a name that is taken is asked about, and the person chooses to keep both or to replace", function()
	local files = tree()
	table.insert(files["/home/me/Documents"], { name = "notes.md", size = 1, modified = 1 })
	local page = open({ files = files })
	mark(page, "notes.md", "main.rs")
	page:press("cmd+x")
	page:press("enter")
	says(page, "Documents")
	page:press("cmd+v")
	says(page, "A name is taken")
	assert(page:says("notes.md is there already."), "the question says which name")
	page:get_by_role("button", { name = "Keep both" }):click()
	page:wait_for(function()
		return #page:calls("transfer") == 2
	end)
	expect(asked_of(page, "transfer").keep_both):to_be(true)
	expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/notes.md" })
end)

test("the answer replace is asked of the program as such", function()
	local files = tree()
	table.insert(files["/home/me/Documents"], { name = "notes.md", size = 1, modified = 1 })
	local page = open({ files = files })
	page:press("down")
	page:press("down")
	page:press("down")
	page:press("down")
	page:press("cmd+c")
	page:press("up")
	page:press("up")
	page:press("up")
	page:press("up")
	page:press("enter")
	says(page, "report.txt")
	page:press("cmd+v")
	says(page, "A name is taken")
	page:get_by_role("button", { name = "Replace" }):click()
	page:wait_for(function()
		return #page:calls("transfer") == 2
	end)
	expect(asked_of(page, "transfer").replace):to_be(true)
end)

test(
	"what is dragged out to a terminal is the names marked on one line, quoted, and a name that cannot be in one is not carried",
	function()
		local files = tree()
		table.insert(files["/home/me"], { name = "it's here.txt", size = 1, modified = 1 })
		table.insert(files["/home/me"], { name = "two\nlines.txt", size = 1, modified = 1 })
		local page = open({ files = files })
		mark(page, "archive.pdf", "it's here.txt")
		page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
		local carried = page:carries()
		assert(#carried == 1, "one thing is handed to the system")
		expect(carried[1].text):to_be("'/home/me/archive.pdf' '/home/me/it'\\''s here.txt'")
		page:finish_carry(true)
		-- A name with a line break has nothing to carry, and says so.
		page:get_by_role("option", { name = "two\nlines.txt" }):click()
		assert(page:says("line break"), "the page says why")
		page:get_by_id("files/row/two\nlines.txt"):drag_out(5000, 400)
		assert(#page:carries() == 1, "nothing more was handed over")
	end
)

test(
	"what is dragged out is also the plain files, by name and size, and the folders, by name, for the applications that take them, and a link is neither",
	function()
		local files = tree()
		table.insert(files["/home/me"], { name = "linked.txt", size = 9, modified = 1, link = true })
		local page = open({ files = files })
		mark(page, "Documents", "archive.pdf", "linked.txt", "main.rs")
		page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
		local carried = page:carries()[1]
		-- The terminal is given the line of all that is marked, as it was.
		expect(carried.text):to_be(
			"'/home/me/Documents' '/home/me/archive.pdf' '/home/me/linked.txt' '/home/me/main.rs'"
		)
		-- Another application is given the plain files and the folder, and never the line as words.
		expect(carried.files):to_equal({
			{ name = "Documents", size = 0, folder = true },
			{ name = "archive.pdf", size = 700000 },
			{ name = "main.rs", size = 300 },
		})
		page:finish_carry(true)
		-- A folder alone is a folder to an application that takes folders, and words to a terminal.
		local alone = open({ files = files })
		alone:get_by_id("files/row/Documents"):drag_out(5000, 400)
		carried = alone:carries()[1]
		expect(carried.text):to_be("'/home/me/Documents'")
		expect(carried.files):to_equal({ { name = "Documents", size = 0, folder = true } })
		-- A kit that does not take folders is given the files among them, and a folder alone is words only.
		local older = program({ files = files })
		local start = older.calls.start
		older.calls.start = function()
			local told = start()
			told.without = { "element.carry_folders" }
			return told
		end
		local page_without = test.open({ calls = older.calls, size = { 1100, 700 } })
		expect(page_without):to_say("archive.pdf")
		mark(page_without, "Documents", "archive.pdf")
		page_without:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
		expect(page_without:carries()[1].files):to_equal({ { name = "archive.pdf", size = 700000 } })
		page_without:finish_carry(true)
		local folder_alone = test.open({ calls = older.calls, size = { 1100, 700 } })
		expect(folder_alone):to_say("Documents")
		folder_alone:get_by_id("files/row/Documents"):drag_out(5000, 400)
		expect(folder_alone:carries()[1].text):to_be("'/home/me/Documents'")
		expect(folder_alone:carries()[1].files):to_be_nil()
	end
)

test("each file an application asks for is written by the program to the place the terminal made for it", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	-- Asked for in the other order than they were said: each is its own, by its number.
	local second = page:deliver(2, into)
	local first = page:deliver(1, into)
	page:wait_for(function()
		return #page:calls("deliver") == 2
	end)
	local asked = page:calls("deliver")
	expect(asked[1].params):to_equal({ handle = second.handle, path = "/home/me/main.rs" })
	expect(asked[2].params):to_equal({ handle = first.handle, path = "/home/me/archive.pdf" })
	assert(not page:says("could not be sent"), "nothing failed")
end)

test("a file that could not be written is told, and one the person gave up is not sent at all", function()
	local page = open({ refuse = { ["/home/me/main.rs"] = "Main could not be written." } })
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	-- The person gave up the first before it was asked of the program: nothing is sent and it is no failure.
	page:give_up_delivery(1)
	page:deliver(2, into)
	says(page, "main.rs could not be sent")
	says(page, "Main could not be written.")
	expect(#page:calls("deliver")):to_be(1)
	assert(not page:says("archive.pdf could not"), "the file that was given up is not told as a failure")
end)

test("the files an application is sent are the ones the drag carried, whatever the marks became after", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	-- The marks changed after the drag was let go (main.rs is not marked now, notes.md is): the second of the drag is
	-- still main.rs for the application.
	mark(page, "main.rs", "notes.md")
	local into = test.temp_dir()
	page:deliver(2, into)
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/main.rs")
end)

test("a drag is the files it began with, whatever the marks became while it went", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	-- main.rs was unmarked before the drag was over (by the keyboard: a press of the pointer ends the drag): the application
	-- was told two files when it began, and they are the two it is given.
	page:press("down")
	page:press("space")
	page:finish_carry(true)
	local into = test.temp_dir()
	page:deliver(2, into)
	page:deliver(1, into)
	page:wait_for(function()
		return #page:calls("deliver") == 2
	end)
	assert(not page:says("could not be sent"), "nothing failed")
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/main.rs")
	expect(page:calls("deliver")[2].params.path):to_be("/home/me/archive.pdf")
end)

test("a number that an earlier drag of the name had and the drag that came after has not is not sent", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	-- Another name is chosen, which unmarks the two, and archive.pdf is dragged alone: the page has one file for the
	-- name, and the first drag had two.
	page:get_by_role("option", { name = "notes.md" }):click()
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	page:deliver(2, into, 1)
	says(page, "The application asked for a file the drag did not have.")
	expect(#page:calls("deliver")):to_be(0)
	page:deliver(1, into, 1)
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/archive.pdf")
end)

test("a file is the drag's by its number, whatever name the application puts it under", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	-- The folder has a file of each name already: the files land as `archive 2.pdf` and `main 2.rs`.
	for _, name in ipairs({ "archive.pdf", "main.rs" }) do
		fs.write(path.join(into, name), "there")
	end
	local second = page:deliver(2, into)
	local first = page:deliver(1, into)
	expect(first.name):to_be("archive 2.pdf")
	expect(second.name):to_be("main 2.rs")
	page:wait_for(function()
		return #page:calls("deliver") == 2
	end)
	local asked = page:calls("deliver")
	expect(asked[1].params):to_equal({ handle = second.handle, path = "/home/me/main.rs" })
	expect(asked[2].params):to_equal({ handle = first.handle, path = "/home/me/archive.pdf" })
	assert(not page:says("could not be sent"), "nothing failed")
end)

test("a number the kit says is one file and the page has another for is not sent, and the person is told", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	-- main.rs is unmarked and notes.md is marked, and archive.pdf is dragged again: the second file of that drag is
	-- notes.md, and the second of the drag before it was main.rs (the application is still asking for that one).
	mark(page, "main.rs", "notes.md")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(2, test.temp_dir(), 1)
	says(page, "main.rs could not be sent")
	says(page, "It is not what was dragged any more.")
	expect(#page:calls("deliver")):to_be(0)
end)

test(
	"a drag is let go on an application after the person went into another folder, and its files are the ones dragged",
	function()
		local files = tree()
		table.insert(files["/home/me/Documents"], { name = "main.rs", size = 300, modified = 1 })
		local page = open({ files = files })
		mark(page, "archive.pdf", "main.rs")
		page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
		page:finish_carry(true)
		-- The folder the drag came from is not the open one now, and it has a main.rs too.
		page:get_by_role("option", { name = "Documents" }):click()
		page:press("enter")
		says(page, "report.txt")
		local placed = page:deliver(2, test.temp_dir())
		page:wait_for(function()
			return #page:calls("deliver") == 1
		end)
		expect(page:calls("deliver")[1].params):to_equal({ handle = placed.handle, path = "/home/me/main.rs" })
	end
)

test("a kit that does not tell what the drag carried is sent by the number, as it was", function()
	local made = program()
	local start = made.calls.start
	made.calls.start = function()
		local told = start()
		told.without = { "element.carry_folders" }
		return told
	end
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	expect(page):to_say("archive.pdf")
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(2, test.temp_dir())
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/main.rs")
end)

test("a folder is written by the program as a folder, with the files among what was dragged", function()
	local page = open()
	mark(page, "Documents", "archive.pdf")
	page:get_by_id("files/row/Documents"):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(carried.files):to_equal({
		{ name = "Documents", size = 0, folder = true },
		{ name = "archive.pdf", size = 700000 },
	})
	page:finish_carry(true)
	local into = test.temp_dir()
	local folder = page:deliver(1, into)
	local file = page:deliver(2, into)
	expect(folder.folder):to_be(true)
	page:wait_for(function()
		return #page:calls("deliver") == 2
	end)
	local asked = page:calls("deliver")
	expect(asked[1].params):to_equal({ handle = folder.handle, path = "/home/me/Documents", folder = true })
	expect(asked[2].params):to_equal({ handle = file.handle, path = "/home/me/archive.pdf" })
end)

-- A folder with two folders in it and a file, open in `view`: what the person drags out of the view the folder is shown in.
local function source(view)
	local files = tree()
	files["/home/me/kaynak"] = {
		{ name = "buyuk", dir = true, size = 0, modified = 1 },
		{ name = "proje", dir = true, size = 0, modified = 2 },
		{ name = "readme.txt", size = 42, modified = 3 },
	}
	table.insert(files["/home/me"], { name = "kaynak", dir = true, size = 0, modified = 5 })
	local page = open({ files = files, start = "/home/me/kaynak", view = view })
	expect(page):to_say("readme.txt")
	return page
end

-- The element of the name `name` of the folder `/home/me/kaynak` in the view.
local function row_of(view, name)
	if view == "tree" then
		return "tree/list/row//home/me/kaynak/" .. name
	elseif view == "icons" then
		return "tiles/tile/" .. name
	end
	return "files/row/" .. name
end

-- Drags `name` out of `view` and lets an application take it before the system says the drag is over (`early`) or
-- after: what the program was asked to write, and what the page told of the delivery.
local function dragged_out(view, name, early)
	local page = source(view)
	page:get_by_id(row_of(view, name)):drag_out(5000, 400)
	local into = test.temp_dir()
	local placed = nil
	if early then
		placed = page:deliver(1, into)
		page:finish_carry(true)
	else
		page:finish_carry(true)
		placed = page:deliver(1, into)
	end
	page:wait_for(function()
		return #page:calls("deliver") == 1 or page:says("could not be sent")
	end)
	return page, placed
end

for _, view in ipairs({ "list", "columns", "tree", "icons" }) do
	for _, early in ipairs({ false, true }) do
		for _, name in ipairs({ "proje", "readme.txt" }) do
			test(
				"a "
					.. (name == "proje" and "folder" or "file")
					.. " dragged out of the "
					.. view
					.. " view is written when the application asks "
					.. (early and "before" or "after")
					.. " the drag is over",
				function()
					local page, placed = dragged_out(view, name, early)
					assert(not page:says("could not be sent"), "nothing failed")
					expect(#page:calls("deliver")):to_be(1)
					expect(page:calls("deliver")[1].params):to_equal({
						handle = placed.handle,
						path = "/home/me/kaynak/" .. name,
						folder = name == "proje" or nil,
					})
				end
			)
		end
	end
end

for _, view in ipairs({ "list", "columns", "tree", "icons" }) do
	test(
		"a name taken hold of at its picture or at the far end of its row is the same drag in the " .. view .. " view",
		function()
			for _, at in ipairs({ 0.05, 0.9 }) do
				local page = source(view)
				local box = page:get_by_id(row_of(view, "proje")):bounds()
				page:hold_drag_between(box.x + box.w * at, box.y + box.h / 2, 5000, 400)
				expect(#page:carries()):to_be(1)
				page:deliver(1, test.temp_dir())
				page:finish_carry(true)
				page:wait_for(function()
					return #page:calls("deliver") == 1
				end)
				assert(not page:says("could not be sent"), "nothing failed")
				expect(page:calls("deliver")[1].params.path):to_be("/home/me/kaynak/proje")
			end
		end
	)
end

test("an application that asks before the drag is over and again after is one drag, with one strip", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	local into = test.temp_dir()
	page:deliver(1, into)
	page:finish_carry(true)
	page:deliver(2, into)
	says(page, "Sent 2 items")
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
	expect(#page:calls("deliver")):to_be(2)
end)

test("a Stop pressed before the drag is over still holds after it", function()
	local page = open({ hold = { "deliver" } })
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	local into = test.temp_dir()
	page:deliver(1, into)
	says(page, "Sending 1 of 2")
	page:get_by_role("button", { name = "Stop" }):click()
	says(page, "Stopped")
	page:finish_carry(true)
	page:deliver(2, into)
	expect(#page:calls("deliver")):to_be(1)
end)

test("a drag of a name is the drag that began, not the last one of the name that was from another folder", function()
	local files = tree()
	files["/home/me/a"] = { { name = "src", dir = true, size = 0, modified = 1 } }
	files["/home/me/b"] = {
		{ name = "src", dir = true, size = 0, modified = 1 },
		{ name = "only-in-b.txt", size = 3, modified = 1 },
	}
	table.insert(files["/home/me"], { name = "a", dir = true, size = 0, modified = 6 })
	table.insert(files["/home/me"], { name = "b", dir = true, size = 0, modified = 7 })
	local page = open({ files = files, start = "/home/me/a" })
	says(page, "src")
	page:get_by_id("files/row/src"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/a/src")
	-- The folder of the same name in another folder, asked for before the drag is over: the one that is dragged now.
	page:get_by_role("button", { name = "Enclosing folder" }):click()
	says(page, "Documents")
	page:get_by_role("option", { name = "b" }):click()
	page:press("enter")
	says(page, "only-in-b.txt")
	page:get_by_id("files/row/src"):drag_out(5000, 400)
	page:deliver(1, test.temp_dir())
	page:finish_carry(true)
	page:wait_for(function()
		return #page:calls("deliver") == 2
	end)
	expect(page:calls("deliver")[2].params.path):to_be("/home/me/b/src")
end)

test(
	"a drag of a name that another drag of it had marks for is the files it began with, asked for before it is over",
	function()
		local page = open()
		page:get_by_id("files/row/main.rs"):drag_out(5000, 400)
		page:finish_carry(true)
		mark(page, "archive.pdf", "main.rs")
		page:get_by_id("files/row/main.rs"):drag_out(5000, 400)
		-- The first of this drag is archive.pdf: the drag before it had main.rs alone.
		page:deliver(1, test.temp_dir())
		page:finish_carry(true)
		page:wait_for(function()
			return #page:calls("deliver") == 1
		end)
		expect(page:calls("deliver")[1].params.path):to_be("/home/me/archive.pdf")
	end
)

test(
	"what a drag out came to that is not whole stays until the next drag or the person closes it, and what was left out is listed",
	function()
		local page = open({
			told = {
				["/home/me/Documents"] = {
					folder = true,
					left_out_count = 7,
					left_out = {
						{ path = "raw/a.cr3", reason = "unreadable" },
						{ path = "run.sock", reason = "special" },
						{ path = "x", reason = "name" },
						{ path = "y", reason = "link" },
						{ path = "z", reason = "io" },
					},
				},
			},
		})
		page:get_by_id("files/row/Documents"):drag_out(5000, 400)
		page:finish_carry(true)
		page:deliver(1, test.temp_dir())
		says(page, "Sent Documents \u{2014} 7 left out")
		says(page, "Documents/raw/a.cr3 could not be read")
		says(page, "Documents/run.sock is not a file or a folder")
		says(page, "and 2 more left out")
		-- It is not a note that goes: the person goes on, and a good while after it is there still.
		page:get_by_role("option", { name = "Projects" }):click()
		page:press("enter")
		page:wait_for(function()
			return page:says("Projects") and page:get_by_role("button", { name = "Close" }):exists()
		end)
		page:advance(30)
		assert(page:says("Sent Documents \u{2014} 7 left out"), "the result is still there")
		page:get_by_role("button", { name = "Close" }):click()
		gone(page, "Sent Documents \u{2014} 7 left out")
	end
)

test("a single name that was left out of a folder is said at the head of the line, with why", function()
	local page = open({
		told = {
			["/home/me/Documents"] = {
				folder = true,
				left_out_count = 1,
				left_out = { { path = "raw/a.cr3", reason = "unreadable" } },
			},
		},
	})
	page:get_by_id("files/row/Documents"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	says(page, "Sent Documents \u{2014} Documents/raw/a.cr3 could not be read")
	page:advance(30)
	assert(page:says("Documents/raw/a.cr3 could not be read"), "it stays")
end)

test("a file that was sent is told as sent, and the line goes by itself", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	page:deliver(1, into)
	page:deliver(2, into)
	says(page, "Sent 2 items")
	assert(page:get_by_role("button", { name = "Close" }):exists(), "it can be closed by the person")
	-- It is there for a moment, and the page draws no frame while it waits for the moment to be over.
	page:advance(1.5)
	assert(page:says("Sent 2 items"), "it is shown for a few seconds")
	page:advance(2.5)
	gone(page, "Sent 2 items")
	assert(not page:get_by_role("button", { name = "Close" }):exists(), "nothing is left of it")
end)

test("the line of a drag that went whole goes by itself with less motion too", function()
	local made = program()
	local page = test.open({ calls = made.calls, size = { 1100, 700 }, reduce_motion = true })
	expect(page):to_say("archive.pdf")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	says(page, "Sent archive.pdf")
	page:advance(4)
	gone(page, "Sent archive.pdf")
end)

test("drags that go at once are one line, with one bar and one Stop, and what they came to is one line too", function()
	local page = open({ hold = { "deliver" } })
	local into = test.temp_dir()
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "Sending archive.pdf")
	page:get_by_id("files/row/main.rs"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "Sending 2 items")
	assert(not page:says("Sending archive.pdf"), "the drags are not a line each")
	expect(#page:get_by_role("progress"):all()):to_be(1)
	expect(#page:get_by_role("button", { name = "Stop" }):all()):to_be(1)
	page:get_by_role("button", { name = "Stop" }):click()
	says(page, "Stopped")
	for _, call in ipairs(page:calls("deliver")) do
		assert(call.cancelled, "the one Stop gives all of them up")
	end
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
end)

test("drags that went whole one after the other are one line that says how many items", function()
	local page = open()
	local into = test.temp_dir()
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "Sent archive.pdf")
	page:get_by_id("files/row/main.rs"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "Sent main.rs")
	assert(not page:says("Sent archive.pdf"), "the next drag took the place of the last")
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
end)

test("what a drag came to that is amiss stays, and the next drag out takes its place: lines never pile up", function()
	local page = open({
		refuse = {
			["/home/me/main.rs"] = "Main could not be written.",
			["/home/me/notes.md"] = "Notes could not be written.",
		},
	})
	local into = test.temp_dir()
	page:get_by_id("files/row/main.rs"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "main.rs could not be sent")
	says(page, "Main could not be written.")
	-- Nothing is asked of the person: it is there a good while after, and is still the one line.
	page:advance(30)
	assert(page:says("main.rs could not be sent"), "it stays")
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
	-- The next drag out is the line now, whether it goes whole or not.
	page:get_by_id("files/row/notes.md"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "notes.md could not be sent")
	assert(not page:says("main.rs could not be sent"), "the last is not left behind")
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, into)
	says(page, "Sent archive.pdf")
	assert(not page:says("notes.md could not be sent"), "a drag that went whole takes it place too")
	expect(#page:get_by_role("button", { name = "Close" }):all()):to_be(1)
	-- And that one goes by itself, being whole.
	page:advance(4)
	gone(page, "Sent archive.pdf")
end)

test("a folder that was stopped before it was whole says that nothing of it was left", function()
	local page = open({ hold = { "deliver" } })
	page:get_by_id("files/row/Documents"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	says(page, "Sending Documents")
	page:get_by_role("button", { name = "Stop" }):click()
	says(page, "Stopped \u{2014} nothing was left where it was going")
end)

test("a drag has one bar however many files it asks for, and Stop gives all of them up", function()
	local page = open({ hold = { "deliver" } })
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	local into = test.temp_dir()
	page:deliver(1, into)
	page:deliver(2, into)
	says(page, "Sending 1 of 2")
	expect(#page:get_by_role("progress"):all()):to_be(1)
	expect(page:get_by_role("progress")):to_have_value("0%")
	-- Half of the first file is out: a quarter of the drag.
	local first = page:calls("deliver")[1]
	page:tell(string.format('{"progress":{"id":%d,"done":350000,"total":700000}}', first.id))
	expect(page:get_by_role("progress")):to_have_value("25%")
	page:get_by_role("button", { name = "Stop" }):click()
	says(page, "Stopped")
	says(page, "A file that was already going may still arrive whole.")
	for _, call in ipairs(page:calls("deliver")) do
		assert(call.cancelled, "each call that was going is given up")
	end
	-- What the application asks for after is not sent, and the strip is where it was.
	page:deliver(1, into)
	expect(#page:calls("deliver")):to_be(2)
	page:get_by_role("button", { name = "Close" }):click()
	gone(page, "Stopped")
end)

test("an application that asks for part of a drag and no more is told as part of it, not as all", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	-- The second file is never asked for: after a while the drag is over, and it says how much of it went.
	says(page, "Sent 1 of 2")
	assert(not page:says("Sent 2 items"), "what was not asked for was not sent")
end)

test("a place the application gives up gives its call up too, and is counted as given up", function()
	local page = open({ hold = { "deliver" } })
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	says(page, "Sending archive.pdf")
	page:give_up_delivery(1)
	says(page, "Given up in the application")
	assert(page:calls("deliver")[1].cancelled, "the program stops writing a place that is gone")
end)

test("a place the application gave up is no failure to tell, and what is told of it is that it was given up", function()
	local page =
		open({ refuse = { ["/home/me/archive.pdf"] = { code = "cancelled", message = "The place was given up." } } })
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(true)
	page:deliver(1, test.temp_dir())
	says(page, "Given up in the application")
	assert(not page:says("could not be sent"), "it is not a failure")
	assert(not page:says("The place was given up."), "and the program's words are not shown")
end)

test(
	"Escape does not stop a drag that is going out: Stop is the strip's button and a command of the palette",
	function()
		local page = open({ hold = { "deliver" } })
		-- Nothing is going out: the command is not on offer.
		page:press("f1")
		says(page, "Do it")
		page:type("stop send")
		gone(page, "Stop sending")
		page:press("escape")
		gone(page, "Do it")
		page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
		page:finish_carry(true)
		page:deliver(1, test.temp_dir())
		says(page, "Sending archive.pdf")
		-- Escape is the filter's and the palette's, and where it is no one's it is still not Stop; the keys shown do not offer it.
		page:press("escape")
		page:type("arch")
		says(page, "arch")
		page:press("escape")
		assert(not page:calls("deliver")[1].cancelled, "Escape is not Stop")
		assert(page:says("Sending archive.pdf"), "it is still going")
		assert(not page:says("Cancel"), "no key is offered for it")
		-- The palette has it while the drag goes out.
		page:press("f1")
		says(page, "Do it")
		page:type("stop send")
		says(page, "Stop sending")
		page:press("enter")
		says(page, "Stopped")
		assert(page:calls("deliver")[1].cancelled, "the call is given up")
	end
)

test("a drag the system says nothing took is still sent what it carried to an application that asks", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	page:finish_carry(false)
	local placed = page:deliver(2, test.temp_dir())
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params):to_equal({ handle = placed.handle, path = "/home/me/main.rs" })
end)

test("a name that begins with a dot is given to the application without it, and is sent all the same", function()
	local files = tree()
	table.insert(files["/home/me"], { name = ".rc", size = 4, modified = 1 })
	local page = open({ files = files })
	expect(page):to_say(".rc")
	page:get_by_id("files/row/.rc"):drag_out(5000, 400)
	page:finish_carry(true)
	local placed = page:deliver(1, test.temp_dir())
	expect(placed.name):to_be("rc")
	page:wait_for(function()
		return #page:calls("deliver") == 1
	end)
	expect(page:calls("deliver")[1].params.path):to_be("/home/me/.rc")
end)

test("a kit that cannot carry files says the words of a drag as it did, and does not fall", function()
	local made = program()
	local start = made.calls.start
	made.calls.start = function()
		local told = start()
		told.without = { "element.carry_files" }
		return told
	end
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	expect(page):to_say("archive.pdf")
	page:get_by_id("files/row/archive.pdf"):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(carried.text):to_be("'/home/me/archive.pdf'")
	expect(carried.files):to_be_nil()
end)

test("a new folder and a new name are asked of the person, and the program makes them", function()
	local page, made = open()
	page:press("cmd+alt+n")
	says(page, "New folder")
	page:press("cmd+a")
	page:type("Pictures")
	page:press("enter")
	says(page, "Pictures")
	assert(called(page, "mkdir", { dir = "/home/me", name = "Pictures" }), "the program was asked to make it")
	assert(find_in(made.files["/home/me"], "Pictures") ~= nil, "and made it")
	page:press("home")
	page:press("f2")
	says(page, "Rename")
	page:press("cmd+a")
	page:type("Docs")
	page:press("enter")
	says(page, "Docs")
	assert(called(page, "rename", { path = "/home/me/Documents", name = "Docs" }), "the name was changed")
	assert(page:get_by_role("option", { name = "Documents" }):exists() == false, "and the old one is gone")
end)

test("a new name that is taken is told by the program and the page says it", function()
	local page = open()
	page:press("cmd+alt+n")
	says(page, "New folder")
	page:press("cmd+a")
	page:type("Projects")
	page:press("enter")
	says(page, "A name is there already.")
end)

test("the keys that edit a field are the field's: with the filter in use the commands do nothing", function()
	local page = open()
	page:press("cmd+f")
	page:type("no")
	page:press("cmd+z")
	page:press("cmd+v")
	assert(#page:calls("undo") == 0 and #page:calls("transfer") == 0, "the commands waited")
	page:press("escape")
	page:press("cmd+z")
	page:wait_for(function()
		return #page:calls("undo") == 1
	end)
end)

test(
	"enter on a file opens it, a file of a server is offered to be saved here, and the editor and the terminal have keys",
	function()
		local page = open()
		page:press("down")
		page:press("down")
		page:press("enter")
		page:wait_for(function()
			return called(page, "launch", { action = "enter", path = "/home/me/archive.pdf" })
		end)
		page:press("cmd+e")
		page:wait_for(function()
			return called(page, "launch", { action = "edit", path = "/home/me/archive.pdf" })
		end)
		page:press("cmd+j")
		page:wait_for(function()
			return called(page, "launch", { action = "terminal", dir = "/home/me" })
		end)
	end
)

test("from a server a file that cannot be shown is saved on this computer, in the place the person chooses", function()
	local page = open({ remote = true })
	page:press("down")
	page:press("down")
	page:press("enter")
	says(page, "Save archive.pdf on this computer?")
	page:get_by_role("button", { name = "Save" }):click()
	assert(page:panel() ~= nil and page:panel().kind == "save", "the Save panel is asked for")
	page:choose_place("somewhere")
	page:wait_for(function()
		return #page:calls("send") == 1
	end)
	expect(asked_of(page, "send").path):to_be("/home/me/archive.pdf")
end)

test("a kit that has no range, no drag and no multiple tree takes one name at a time and does not fall", function()
	local made = program()
	local start = made.calls.start
	made.calls.start = function()
		local told = start()
		told.without = { "ui.list.range", "ui.list.drag", "ui.tree.multi" }
		return told
	end
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	expect(page):to_say("notes.md")
	page:hold("cmd")
	page:get_by_role("option", { name = "notes.md" }):click()
	page:hold("")
	assert(page:says("marked") == false, "nothing is marked")
	switch(page, "Tree view")
	expect(page:get_by_role("tree")):to_exist()
	switch(page, "Icons view")
	expect(page:get_by_role("cell", { name = "notes.md" })):to_exist()
end)

test("what the mouse does to a name is in the menu of a right press, each with its key, and each key once", function()
	local page = open()
	page:get_by_role("option", { name = "notes.md" }):right_click()
	local menu = page:menu()
	local seen, titles = {}, {}
	for _, entry in ipairs(menu.entries) do
		if entry.title ~= nil then
			titles[#titles + 1] = entry.title
			if entry.keys ~= nil then
				seen[entry.keys] = (seen[entry.keys] or 0) + 1
			end
		end
	end
	for _, wanted in ipairs({
		"Open",
		"Rename",
		"Copy",
		"Cut",
		"Paste",
		"Move to the trash",
		"New folder",
		"Terminal here",
	}) do
		local found = false
		for _, title in ipairs(titles) do
			found = found or title == wanted
		end
		assert(found, wanted .. " is in the menu: " .. table.concat(titles, ", "))
	end
	for keys, count in pairs(seen) do
		assert(count == 1, keys .. " is written " .. count .. " times in the menu")
	end
end)

test("a name is dragged onto a folder in the tree, with its path, and in the icons", function()
	local page = open()
	switch(page, "Tree view")
	page:get_by_role("treeitem", { name = "archive.pdf" }):drag_to(page:get_by_role("treeitem", { name = "Documents" }))
	page:wait_for(function()
		return #page:calls("transfer") == 1
	end)
	expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/archive.pdf" })
	expect(asked_of(page, "transfer").to):to_be("/home/me/Documents")
	switch(page, "Icons view")
	page:get_by_role("cell", { name = "notes.md" }):drag_to(page:get_by_role("cell", { name = "Projects" }))
	page:wait_for(function()
		return #page:calls("transfer") == 2
	end)
	expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/notes.md" })
	expect(asked_of(page, "transfer").to):to_be("/home/me/Projects")
end)

-- --- A drag held midway: what a person sees, and the places it is put down on ----------------------------------------

local function row(page, name)
	return page:get_by_role("option", { name = name })
end

-- The ground the words of a thing are read against, as its first fill says it ("accent@0.18" is the accent's share).
local function ground_of(thing)
	return thing:grounds()[1]
end

local function marked_ground(ground)
	return ground ~= nil and string.sub(ground, 1, 7) == "accent@"
end

test("a drag held midway shows a card with the names that go and the rows faint where they were", function()
	local page = open()
	mark(page, "archive.pdf", "main.rs")
	row(page, "main.rs"):hold_drag_to(row(page, "Documents"))
	expect(page:get_by_id("drag-card"):exists()):to_be(true)
	expect(page:get_by_id("drag-card"):get_by_text("2 items", { exact = true })):to_exist()
	assert(page:get_by_id("files/row/main.rs"):opacity() < 0.5, "a name that goes is faint")
	assert(page:get_by_id("files/row/archive.pdf"):opacity() < 0.5, "and the other")
	expect(page:get_by_id("files/row/notes.md"):opacity()):to_equal(1)
	expect(page:cursor()):to_be("grabbing")
	page:let_go()
	says(page, "Moved 2 names")
	expect(page:get_by_id("drag-card"):exists()):to_be(false)
	expect(asked_of(page, "transfer").to):to_be("/home/me/Documents")
end)

test("a name dragged alone is on the card with its own picture, and the escape key gives the drag up", function()
	local page = open()
	row(page, "notes.md"):hold_drag_to(row(page, "Projects"))
	expect(page:get_by_id("drag-card"):get_by_text("notes.md", { exact = true })):to_exist()
	-- The picture of a markdown file is the accent's, as the row of the list has it.
	expect(page:get_by_id("drag-card"):tints()):to_equal({ "accent" })
	expect(row(page, "notes.md"):tints()):to_equal({ "accent" })
	assert(row(page, "notes.md"):opacity() < 0.5)
	page:press("escape")
	expect(page:get_by_id("drag-card"):exists()):to_be(false)
	expect(page:get_by_id("files/row/notes.md"):opacity()):to_equal(1)
	page:let_go()
	assert(#transfers(page) == 0, "a drag given up moves nothing")
end)

test("alt held makes the card a copy, and what is put down is copied", function()
	local page = open()
	row(page, "notes.md"):hold_drag_to(page:get_by_id("place//home/me/Documents"))
	expect(page:get_by_id("drag-card/copy"):exists()):to_be(false)
	page:hold("alt")
	expect(page:get_by_id("drag-card/copy"):exists()):to_be(true)
	page:let_go()
	says(page, "Copied 1 name")
	local params = asked_of(page, "transfer")
	expect(params.paths):to_equal({ "/home/me/notes.md" })
	expect(params.to):to_be("/home/me/Documents")
	expect(params.copy):to_be(true)
end)

test("a name dragged onto a place of the side or a project is marked there and goes there", function()
	local page = open()
	local place = page:get_by_id("place//home/me/Documents")
	assert(not marked_ground(ground_of(place)), "a place is not marked before")
	row(page, "notes.md"):hold_drag_to(place)
	assert(marked_ground(ground_of(place)), "the place the drag is over is marked: " .. tostring(ground_of(place)))
	expect(page:cursor()):to_be("grabbing")
	-- The place that is open and the folders that are not places are no targets.
	page:get_by_id("place//home/me"):hover()
	expect(page:cursor()):to_be("notallowed")
	page:get_by_id("place//home/me/Projects"):hover()
	assert(marked_ground(ground_of(page:get_by_id("place//home/me/Projects"))), "a project takes it too")
	assert(not marked_ground(ground_of(place)), "and the mark follows the pointer")
	page:let_go()
	says(page, "Moved 1 name")
	expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/notes.md" })
	expect(asked_of(page, "transfer").to):to_be("/home/me/Projects")
	assert(not marked_ground(ground_of(page:get_by_id("place//home/me/Projects"))), "put down, it is not marked")
end)

test(
	"a name dragged onto a part of the path goes into that folder, and the folder that is open takes nothing",
	function()
		local page = open()
		row(page, "archive.pdf"):hold_drag_to(page:get_by_id("path/2"))
		assert(marked_ground(ground_of(page:get_by_id("path/2"))), "the part is marked")
		expect(page:cursor()):to_be("grabbing")
		page:get_by_id("path/3"):hover()
		expect(page:cursor()):to_be("notallowed")
		page:get_by_id("path/2"):hover()
		page:let_go()
		says(page, "Moved 1 name")
		expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/archive.pdf" })
		expect(asked_of(page, "transfer").to):to_be("/home")
	end
)

test("a name dragged onto a folder of the column before goes into it, and alt copies", function()
	local files = tree()
	files["/home"] =
		{ { name = "me", dir = true, size = 0, modified = 1 }, { name = "shared", dir = true, size = 0, modified = 1 } }
	files["/home/shared"] = {}
	local page = open({ files = files, view = "columns", size = { 1800, 700 } })
	expect(page:get_by_id("column2/row/shared"):exists()):to_be(true)
	row(page, "notes.md"):hold_drag_to(page:get_by_id("column2/row/shared"))
	expect(page:cursor()):to_be("grabbing")
	-- The folder that is open is in the column before it, and takes nothing.
	page:get_by_id("column2/row/me"):hover()
	expect(page:cursor()):to_be("notallowed")
	page:get_by_id("column2/row/shared"):hover()
	page:hold("alt")
	page:let_go()
	says(page, "Copied 1 name")
	expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/notes.md" })
	expect(asked_of(page, "transfer").to):to_be("/home/shared")
	expect(asked_of(page, "transfer").copy):to_be(true)
	row(page, "main.rs"):drag_to(page:get_by_id("column1/row/home"))
	says(page, "Moved 1 name")
	expect(asked_of(page, "transfer").to):to_be("/home")
end)

test("a tree gives the card of its names and the picture of each in the colour of its kind", function()
	local page = open()
	switch(page, "Tree view")
	local rust = page:get_by_role("treeitem", { name = "main.rs" })
	local folder = page:get_by_role("treeitem", { name = "Documents" })
	expect(rust:tints()):to_equal({ "error" })
	expect(page:get_by_role("treeitem", { name = "notes.md" }):tints()):to_equal({ "accent" })
	assert(folder:tints()[1] ~= "none", "a folder has a colour of its own")
	rust:hold_drag_to(folder)
	expect(page:get_by_id("drag-card"):get_by_text("main.rs", { exact = true })):to_exist()
	expect(page:get_by_id("drag-card"):tints()):to_equal({ "error" })
	page:let_go()
	says(page, "Moved 1 name")
	expect(asked_of(page, "transfer").to):to_be("/home/me/Documents")
end)

test(
	"a name of the tree and of the icons dragged onto a place or a part of the path goes there by its own path",
	function()
		local page = open()
		switch(page, "Tree view")
		page:get_by_role("treeitem", { name = "archive.pdf" }):hold_drag_to(page:get_by_id("place//home/me/Projects"))
		expect(page:get_by_id("drag-card"):get_by_text("archive.pdf", { exact = true })):to_exist()
		page:let_go()
		says(page, "Moved 1 name")
		expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/archive.pdf" })
		expect(asked_of(page, "transfer").to):to_be("/home/me/Projects")
		switch(page, "Icons view")
		page:get_by_role("cell", { name = "notes.md" }):hold_drag_to(page:get_by_id("path/2"))
		expect(page:get_by_id("drag-card"):get_by_text("notes.md", { exact = true })):to_exist()
		page:let_go()
		page:wait_for(function()
			return #transfers(page) == 2
		end)
		expect(asked_of(page, "transfer").paths):to_equal({ "/home/me/notes.md" })
		expect(asked_of(page, "transfer").to):to_be("/home")
	end
)

test(
	"files from another program that are over a place, a part of the path or a column before mark it and are written there",
	function()
		local files = tree()
		files["/home"] = {
			{ name = "me", dir = true, size = 0, modified = 1 },
			{ name = "shared", dir = true, size = 0, modified = 1 },
		}
		files["/home/shared"] = {}
		local page = open({ files = files })
		local place = page:get_by_id("place//home/me/Documents")
		place:drag_files_over(2)
		assert(marked_ground(ground_of(place)), "the place the files are over is marked")
		page:get_by_id("path/2"):drag_files_over(2)
		assert(marked_ground(ground_of(page:get_by_id("path/2"))), "and a part of the path")
		assert(not marked_ground(ground_of(place)), "one at a time")
		page:drag_files_away()
		assert(not marked_ground(ground_of(page:get_by_id("path/2"))), "gone when they go")
		assert(#page:calls("receive") == 0, "nothing is written where files only passed")
		place:drop_files({ "/outside/x.txt" })
		page:wait_for(function()
			return #page:calls("receive") == 1
		end)
		expect(asked_of(page, "receive").to):to_be("/home/me/Documents")
		assert(not marked_ground(ground_of(place)), "put down, it is not marked")
		page:get_by_id("path/2"):drop_files({ "/outside/y.txt" })
		page:wait_for(function()
			return #page:calls("receive") == 2
		end)
		expect(asked_of(page, "receive").to):to_be("/home")
		switch(page, "Columns view")
		local shared = page:get_by_id("column2/row/shared")
		local before = ground_of(shared)
		shared:drag_files_over(1)
		assert(ground_of(shared) ~= before, "a folder of the column before is marked as a row that takes the files")
		shared:drop_files({ "/outside/z.txt" })
		page:wait_for(function()
			return #page:calls("receive") == 3
		end)
		expect(asked_of(page, "receive").to):to_be("/home/shared")
	end
)

test("a kit that does not put a drag down anywhere has the places take nothing and the names go as before", function()
	local made = program()
	local start = made.calls.start
	made.calls.start = function()
		local told = start()
		told.without = { "ui.list.drop_anywhere", "ui.list.drag_card", "ui.tree.icon_tone" }
		return told
	end
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	expect(page):to_say("notes.md")
	row(page, "notes.md"):hold_drag_to(page:get_by_id("place//home/me/Documents"))
	expect(page:cursor()):to_be("notallowed")
	page:let_go()
	assert(#transfers(page) == 0, "a place takes nothing of a kit that does not carry it")
	row(page, "notes.md"):drag_to(row(page, "Projects"))
	says(page, "Moved 1 name")
	expect(asked_of(page, "transfer").to):to_be("/home/me/Projects")
end)

test("files given by the terminal come with handles, and the program is given the handles", function()
	local page = open()
	page:get_by_id("files/row/Documents"):give_files({ { name = "x.txt", data = "hello" } })
	page:wait_for(function()
		return #page:calls("receive") == 1
	end)
	local given = asked_of(page, "receive").files[1]
	expect(given.name):to_be("x.txt")
	assert(type(given.handle) == "string" and given.handle ~= "", "the program reads the file by its handle")
	expect(asked_of(page, "receive").to):to_be("/home/me/Documents")
end)

test("the pictures of tiles that are scrolled to are asked of when they come into view", function()
	local files = tree()
	for number = 1, 120 do
		table.insert(files["/home/me"], { name = string.format("img%03d.png", number), size = 10, modified = 1 })
	end
	local page = open({ files = files, view = "icons", size = { 480, 400 } })
	page:wait_for(function()
		return #page:calls("thumbs") > 0
	end)
	local before = #page:calls("thumbs")
	page:get_by_id("tiles"):scroll_to(1500)
	page:wait_for(function()
		return #page:calls("thumbs") > before
	end)
	local later = false
	for _, made in ipairs(page:calls("thumbs")) do
		for _, where in ipairs(made.params.paths) do
			later = later
				or where == "/home/me/img050.png"
				or where == "/home/me/img045.png"
				or where == "/home/me/img048.png"
		end
	end
	assert(later, "the tiles that were scrolled to are asked of")
end)

test(
	"with the real program, a name put in the trash is in the trash of a home of its own, and the undo puts it back",
	function()
		local pencere = require("pencere")
		local fs, path = pencere.fs, pencere.path
		-- The program has a home of its own: the trash is its `.Trash`, not the person's.
		local root = fs.realpath(test.temp_dir())
		local home = fs.realpath(test.temp_dir())
		fs.write(path.join(root, "a.txt"), "alpha")
		fs.write(path.join(root, "b.txt"), "bravo")
		local page = test.open({ args = { root }, env = { HOME = home }, size = { 1100, 700 } })
		expect(page):to_say("a.txt")
		page:get_by_role("option", { name = "a.txt" }):click()
		page:press("cmd+backspace")
		page:wait_for(function()
			return not fs.exists(path.join(root, "a.txt"))
		end)
		expect(fs.exists(path.join(root, "b.txt"))):to_be(true)
		assert(#fs.list(home) > 0, "what was put in the trash is in the home that was given")
		page:press("cmd+z")
		page:wait_for(function()
			return fs.exists(path.join(root, "a.txt"))
		end)
		expect(fs.read(path.join(root, "a.txt"))):to_be("alpha")
	end
)
