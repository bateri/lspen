-- Tests of the page of lspen. `pencere test` runs every *_test.lua file in this directory: the page is opened under
-- the host with no screen (the kit's own interpreter, laid out and scrolled as a terminal does it) and the test does
-- to it what a person does. The program is a stand-in made of the calls the page makes, over a tree of names that is
-- in the test: nothing here reads a file of the person's.

local test = require("pencere.test")
local expect = test.expect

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
local function program(options)
	options = options or {}
	local files = options.files or tree()
	local state = {
		dir = nil,
		sort = "name",
		desc = false,
		hidden = false,
		filter = "",
		kept = { view = "list", side = true, preview = true },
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
	function calls.remember(params)
		for name, value in pairs(params) do
			state.kept[name] = value
		end
		return {}
	end
	return { calls = calls, state = state, files = files }
end

local function open(options)
	local made = program(options)
	local page = test.open({ calls = made.calls, size = { 1100, 700 } })
	return page, made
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
	expect(page:get_by_label("Filter by name")):to_have_value("")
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

test("the four views are in one place whatever the room, and the ones that are not there yet say so", function()
	local page = open()
	for _, name in ipairs({
		"List view",
		"Columns view is not available yet",
		"Tree view is not available yet",
		"Icons view is not available yet",
	}) do
		expect(page:get_by_role("switch", { name = name })):to_exist()
	end
	assert(page:get_by_role("switch", { name = "Columns view is not available yet" }):state().disabled)
	page:resize(560, 600)
	expect(page:get_by_role("button", { name = "View: List" })):to_exist()
end)
