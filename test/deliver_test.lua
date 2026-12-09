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
