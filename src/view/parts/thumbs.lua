-- The small pictures of the tiles, as the page asks for them: the tiles that are drawn say whose picture they want,
-- and after the frame the page asks the program for those it has not asked of (a few dozen at a time), and draws
-- what comes back in place of the icon. None is asked for on a machine reached over `ssh`.

local kit = require("../lib/kit")

local b, u, S = kit.b, kit.u, kit.S

local thumbs = {}

-- The kinds of file that have a picture of themselves, and how many are asked at once.
local KINDS = { png = true, jpg = true, jpeg = true, svg = true, pdf = true }
local AT_ONCE = 40
-- How many tiles are noted between two frames: the kit makes a few lines past the ones in view, and only those in
-- view are asked of.
local NOTED = 400
-- The name the tiles go by (as the page names them), and so the elements of its tiles.
local TILES = "tiles"

local wanted, noted, asked = {}, {}, {}
-- How many times in a row the tiles were not laid out where they were asked after: a page drawn once and left alone is
-- laid out a frame later than the one that made the tiles, and is asked after again.
local waited = 0

-- The tile of the file `name` at `path` is made: its picture is wanted, if it has one to be had. It is asked of once
-- the page is laid out and the tile is in view (the kit makes a few lines past the ones in view, and a tile may be
-- made before it is laid out).
function thumbs.want(path, extension, name)
	if S.boot ~= nil and S.boot.remote then
		return
	end
	if KINDS[extension] and S.thumbs[path] == nil and not asked[path] and not noted[path] then
		if #wanted >= NOTED then
			noted[table.remove(wanted, 1).path] = nil
		end
		noted[path] = true
		waited = 0
		table.insert(wanted, { path = path, name = name })
	end
end

-- The folder changed: nothing was asked of the one that is open now.
function thumbs.reset()
	wanted, noted, asked = {}, {}, {}
end

-- After the page is laid out: the pictures of the tiles that are in view are asked of the program, a few dozen at a
-- time. Whether the page is to be laid out again, for tiles that were not laid out yet.
function thumbs.ask()
	if #wanted == 0 or S.here == nil then
		return false
	end
	local view = b.layout.bounds(TILES)
	local paths, rest = {}, {}
	local unplaced = false
	for _, each in wanted do
		local box = view ~= nil and b.layout.bounds(u:name(TILES, "tile", each.name)) or nil
		unplaced = unplaced or box == nil
		if box ~= nil and box.y < view.y + view.h and box.y + box.h > view.y and #paths < AT_ONCE then
			paths[#paths + 1] = each.path
			asked[each.path] = true
			noted[each.path] = nil
		else
			rest[#rest + 1] = each
		end
	end
	wanted = rest
	-- Tiles that are not laid out yet are looked at again after the next frame, a few times at the most.
	local again = unplaced and #paths == 0 and waited < 3
	waited = again and waited + 1 or 0
	if #paths == 0 then
		return again
	end
	local dir = S.here.dir
	kit.call("thumbs", { paths = paths }, function(told, err)
		if err ~= nil or S.here == nil or S.here.dir ~= dir then
			return true
		end
		for path, info in told.thumbs do
			S.thumbs[path] = info
		end
		S.version += 1
		return true
	end)
	return false
end

return thumbs
