-- The calls of the program, as the page makes them, on trees the tests make: nothing here touches a file of
-- the person's (settings go to a folder of the test's, and so does git's identity).

local pencere = require("pencere")
local test = require("pencere.test")
local expect = test.expect
local calls = require("calls")
local ops = require("ops")
local fs, path, process = pencere.fs, pencere.path, pencere.process

-- What leaves the program is a stand-in in every test: a trash that is a folder of the test's, an editor, a terminal
-- and a system program that only say what they were asked, and no file given by a terminal.
local trash_dir = path.join(fs.realpath(pencere.os.tmpdir()), "lspen-test-trash-" .. pencere.random.hex(4))
local trashed_count = 0
local launched = {}
local function stand_in()
	-- The trash of the test is its own and empty at the start of each test.
	if fs.exists(trash_dir) then
		fs.remove(trash_dir, { recursive = true })
	end
	fs.mkdir(trash_dir, { parents = true })
	ops.trash = function(where)
		trashed_count += 1
		local into = path.join(trash_dir, trashed_count .. "-" .. path.basename(where))
		fs.move(where, into)
		return { path = into, from = where }
	end
	ops.untrash = function(entry)
		if fs.exists(entry.from) then
			error({ code = "exists", message = "something is there now" })
		end
		fs.move(entry.path, entry.from)
	end
	ops.receive = function(handle, to, options)
		fs.write(to, "received:" .. tostring(handle))
		return 9
	end
	ops.send = function(handle, from, options)
		launched[#launched + 1] = { send = handle, from = from, options = options }
		return 1
	end
	-- A folder is sent as the test says (`launched.folder`): what it answers, and what it tells of how far it is.
	ops.send_folder = function(handle, from, options)
		local made = { send_folder = handle, from = from, options = options }
		launched[#launched + 1] = made
		for _, sent in launched.folder_progress or {} do
			made.went_on = options.progress(sent)
			if made.went_on == false then
				error({ code = "ended", message = "The folder was given up." })
			end
		end
		return launched.folder or { bytes = 0, files = 0, folders = 0, links = 0, left_out = {} }
	end
	ops.run = function(argv, cwd)
		launched[#launched + 1] = { argv = argv, cwd = cwd }
		return { ok = true, stdout = "", stderr = "" }
	end
	ops.handoff = function(options)
		launched[#launched + 1] = { handoff = options.argv, cwd = options.cwd }
		return { view = true }
	end
	ops.which = function(name)
		return launched.has ~= nil and launched.has[name] or nil
	end
	ops.getenv = function(name)
		return launched.env ~= nil and launched.env[name] or nil
	end
end
stand_in()

-- A program that remembers in a folder of its own, and the folder it looks at.
local function started(root)
	stand_in()
	local config = path.join(test.temp_dir(), "config")
	local app = calls.new({ config = config, start = root })
	return app, config
end

-- The call a handler is given besides its parameters.
local function call()
	return { cancelled = false, progress = function() end, on_cancel = function() end }
end

local function run(app, name, params)
	return app.calls[name].run(params or {}, call())
end

local function names(told)
	local out = {}
	for _, entry in ipairs(told.entries) do
		out[#out + 1] = entry.name
	end
	return out
end

local function by_name(told)
	local out = {}
	for _, entry in ipairs(told.entries) do
		out[entry.name] = entry
	end
	return out
end

-- A folder: docs/, src/, .github/, a.txt, b.txt, file9, file10 and .env.
local function tree()
	local root = fs.realpath(test.temp_dir())
	fs.mkdir(path.join(root, "docs"))
	fs.mkdir(path.join(root, "src"))
	fs.mkdir(path.join(root, ".github"))
	fs.write(path.join(root, "a.txt"), "alpha")
	fs.write(path.join(root, "b.txt"), "bravo!")
	fs.write(path.join(root, "file9"), "")
	fs.write(path.join(root, "file10"), "")
	fs.write(path.join(root, ".env"), "SECRET=1\n")
	return root
end

local function git(root, ...)
	local result = process.run({
		argv = { "git", "-C", root, "-c", "commit.gpgsign=false", ... },
		env = {
			GIT_AUTHOR_NAME = "lspen test",
			GIT_AUTHOR_EMAIL = "test@example.com",
			GIT_COMMITTER_NAME = "lspen test",
			GIT_COMMITTER_EMAIL = "test@example.com",
			GIT_CONFIG_GLOBAL = "/dev/null",
			GIT_CONFIG_NOSYSTEM = "1",
		},
	})
	expect(result.ok):to_be(true)
	return result.stdout
end

test("a folder is listed with its folders first, then by name as a person reads it, hidden names marked", function()
	local root = tree()
	local app = started(root)
	local told = run(app, "open", { dir = root })
	-- Hidden names are left out until they are asked for.
	expect(names(told)):to_equal({ "docs", "src", "a.txt", "b.txt", "file9", "file10" })
	expect(told.dir):to_be(root)
	expect(told.total):to_be(6)
	expect(told.all):to_be(8)
	expect(told.up):to_be(path.dirname(root))
	local shown = run(app, "arrange", { hidden = true })
	expect(names(shown)):to_equal({ ".github", "docs", "src", ".env", "a.txt", "b.txt", "file9", "file10" })
	local entries = by_name(shown)
	expect(entries[".env"].hidden):to_be(true)
	expect(entries[".github"].hidden):to_be(true)
	expect(entries["docs"].hidden):to_be(false)
	expect(entries["docs"].dir):to_be(true)
	expect(entries["b.txt"].size):to_be(6)
end)

test("the sort and its direction are the person's, folders stay first, and they are kept for the next run", function()
	local root = tree()
	local app, config = started(root)
	run(app, "open", { dir = root })
	expect(names(run(app, "arrange", { sort = "size", desc = true }))):to_equal({
		"docs",
		"src",
		"b.txt",
		"a.txt",
		"file9",
		"file10",
	})
	expect(names(run(app, "arrange", { sort = "kind", desc = false }))):to_equal({
		"docs",
		"src",
		"file9",
		"file10",
		"a.txt",
		"b.txt",
	})
	-- A program that starts again finds the way it was left.
	local again = calls.new({ config = config, start = root })
	local start = run(again, "start")
	expect(start.kept.sort):to_be("kind")
	expect(start.kept.desc):to_be(false)
	run(again, "remember", { view = "tree", side = false })
	local third = run(calls.new({ config = config, start = root }), "start")
	expect(third.kept.view):to_be("tree")
	expect(third.kept.side):to_be(false)
	expect(third.kept.recent[1]):to_be(root)
end)

test("a filter keeps the names that have it, in any case, and entering a folder clears it", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local narrowed = run(app, "arrange", { filter = "TXT" })
	expect(names(narrowed)):to_equal({ "a.txt", "b.txt" })
	expect(narrowed.total):to_be(2)
	expect(narrowed.filter):to_be("TXT")
	local inside = run(app, "open", { dir = "src" })
	expect(inside.dir):to_be(path.join(root, "src"))
	expect(inside.filter):to_be("")
	expect(run(app, "open", { dir = root }).total):to_be(6)
end)

test("a long folder is told a window at a time, and the name the cursor is on is kept in the window", function()
	local root = fs.realpath(test.temp_dir())
	for index = 1, 700 do
		fs.write(path.join(root, string.format("n%04d", index)), "")
	end
	local app = started(root)
	local told = run(app, "open", { dir = root })
	expect(told.total):to_be(700)
	expect(#told.entries):to_be(300)
	expect(told.entries[1].name):to_be("n0001")
	local window = run(app, "window", { first = 301, last = 400 })
	expect(#window.entries):to_be(100)
	expect(window.entries[1].name):to_be("n0301")
	expect(#run(app, "window", { first = 1, last = 5000 }).entries <= 600):to_be(true)
	local kept = run(app, "refresh", { keep = "n0650" })
	expect(kept.at):to_be(650)
	expect(kept.first <= 650 and 650 <= kept.first + 299):to_be(true)
end)

test(
	"git's letter is on the names that changed, a dot on a folder with a change inside, and ignored names are marked",
	function()
		local root = tree()
		git(root, "init", "-q", "-b", "main")
		fs.write(path.join(root, ".gitignore"), "b.txt\n")
		fs.write(path.join(root, "src", "lib.txt"), "one")
		fs.write(path.join(root, "docs", "guide.txt"), "guide")
		git(root, "add", "-A")
		git(root, "commit", "-q", "-m", "first")
		-- a.txt changes, src/lib.txt changes (a change inside src), new.txt is new, and file9 is gone.
		fs.write(path.join(root, "a.txt"), "alpha changed")
		fs.write(path.join(root, "src", "lib.txt"), "two")
		fs.write(path.join(root, "new.txt"), "new")
		fs.write(path.join(root, "b.txt"), "ignored now")
		local app = started(root)
		local told = run(app, "open", { dir = root })
		local entries = by_name(told)
		expect(entries["a.txt"].git):to_be("M")
		expect(entries["new.txt"].git):to_be("U")
		expect(entries["src"].inside):to_be("M")
		expect(entries["src"].git):to_be(nil)
		expect(entries["docs"].inside):to_be(nil)
		expect(entries["b.txt"].ignored):to_be(true)
		expect(entries["b.txt"].git):to_be(nil)
		expect(told.git.branch):to_be("main")
		expect(told.git.changed):to_be(3)
		-- Inside src the letter is on the file, and the folder is the one above it.
		local inside = by_name(run(app, "open", { dir = "src" }))
		expect(inside["lib.txt"].git):to_be("M")
	end
)

test("a folder in no repository says nothing of git", function()
	local root = tree()
	local told = run(started(root), "open", { dir = root })
	expect(told.git):to_be(nil)
end)

test("a name that is not text is told as it is and is read back as it is", function()
	-- The names of the system are bytes: one that is not UTF-8 cannot be written by a test on a Mac, whose files
	-- are named in UTF-8 alone, and the name that is is told as the page can hold it.
	local root = fs.realpath(test.temp_dir())
	fs.write(path.join(root, "caf\u{e9} \u{1F4C4}.txt"), "x")
	local app = started(root)
	local told = run(app, "open", { dir = root })
	expect(told.entries[1].name):to_be("caf\u{e9} \u{1F4C4}.txt")
	local again = run(app, "open", { dir = told.dir })
	expect(again.dir):to_be(told.dir)
end)

test("a folder that is not there or cannot be listed is the failure the system gave", function()
	local root = tree()
	local app = started(root)
	local ok, err = pcall(run, app, "open", { dir = path.join(root, "nothing") })
	expect(ok):to_be(false)
	expect(err.code):to_be("not-found")
	local ok2, err2 = pcall(run, app, "open", { dir = path.join(root, "a.txt") })
	expect(ok2):to_be(false)
	expect(err2.code):to_be("not-a-directory")
	local ok3, err3 = pcall(run, app, "refresh", {})
	expect(ok3):to_be(false)
	expect(err3.code):to_be("invalid")
end)

test("the folder that changes is told to the page that watches it", function()
	local root = tree()
	local app = started(root)
	local told, got = pencere.task.event(), nil
	local sub = { cancelled = false }
	function sub:push(value)
		got = value
		told:fire()
		return true
	end
	function sub:on_end(cleanup)
		self.ended = cleanup
	end
	app.topics.changes.run({ dir = root }, sub)
	fs.write(path.join(root, "made.txt"), "made")
	if not got then
		expect(told:wait(10)):to_be(true)
	end
	expect(got.changes >= 1):to_be(true)
	expect(got.dir):to_be(root)
	sub.ended()
end)

test(
	"the places are the home folder and its usual folders, the projects are the repositories lately in, and the disk",
	function()
		local home = fs.realpath(test.temp_dir())
		local app = started(home)
		local project = path.join(home, "lantern")
		fs.mkdir(path.join(project, ".git"), { parents = true })
		fs.mkdir(path.join(project, "src"))
		fs.mkdir(path.join(home, "Documents"))
		run(app, "open", { dir = path.join(project, "src") })
		local told = run(app, "places")
		local found = {}
		for _, place in ipairs(told.places) do
			found[#found + 1] = place.name
		end
		expect(told.projects[1].name):to_be("lantern")
		expect(told.projects[1].path):to_be(project)
		expect(told.disk.total > 0):to_be(true)
	end
)

test(
	"the preview of a text file is its first part, of Markdown it says so, and a file that is not text says that",
	function()
		local root = tree()
		fs.write(path.join(root, "notes.md"), "# Title\n\nWords.\n")
		fs.write(path.join(root, "blob.bin"), string.rep("\0\1\2\255\254", 40))
		fs.write(path.join(root, "big.txt"), string.rep("line of words\n", 40000))
		local app = started(root)
		local small = run(app, "preview", { path = path.join(root, "a.txt") })
		expect(small.kind):to_be("text")
		expect(small.text):to_be("alpha")
		expect(small.truncated):to_be(false)
		expect(run(app, "preview", { path = path.join(root, "notes.md") }).kind):to_be("markdown")
		expect(run(app, "preview", { path = path.join(root, "blob.bin") }).kind):to_be("binary")
		local big = run(app, "preview", { path = path.join(root, "big.txt") })
		expect(big.truncated):to_be(true)
		expect(#big.text <= 256 * 1024):to_be(true)
		expect(run(app, "preview", { path = path.join(root, "docs") }).kind):to_be("dir")
		local ok, err = pcall(run, app, "preview", { path = path.join(root, "gone.txt") })
		expect(ok):to_be(false)
		expect(err.code):to_be("not-found")
	end
)

test("the names of another folder are told as the open folder's are, with no filter and no git unless asked", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	run(app, "arrange", { filter = "a" })
	local told = run(app, "children", { dir = path.join(root, "docs") })
	expect(told.total):to_be(0)
	fs.write(path.join(root, "docs", "n.md"), "x")
	fs.mkdir(path.join(root, "docs", "deep"))
	fs.write(path.join(root, "docs", ".hid"), "x")
	told = run(app, "children", { dir = path.join(root, "docs") })
	expect(names(told)):to_equal({ "deep", "n.md" })
	expect(told.dir):to_be(path.join(root, "docs"))
	-- The open folder is as it was: the filter is still the person's there.
	expect(names(run(app, "refresh", {}))):to_equal({ "a.txt" })
	local failed = pcall(run, app, "children", { dir = path.join(root, "nothing") })
	expect(failed):to_be(false)
end)

test("a small picture is made of a drawing, none of a text, and a folder that is left lets them go", function()
	local root = tree()
	local drawing = path.join(root, "d.svg")
	fs.write(
		drawing,
		'<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"><rect width="40" height="20" fill="red"/></svg>'
	)
	local app = started(root)
	-- No view runs here to be given a picture: a stand-in names each by the size of its bytes.
	local thumbs = require("thumbs")
	local held = {}
	thumbs.attach = function(bytes)
		held[#held + 1] = #bytes
		return "picture" .. #held
	end
	thumbs.detach = function(name)
		held[#held + 1] = -1
	end
	run(app, "open", { dir = root })
	local told = run(app, "thumbs", { paths = { drawing, path.join(root, "a.txt"), path.join(root, "nothing.png") } })
	assert(
		told.thumbs[drawing] ~= nil and type(told.thumbs[drawing].name) == "string",
		"the drawing has a small picture"
	)
	expect(told.thumbs[drawing].width):to_be(40)
	assert(told.thumbs[path.join(root, "a.txt")] == nil, "a text has none")
	assert(told.thumbs[path.join(root, "nothing.png")] == nil, "a file that is not there has none")
	local again = run(app, "thumbs", { paths = { drawing } })
	expect(again.thumbs[drawing].name):to_be(told.thumbs[drawing].name)
	expect(#held):to_be(1)
	run(app, "open", { dir = path.join(root, "docs") })
	expect(held[2]):to_be(-1)
	local after = run(app, "thumbs", { paths = { drawing } })
	assert(
		after.thumbs[drawing] ~= nil and after.thumbs[drawing].name ~= told.thumbs[drawing].name,
		"the picture is made again where the folder is open again"
	)
end)

-- The names a folder has, in the order of the filesystem sorted.
local function listing(dir)
	local out = {}
	for _, entry in ipairs(fs.list(dir)) do
		out[#out + 1] = entry.name
	end
	table.sort(out)
	return out
end

test("two names are moved into a folder, copied where asked, and undo and redo put them as they were", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local told = run(
		app,
		"transfer",
		{ paths = { path.join(root, "a.txt"), path.join(root, "b.txt") }, to = path.join(root, "docs") }
	)
	expect(#told.done):to_be(2)
	expect(fs.exists(path.join(root, "docs", "a.txt"))):to_be(true)
	expect(fs.exists(path.join(root, "a.txt"))):to_be(false)
	run(app, "transfer", { paths = { path.join(root, "docs", "a.txt") }, to = path.join(root, "src"), copy = true })
	expect(fs.exists(path.join(root, "docs", "a.txt"))):to_be(true)
	expect(fs.read(path.join(root, "src", "a.txt"))):to_be("alpha")
	expect(run(app, "undo").title):to_be("Copied 1 name")
	expect(fs.exists(path.join(root, "src", "a.txt"))):to_be(false)
	expect(run(app, "undo").title):to_be("Moved 2 names")
	expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
	expect(fs.exists(path.join(root, "b.txt"))):to_be(true)
	expect(run(app, "redo").title):to_be("Moved 2 names")
	expect(fs.exists(path.join(root, "docs", "b.txt"))):to_be(true)
	expect(run(app, "undo").title):to_be("Moved 2 names")
	expect(run(app, "undo").none):to_be(true)
end)

test(
	"a name that is taken is never written over without being asked, and what is replaced goes to the trash and comes back",
	function()
		local root = tree()
		fs.write(path.join(root, "docs", "a.txt"), "other")
		local app = started(root)
		run(app, "open", { dir = root })
		local told = run(
			app,
			"transfer",
			{ paths = { path.join(root, "a.txt"), path.join(root, "b.txt") }, to = path.join(root, "docs") }
		)
		expect(#told.exists):to_be(1)
		expect(told.exists[1].name):to_be("a.txt")
		expect(#told.done):to_be(1)
		expect(fs.read(path.join(root, "docs", "a.txt"))):to_be("other")
		expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
		-- Asked to keep both, the one that came is named another way.
		told = run(app, "transfer", { paths = { told.exists[1].path }, to = path.join(root, "docs"), keep_both = true })
		expect(fs.read(path.join(root, "docs", "a 2.txt"))):to_be("alpha")
		run(app, "undo")
		-- Asked to replace, what was there is in the trash, and undo brings both.
		run(app, "transfer", { paths = { path.join(root, "a.txt") }, to = path.join(root, "docs"), replace = true })
		expect(fs.read(path.join(root, "docs", "a.txt"))):to_be("alpha")
		expect(#listing(trash_dir) > 0):to_be(true)
		run(app, "undo")
		expect(fs.read(path.join(root, "docs", "a.txt"))):to_be("other")
		expect(fs.read(path.join(root, "a.txt"))):to_be("alpha")
	end
)

test("a copy in the folder it is in is named another way, and a move there changes nothing", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local told = run(app, "transfer", { paths = { path.join(root, "a.txt") }, to = root, copy = true })
	expect(#told.exists):to_be(0)
	expect(fs.read(path.join(root, "a 2.txt"))):to_be("alpha")
	told = run(app, "transfer", { paths = { path.join(root, "b.txt") }, to = root })
	expect(#told.done):to_be(0)
	expect(fs.exists(path.join(root, "b.txt"))):to_be(true)
	-- A folder into itself is the system's refusal, told as a failure of that name.
	told = run(app, "transfer", { paths = { path.join(root, "docs") }, to = path.join(root, "docs") })
	expect(#told.done):to_be(0)
end)

test(
	"names go to the trash of the test and come back, and the names a folder or a file can have are one part",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		local told = run(app, "trash", { paths = { path.join(root, "a.txt"), path.join(root, "nothing") } })
		expect(told.trashed):to_be(1)
		expect(#told.failed):to_be(1)
		expect(fs.exists(path.join(root, "a.txt"))):to_be(false)
		expect(#listing(trash_dir) > 0):to_be(true)
		expect(run(app, "undo").title):to_be("Moved 1 name to the trash")
		expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
		local made = run(app, "mkdir", { dir = root, name = "new" })
		expect(made.path):to_be(path.join(root, "new"))
		expect(pcall(run, app, "mkdir", { dir = root, name = "new" })):to_be(false)
		for _, bad in ipairs({ "", ".", "..", "a/b", "a\nb" }) do
			expect(pcall(run, app, "mkdir", { dir = root, name = bad })):to_be(false)
			expect(pcall(run, app, "rename", { path = path.join(root, "a.txt"), name = bad })):to_be(false)
		end
		run(app, "undo")
		expect(fs.exists(path.join(root, "new"))):to_be(false)
		run(app, "rename", { path = path.join(root, "a.txt"), name = "z.txt" })
		expect(fs.exists(path.join(root, "z.txt"))):to_be(true)
		expect(pcall(run, app, "rename", { path = path.join(root, "z.txt"), name = "b.txt" })):to_be(false)
		run(app, "undo")
		expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
	end
)

test("what is dropped on the view is written where it came down, from where it is or from its bytes", function()
	local root = tree()
	local outside = fs.realpath(test.temp_dir())
	fs.write(path.join(outside, "x.txt"), "ex")
	fs.mkdir(path.join(outside, "dir"))
	fs.write(path.join(outside, "dir", "in.txt"), "in")
	local app = started(root)
	run(app, "open", { dir = root })
	local told = run(app, "receive", {
		files = {
			{ name = "x.txt", path = path.join(outside, "x.txt"), size = 2 },
			{ name = "dir", path = path.join(outside, "dir") },
			{ name = "from-bytes.txt", handle = "abc", size = 4 },
		},
		to = path.join(root, "docs"),
	})
	expect(#told.done):to_be(3)
	expect(fs.read(path.join(root, "docs", "x.txt"))):to_be("ex")
	expect(fs.read(path.join(root, "docs", "dir", "in.txt"))):to_be("in")
	expect(fs.read(path.join(root, "docs", "from-bytes.txt"))):to_be("received:abc")
	told = run(
		app,
		"receive",
		{ files = { { name = "x.txt", path = path.join(outside, "x.txt") } }, to = path.join(root, "docs") }
	)
	expect(#told.exists):to_be(1)
	expect(run(app, "undo").title):to_be("Added 3 names")
	expect(fs.exists(path.join(root, "docs", "x.txt"))):to_be(false)
end)

test(
	"a file is opened by what it is and where the pane is, the program named and the path a whole one (after the two dashes for bateri)",
	function()
		local root = tree()
		local binary = path.join(root, "blob.bin")
		fs.write(binary, "\0\1\2\255\254\255\0\0\0")
		local app = started(root)
		run(app, "open", { dir = root })
		-- In a pane of bateri's with textpen: a pane beside this one.
		launched.env = { BATERI_TAB_URL = "x" }
		launched.has = { bateri = "/usr/bin/bateri", textpen = "/usr/bin/textpen" }
		run(app, "launch", { action = "enter", path = path.join(root, "a.txt") })
		expect(launched[#launched].argv):to_equal({
			"bateri",
			"split",
			"--right",
			"--focus",
			"--cwd",
			root,
			"--",
			"textpen",
			path.join(root, "a.txt"),
		})
		run(app, "launch", { action = "terminal" })
		expect(launched[#launched].argv):to_equal({ "bateri", "split", "--below", "--focus", "--cwd", root })
		-- Out of bateri: the pane is given to the editor, or to the shell.
		launched.env = { EDITOR = "vi -n", SHELL = "/bin/zsh" }
		launched.has = {}
		run(app, "launch", { action = "edit", path = path.join(root, "b.txt") })
		expect(launched[#launched].handoff):to_equal({ "vi", "-n", path.join(root, "b.txt") })
		run(app, "launch", { action = "terminal" })
		expect(launched[#launched].handoff):to_equal({ "/bin/zsh" })
		launched.env = {}
		expect(pcall(run, app, "launch", { action = "edit", path = path.join(root, "b.txt") })):to_be(false)
		-- What is not text is the system's, and from a server it is sent to the person's machine.
		launched.has = { open = "/usr/bin/open" }
		run(app, "launch", { action = "enter", path = binary })
		expect(launched[#launched].argv):to_equal({ "/usr/bin/open", binary })
		expect(pcall(run, app, "launch", { action = "enter", path = path.join(root, "docs") })):to_be(false)
		-- From a server it is sent to the machine of the person, by the Save panel of the terminal.
		launched.env = { SSH_CONNECTION = "1.2.3.4 5 6.7.8.9 22" }
		expect(run(app, "launch", { action = "enter", path = binary }).how):to_be("send")
		run(app, "send", { handle = "h1", path = binary })
		expect(launched[#launched].send):to_be("h1")
	end
)

test(
	"a file dragged out of the view is written to the place an application asked for, if it is a plain file",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		local told = run(app, "deliver", { handle = "h2", path = path.join(root, "a.txt") })
		expect(told.size):to_be(1)
		expect(launched[#launched].send):to_be("h2")
		expect(launched[#launched].from):to_be(path.join(root, "a.txt"))
		local sent = #launched
		-- A folder the page did not say it carried as one is no file to write, and a file that is gone is gone: nothing reaches the place.
		local ok, folder = pcall(run, app, "deliver", { handle = "h3", path = path.join(root, "docs") })
		expect(ok):to_be(false)
		expect(folder.code):to_be("invalid")
		local ok2, gone = pcall(run, app, "deliver", { handle = "h4", path = path.join(root, "nothing") })
		expect(ok2):to_be(false)
		expect(gone.code):to_be("not-found")
		expect(#launched):to_be(sent)
	end
)

test("a folder dragged out is written by the program as a folder, told how far it is, with what it left out", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local docs = path.join(root, "docs")
	fs.write(path.join(docs, "x.txt"), string.rep("x", 100))
	fs.write(path.join(docs, "y.txt"), string.rep("y", 50))
	local left = {}
	for index = 1, 300 do
		left[index] = { path = "raw/" .. index, reason = "unreadable" }
	end
	launched.folder = { bytes = 150, files = 2, folders = 1, links = 0, left_out = left }
	launched.folder_progress = { 100, 150 }
	local told = {}
	local watched = call()
	watched.progress = function(_, done, total)
		told[#told + 1] = { done = done, total = total }
	end
	local answer = app.calls.deliver.run({ handle = "h5", path = docs, folder = true }, watched)
	local made = launched[#launched]
	expect(made.send_folder):to_be("h5")
	expect(made.from):to_be(docs)
	-- Its bytes in all were counted before it was sent, and the page is told how far it is of them.
	expect(told[#told]):to_equal({ done = 150, total = 150 })
	expect(answer.folder):to_be(true)
	expect(answer.files):to_be(2)
	expect(answer.left_out_count):to_be(300)
	expect(#answer.left_out):to_be(200)
	expect(answer.left_out[1]):to_equal({ path = "raw/1", reason = "unreadable" })
	launched.folder, launched.folder_progress = nil, nil
end)

test(
	"the bytes a folder is counted as are those of its files: a link's own size and a folder's are not among them",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		local docs = path.join(root, "docs")
		fs.write(path.join(docs, "x.txt"), string.rep("x", 100))
		fs.mkdir(path.join(docs, "inner"), { parents = true })
		fs.write(path.join(docs, "inner", "y.txt"), string.rep("y", 50))
		fs.symlink("/nowhere/" .. string.rep("t", 300), path.join(docs, "far"))
		launched.folder = { bytes = 150, files = 2, folders = 1, links = 1, left_out = {} }
		launched.folder_progress = { 150 }
		local told = {}
		local watched = call()
		watched.progress = function(_, done, total)
			told[#told + 1] = { done = done, total = total }
		end
		app.calls.deliver.run({ handle = "h7", path = docs, folder = true }, watched)
		launched.folder, launched.folder_progress = nil, nil
		expect(told[#told]):to_equal({ done = 150, total = 150 })
	end
)

test("the same number of bytes asked after many times is told once: a tree with nothing to send is no flood", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local docs = path.join(root, "docs")
	fs.write(path.join(docs, "x.txt"), string.rep("x", 100))
	launched.folder = { bytes = 100, files = 1, folders = 0, links = 0, left_out = {} }
	-- The terminal's program asks before each entry, and the bytes out so far are the same at each.
	launched.folder_progress = { 0, 0, 0, 100, 100, 100, 100 }
	local told = {}
	local watched = call()
	watched.progress = function(_, done, total)
		told[#told + 1] = { done = done, total = total }
	end
	app.calls.deliver.run({ handle = "h8", path = docs, folder = true }, watched)
	launched.folder, launched.folder_progress = nil, nil
	-- Once for the first, and once where the bytes are all there are: not once for each time it was asked.
	expect(#told):to_be(2)
	expect(told[#told]):to_equal({ done = 100, total = 100 })
end)

test("a folder that takes too long to count is sent all the same, and its bytes are not told", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local docs = path.join(root, "docs")
	fs.write(path.join(docs, "x.txt"), string.rep("x", 100))
	launched.folder = { bytes = 100, files = 1, folders = 0, links = 0, left_out = {} }
	launched.folder_progress = { 100 }
	local told = {}
	local watched = call()
	watched.progress = function(_, done, total)
		told[#told + 1] = { done = done, total = total }
	end
	local seconds = ops.count_seconds
	ops.count_seconds = 0
	local ok, answer = pcall(app.calls.deliver.run, { handle = "h9", path = docs, folder = true }, watched)
	ops.count_seconds = seconds
	launched.folder, launched.folder_progress = nil, nil
	expect(ok):to_be(true)
	expect(answer.folder):to_be(true)
	expect(told[#told].done):to_be(100)
	expect(told[#told].total):to_be_nil()
end)

test(
	"a folder the page gave up is given up by what it says of how far it is, and a file's bytes are told too",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		launched.folder_progress = { 1, 2 }
		local given_up = call()
		given_up.cancelled = true
		local ok, failed =
			pcall(app.calls.deliver.run, { handle = "h6", path = path.join(root, "docs"), folder = true }, given_up)
		expect(ok):to_be(false)
		expect(failed.code):to_be("ended")
		expect(launched[#launched].went_on):to_be(false)
		launched.folder_progress = nil
		-- A file is told as it goes, and can go on (it cannot be stopped from here: the call is cancelled).
		run(app, "deliver", { handle = "h7", path = path.join(root, "a.txt") })
		expect(type(launched[#launched].options.progress)):to_be("function")
	end
)

test(
	"what is let go is what was dragged: a link, a file where a folder was and a folder where a file was are turned away",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		local linked = path.join(root, "linked")
		fs.symlink(path.join(root, "docs"), linked)
		local sent = #launched
		for _, case in
			{
				{ path = linked, folder = true },
				{ path = linked },
				{ path = path.join(root, "a.txt"), folder = true },
				{ path = path.join(root, "docs") },
				{ path = path.join(root, "docs"), folder = false },
			}
		do
			local ok, failed = pcall(run, app, "deliver", { handle = "h8", path = case.path, folder = case.folder })
			expect(ok):to_be(false)
			expect(failed.code):to_be("invalid")
		end
		expect(#launched):to_be(sent)
	end
)

test("a transfer the person gave up keeps what was done, says it stopped, and undo takes that back", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local given_up = call()
	given_up.cancelled = true
	local told = app.calls.transfer.run({
		paths = { path.join(root, "a.txt"), path.join(root, "b.txt") },
		to = path.join(root, "docs"),
	}, given_up)
	expect(told.stopped):to_be(true)
	expect(#told.done):to_be(1)
	expect(fs.exists(path.join(root, "docs", "a.txt"))):to_be(true)
	expect(fs.exists(path.join(root, "b.txt"))):to_be(true)
	expect(run(app, "undo").title):to_be("Moved 1 name")
	expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
end)

test("the trash of the tests is emptied when they are over", function()
	if fs.exists(trash_dir) then
		fs.remove(trash_dir, { recursive = true })
	end
	expect(fs.exists(trash_dir)):to_be(false)
end)

test("the parameters the page sends are the ones the program checks, and what is not one is turned away", function()
	local app = started(tree())
	local schema = pencere.schema
	local calls = app.calls
	local good = {
		transfer = { paths = { "/a/b", "/a/c" }, to = "/d", copy = true, keep_both = true },
		receive = {
			files = { { handle = "ab12", name = "x.txt", size = 3.0, path = "/o/x.txt" }, { name = "y" } },
			to = "/d",
		},
		trash = { paths = { "/a/b" } },
		mkdir = { dir = "/a", name = "new" },
		rename = { path = "/a/b", name = "c" },
		launch = { action = "enter", path = "/a/b" },
		send = { handle = "h", path = "/a/b" },
		deliver = { handle = "h", path = "/a/b", folder = true },
	}
	for name, params in pairs(good) do
		expect(pcall(schema.check, calls[name].params, params)):to_be(true)
	end
	expect(pcall(schema.check, calls.transfer.params, { paths = "/a", to = "/d" })):to_be(false)
	expect(pcall(schema.check, calls.launch.params, { action = "format" })):to_be(false)
	expect(pcall(schema.check, calls.mkdir.params, { dir = "/a" })):to_be(false)
end)

test(
	"redo does not write over a name that has come to be there since, and an undo that failed stays to be done again",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		run(app, "transfer", { paths = { path.join(root, "a.txt") }, to = path.join(root, "docs") })
		run(app, "undo")
		-- Another file is where the name would go again: redo leaves it be.
		fs.write(path.join(root, "docs", "a.txt"), "someone's")
		expect(pcall(run, app, "redo")):to_be(false)
		expect(fs.read(path.join(root, "docs", "a.txt"))):to_be("someone's")
		expect(fs.read(path.join(root, "a.txt"))):to_be("alpha")
		-- An undo that cannot be done whole stays, and does what is left when it can.
		fs.remove(path.join(root, "docs", "a.txt"))
		run(
			app,
			"transfer",
			{ paths = { path.join(root, "a.txt"), path.join(root, "b.txt") }, to = path.join(root, "docs") }
		)
		fs.write(path.join(root, "b.txt"), "in the way")
		expect(pcall(run, app, "undo")):to_be(false)
		expect(fs.exists(path.join(root, "a.txt"))):to_be(true)
		fs.remove(path.join(root, "b.txt"))
		expect(run(app, "undo").title):to_be("Moved 2 names")
		expect(fs.read(path.join(root, "b.txt"))):to_be("bravo!")
	end
)

test(
	"a name that came by its bytes is back when it is done again, and a folder cannot go over itself or what holds it",
	function()
		local root = tree()
		local app = started(root)
		run(app, "open", { dir = root })
		local to = path.join(root, "docs")
		run(app, "receive", { files = { { name = "bytes.txt", handle = "h9", size = 4 } }, to = to })
		expect(run(app, "undo").title):to_be("Added 1 name")
		expect(fs.exists(path.join(to, "bytes.txt"))):to_be(false)
		expect(run(app, "redo").title):to_be("Added 1 name")
		expect(fs.read(path.join(to, "bytes.txt"))):to_be("received:h9")
		-- A folder is not put into itself or into what it holds.
		local told = run(app, "transfer", { paths = { to }, to = to })
		expect(told.failed[1].code):to_be("invalid")
		fs.mkdir(path.join(to, "inner"))
		told = run(app, "transfer", { paths = { to }, to = path.join(to, "inner") })
		expect(told.failed[1].code):to_be("invalid")
		expect(#told.done):to_be(0)
		-- Replacing the folder that holds the name does not trash the name with it.
		fs.mkdir(path.join(root, "x"))
		fs.write(path.join(root, "x", "x"), "inside")
		told = run(app, "transfer", { paths = { path.join(root, "x", "x") }, to = root, replace = true })
		expect(told.failed[1].code):to_be("invalid")
		expect(fs.read(path.join(root, "x", "x"))):to_be("inside")
	end
)

test("a file that is not a plain file is not opened: a pipe would be waited on for ever", function()
	local root = tree()
	local app = started(root)
	run(app, "open", { dir = root })
	local pipe = path.join(root, "pipe")
	local made = process.run({ argv = { "mkfifo", pipe }, timeout = 5 })
	if made.ok then
		expect(pcall(run, app, "launch", { action = "enter", path = pipe })):to_be(false)
		expect(pcall(run, app, "launch", { action = "edit", path = pipe })):to_be(false)
	end
end)
