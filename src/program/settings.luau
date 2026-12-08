-- What lspen remembers for the person between runs: the view it was in, the sort, which of the side and
-- the preview are shown, and the folders it was in last. One JSON file in the app's config folder.

local pencere = require("@pencere")
local fs, json, path = pencere.fs, pencere.json, pencere.path

local settings = {}

local VIEWS = { list = true, columns = true, tree = true, icons = true }
local SORTS = { name = true, modified = true, size = true, kind = true }

-- How many folders it remembers.
local RECENT = 12

local function defaults()
	return { view = "list", side = true, preview = true, hidden = false, sort = "name", desc = false, recent = {} }
end

-- The file settings are kept in, in `dir` (the folder the app keeps what it keeps for the person in: nil where there is
-- none, and nothing is kept), made where `make` says so.
local function file(dir: string?, make: boolean): string?
	if dir == nil then
		return nil
	end
	if make then
		pcall(fs.mkdir, dir)
	end
	return path.join(dir, "settings.json")
end

-- What is kept, with what is not there or is not what it should be as it starts. A file that is not JSON is
-- not an error: it is as good as none.
function settings.load(dir: string?): any
	local kept = defaults()
	local where = file(dir, false)
	if where == nil or not fs.exists(where) then
		return kept
	end
	local ok, read = pcall(function()
		return json.decode(fs.read(where))
	end)
	if not ok or type(read) ~= "table" then
		return kept
	end
	if VIEWS[read.view] then
		kept.view = read.view
	end
	if SORTS[read.sort] then
		kept.sort = read.sort
	end
	for _, name in { "side", "preview", "hidden", "desc" } do
		if type(read[name]) == "boolean" then
			kept[name] = read[name]
		end
	end
	if type(read.recent) == "table" then
		for _, dir in read.recent do
			if type(dir) == "string" and #kept.recent < RECENT then
				table.insert(kept.recent, dir)
			end
		end
	end
	return kept
end

-- Writes what is kept. Where it cannot be written (no home, a folder the person may not write) it is not
-- remembered, which is no reason to stop.
function settings.save(kept: any, dir: string?)
	local where = file(dir, true)
	if where == nil then
		return
	end
	pcall(fs.write, where, json.encode(kept))
end

-- The folders it was in last, the latest first, with `dir` put in front.
function settings.remember(kept: any, dir: string)
	local recent = { dir }
	for _, other in kept.recent do
		if other ~= dir and #recent < RECENT then
			table.insert(recent, other)
		end
	end
	kept.recent = recent
end

return settings
