-- Small pictures for the tiles: the page asks for the files it is drawing, the program makes a picture of each
-- (`image.thumbnail`: a picture, or the first page of a PDF) and gives it to the view (`files.attach_data`), and the
-- page draws it by the name that comes back. What the view holds is let go when the folder changes, so that it holds
-- the pictures of one folder, not of every folder the person passed. On a machine reached over `ssh` the page asks for
-- none: the pictures would cross the connection for tiles that are a glance.

local pencere = require("@pencere")
local fs, files, image = pencere.fs, pencere.files, pencere.image
local folder = require("folder")

local thumbs = {}

-- How the view is given a picture and told to let it go: the view's own, and the tests' where none is there.
thumbs.attach = files.attach_data
thumbs.detach = files.detach

-- The longest side of a small picture, points.
local SIDE = 160

-- How many the view holds at once (a small picture is a few KiB: with this the view holds a few MiB at the most), and
-- the largest file made a picture of.
local MOST = 400
local LARGEST = 64 * 1024 * 1024

local KINDS = { png = true, jpg = true, jpeg = true, svg = true, pdf = true }

-- The names the view was given, by the path of the file they are the picture of.
local held: { [string]: any } = {}
local count = 0

-- Lets go of every picture the view was given.
function thumbs.release()
	for _, made in held do
		if made.name ~= nil then
			thumbs.detach(made.name)
		end
	end
	held = {}
	count = 0
end

-- The small picture of each of `paths`: `{ [path] = { name, width, height } }`. A path that is not a picture, is too
-- large, cannot be read, or comes after the most the view holds is left out, and the page shows its icon.
function thumbs.of(paths: { string }): { [string]: any }
	local told = {}
	for _, where in paths do
		local made = held[where]
		if made == nil and count < MOST and KINDS[folder.extension_of(where)] then
			local stat = fs.stat(where)
			if stat ~= nil and stat.kind == "file" and stat.size <= LARGEST then
				local ok, bytes = pcall(image.thumbnail, where, { width = SIDE, height = SIDE })
				if ok then
					made = { name = thumbs.attach(bytes) }
					local known, info = pcall(image.info, where)
					if known then
						made.width, made.height = info.width, info.height
					end
					held[where] = made
					count += 1
				end
			end
		end
		if made ~= nil then
			told[pencere.text.to_wire(where)] = { name = made.name, width = made.width, height = made.height }
		end
	end
	return told
end

return thumbs
