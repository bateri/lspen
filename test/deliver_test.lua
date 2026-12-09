-- Tests of what is dragged out of the view and let go on another application (Finder, Mail), with the page and the
-- program both the real ones: `pencere test` opens them over a folder of files in the test, the application is played
-- by the test host (`page:deliver`: it makes the places the terminal would and asks for each file), and the program
-- writes what the page tells it to into them.

local test = require("pencere.test")
local expect = test.expect
local pencere = require("pencere")
local fs, path = pencere.fs, pencere.path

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

test("a folder dragged out is words for a terminal and no file for an application", function()
	local page, from = open()
	expect(page):to_say("folder")
	page:get_by_id("files/row/folder"):drag_out(5000, 400)
	local carried = page:carries()[1]
	expect(carried.text):to_be("'" .. path.join(from, "folder") .. "'")
	expect(carried.files):to_be_nil()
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
		assert(not page:says("could not be sent"), "nothing is said of what went well")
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
