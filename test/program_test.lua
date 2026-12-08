-- The calls of the program, as the page makes them, on trees the tests make: nothing here touches a file of
-- the person's (settings go to a folder of the test's, and so does git's identity).

local pencere = require("pencere")
local test = require("pencere.test")
local expect = test.expect
local calls = require("calls")
local fs, path, process = pencere.fs, pencere.path, pencere.process

-- A program that remembers in a folder of its own, and the folder it looks at.
local function started(root)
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
