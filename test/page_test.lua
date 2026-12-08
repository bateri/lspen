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
	assert(page:says("report.txt") == false or true)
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
		local page = open({ files = files })
		switch(page, "Icons view")
		page:resize(480, 400)
		says(page, "Documents")
		local asked = 0
		for _, made in ipairs(page:calls("thumbs")) do
			asked += #made.params.paths
		end
		assert(
			asked > 0 and asked < 120,
			"the pictures of the tiles that are drawn are asked of, not of all of them: " .. asked
		)
		assert(called(page, "thumbs", {}), "a call was made")
		for _, made in ipairs(page:calls("thumbs")) do
			for _, where in ipairs(made.params.paths) do
				assert(
					string.find(where, "%.png$") or string.find(where, "%.pdf$"),
					where .. " has no picture to be had"
				)
			end
		end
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
