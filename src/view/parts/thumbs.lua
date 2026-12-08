-- The small pictures of the tiles, as the page asks for them: the tiles that are drawn say whose picture they want,
-- and after the frame the page asks the program for those it has not asked of (a few dozen at a time), and draws
-- what comes back in place of the icon. None is asked for on a machine reached over `ssh`.

local kit = require("../lib/kit")

local S = kit.S

local thumbs = {}

-- The kinds of file that have a picture of themselves, and how many are asked at once.
local KINDS = { png = true, jpg = true, jpeg = true, svg = true, pdf = true }
local AT_ONCE = 40

local wanted, asked = {}, {}

-- The tile of the file at `path` is drawn: its picture is wanted, if it has one to be had.
function thumbs.want(path, extension)
	if S.boot ~= nil and S.boot.remote then
		return
	end
	if KINDS[extension] and S.thumbs[path] == nil and not asked[path] and #wanted < AT_ONCE then
		table.insert(wanted, path)
	end
end

-- The folder changed: nothing was asked of the one that is open now.
function thumbs.reset()
	wanted, asked = {}, {}
end

-- After the page is laid out (the tiles are made as the layout comes to them): the pictures they wanted are asked of
-- the program.
function thumbs.ask()
	if #wanted == 0 or S.here == nil then
		return
	end
	local paths = wanted
	wanted = {}
	for _, path in paths do
		asked[path] = true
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
end

return thumbs
