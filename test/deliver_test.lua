-- Tests of what is dragged out of the view and let go on another application (Finder, Mail), with the page and the
-- program both the real ones: `pencere test` opens them over a folder of files in the test, the application is played
-- by the test host (`page:deliver`: it makes the places the terminal would and asks for each file), and the program
-- writes what the page tells it to into them.

local test = require("pencere.test")
local expect = test.expect
local pencere = require("pencere")
local fs, path, process = pencere.fs, pencere.path, pencere.process

local function open()
	local from = fs.realpath(test.temp_dir())
	fs.write(path.join(from, "a.txt"), "hello")
	fs.write(path.join(from, "b.bin"), "\0\1\2\255")
	fs.mkdir(path.join(from, "folder"))
	return test.open({ cwd = from, size = { 1100, 700 } }), from
end

local function mark(page, ...)
	for _, name in ipairs({ ... }) do
		local box = page:get_by_role("option", { name = name }):bounds()
		page:click_holding(box.x + 40, box.y + box.h / 2, "cmd")
	end
	page:hold("")
end

local function names(dir)
	local found = {}
	for _, entry in ipairs(fs.list(dir)) do
		found[#found + 1] = entry.name
	end
	table.sort(found)
	return found
end

test("two marked files let go on an application are written by the program, whole, and stay where they were", function()
	local page, from = open()
	expect(page):to_say("a.txt")
	mark(page, "a.txt", "b.bin")
	page:get_by_id("files/row/a.txt"):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(carried.files):to_equal({ { name = "a.txt", size = 5 }, { name = "b.bin", size = 4 } })
	page:finish_carry(true)
	local into = test.temp_dir()
	local second = page:deliver(2, into)
	local first = page:deliver(1, into)
	page:wait_for(function()
		return fs.exists(first.path) and fs.exists(second.path)
	end)
	expect(fs.read(first.path)):to_equal("hello")
	expect(fs.read(second.path)):to_equal("\0\1\2\255")
	expect(names(into)):to_equal({ "a.txt", "b.bin" })
	-- It was a copy: what the person dragged is where it was.
	expect(fs.read(path.join(from, "a.txt"))):to_equal("hello")
	expect(names(from)):to_equal({ "a.txt", "b.bin", "folder" })
end)

test("a folder dragged out is words for a terminal and a folder for an application", function()
	local page, from = open()
	expect(page):to_say("folder")
	page:get_by_id("files/row/folder"):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(carried.text):to_be("'" .. path.join(from, "folder") .. "'")
	expect(carried.files):to_equal({ { name = "folder", size = 0, folder = true } })
end)

test(
	"a file let go where its name is taken is written under the name the application gives it, with its own bytes",
	function()
		local page = open()
		expect(page):to_say("a.txt")
		local into = test.temp_dir()
		fs.write(path.join(into, "a.txt"), "already here")
		-- The first lands as `a 2.txt` and the second, a drag later, as `a 3.txt`: the file is the drag's, not the name's.
		local landed = {}
		for _ = 1, 2 do
			page:get_by_id("files/row/a.txt"):drag_out(5000, 400)
			page:finish_carry(true)
			local placed = page:deliver(1, into)
			page:wait_for(function()
				return fs.exists(placed.path)
			end)
			landed[#landed + 1] = placed
		end
		expect(landed[1].name):to_be("a 2.txt")
		expect(landed[2].name):to_be("a 3.txt")
		expect(fs.read(landed[1].path)):to_equal("hello")
		expect(fs.read(landed[2].path)):to_equal("hello")
		expect(fs.read(path.join(into, "a.txt"))):to_equal("already here")
		assert(not page:says("could not be sent"), "nothing failed")
	end
)

-- The names in the tree that are `name`, one for each folder that is open, by the place they are drawn at.
local function named(page, name)
	local boxes = {}
	for _, item in ipairs(page:get_by_role("treeitem", { name = name }):all()) do
		boxes[#boxes + 1] = item:bounds()
	end
	return boxes
end

local function mark_at(page, boxes)
	for _, box in ipairs(boxes) do
		page:click_holding(box.x + 40, box.y + box.h / 2, "cmd")
	end
	page:hold("")
end

test("two files of one drag that have the same name land as a.txt and a 2.txt, each with its own bytes", function()
	local page, from = open()
	fs.write(path.join(from, "folder", "a.txt"), "another a")
	page:get_by_role("switch", { name = "Tree view" }):click()
	-- The folder is opened in the tree: its a.txt is under it, and both a.txt are marked.
	page:press("enter")
	expect(page):to_say("9 B")
	local boxes = named(page, "a.txt")
	expect(#boxes):to_be(2)
	mark_at(page, boxes)
	page:get_by_id("tree/list/row/" .. path.join(from, "a.txt")):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(#carried.files):to_be(2)
	expect(carried.files[1].name):to_be("a.txt")
	expect(carried.files[2].name):to_be("a.txt")
	page:finish_carry(true)
	local into = test.temp_dir()
	local first = page:deliver(1, into)
	local second = page:deliver(2, into)
	page:wait_for(function()
		return fs.exists(first.path) and fs.exists(second.path)
	end)
	-- One is `a.txt` and the other `a 2.txt`, and each is the file that the number of it in the drag was said to be by
	-- its size (the two are not as long).
	expect(first.name):to_be("a.txt")
	expect(second.name):to_be("a 2.txt")
	expect(#fs.read(first.path)):to_be(carried.files[1].size)
	expect(#fs.read(second.path)):to_be(carried.files[2].size)
	assert(fs.read(first.path) ~= fs.read(second.path), "they are two files")
end)

-- A folder the test puts a tree in: files, a folder in it with a file, an empty folder, names that begin with a dot
-- (a repository's `.git` among them) and links of each kind (relative, absolute, one that leads nowhere).
local function open_tree()
	local from = fs.realpath(test.temp_dir())
	local top = path.join(from, "photos")
	fs.mkdir(path.join(top, "sub"), { parents = true })
	fs.mkdir(path.join(top, "empty"))
	fs.mkdir(path.join(top, ".git"))
	fs.write(path.join(top, "a.txt"), "alpha")
	fs.write(path.join(top, "sub", "inner.bin"), "\0\1\2\255")
	fs.write(path.join(top, ".git", "config"), "[core]")
	fs.write(path.join(top, ".gitignore"), "target\n")
	fs.symlink("a.txt", path.join(top, "relative"))
	fs.symlink(path.join(from, "outside.txt"), path.join(top, "absolute"))
	fs.symlink("nothing-here", path.join(top, "broken"))
	fs.write(path.join(from, "outside.txt"), "not in the folder")
	return test.open({ cwd = from, size = { 1100, 700 } }), from, top
end

-- The tree of a folder as a table: a file is its bytes, a folder a table, a link `{ link = target }`.
local function tree_of(dir)
	local out = {}
	for _, entry in ipairs(fs.list(dir)) do
		local where = path.join(dir, entry.name)
		local stat = fs.lstat(where)
		if stat.kind == "link" then
			out[entry.name] = { link = fs.readlink(where) }
		elseif stat.kind == "dir" then
			out[entry.name] = tree_of(where)
		else
			out[entry.name] = fs.read(where)
		end
	end
	return out
end

local function drag_folder(page, name)
	expect(page):to_say(name)
	page:get_by_id("files/row/" .. name):drag_out(5000, 400)
	page:finish_carry(true)
end

test(
	"a folder let go on an application is written whole: its files, an empty folder, dot names and links as links",
	function()
		local page, from, top = open_tree()
		drag_folder(page, "photos")
		local into = test.temp_dir()
		local placed = page:deliver(1, into)
		expect(placed.folder):to_be(true)
		page:wait_for(function()
			return fs.exists(placed.path) and page:says("Sent photos")
		end)
		local landed = tree_of(placed.path)
		expect(landed):to_equal(tree_of(top))
		expect(landed["relative"]):to_equal({ link = "a.txt" })
		expect(landed["absolute"]):to_equal({ link = path.join(from, "outside.txt") })
		expect(landed["broken"]):to_equal({ link = "nothing-here" })
		expect(landed.empty):to_equal({})
		expect(landed[".git"]):to_equal({ config = "[core]" })
		-- Nothing else is in the folder it was let go on (what is built is built beside, and taken away), and what was
		-- dragged is where it was.
		expect(names(into)):to_equal({ "photos" })
		expect(fs.read(path.join(top, "a.txt"))):to_be("alpha")
		assert(not page:says("could not be sent"), "nothing failed")
	end
)

test("a folder let go where its name is taken is written under the next free name, and what is there stays", function()
	local page, _, top = open_tree()
	drag_folder(page, "photos")
	local into = test.temp_dir()
	fs.mkdir(path.join(into, "photos"))
	fs.write(path.join(into, "photos", "mine.txt"), "there before")
	local placed = page:deliver(1, into)
	expect(placed.name):to_be("photos 2")
	page:wait_for(function()
		return fs.exists(placed.path) and page:says("Sent photos")
	end)
	expect(tree_of(placed.path)):to_equal(tree_of(top))
	expect(tree_of(path.join(into, "photos"))):to_equal({ ["mine.txt"] = "there before" })
	expect(names(into)):to_equal({ "photos", "photos 2" })
end)

test("a file that cannot be read is left out and told, and the rest of the folder lands", function()
	local who = process.run({ argv = { "id", "-u" }, timeout = 5 })
	if who.ok and string.match(who.stdout, "^%s*0") then
		return
	end
	local page, _, top = open_tree()
	local secret = path.join(top, "secret.txt")
	fs.write(secret, "mine")
	process.run({ argv = { "chmod", "000", secret }, timeout = 5 })
	drag_folder(page, "photos")
	local into = test.temp_dir()
	local placed = page:deliver(1, into)
	page:wait_for(function()
		return fs.exists(placed.path) and page:says("left out")
	end)
	process.run({ argv = { "chmod", "644", secret }, timeout = 5 })
	expect(page):to_say("Sent photos, with 1 left out")
	expect(page):to_say("photos/secret.txt could not be read")
	local landed = tree_of(placed.path)
	expect(landed["secret.txt"]):to_be_nil()
	expect(landed["a.txt"]):to_be("alpha")
	expect(landed.sub):to_equal({ ["inner.bin"] = "\0\1\2\255" })
end)
