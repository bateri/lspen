-- What a file is, for the page to show beside the list: its text (the first of it, as much as a page can
-- hold), or the picture of it, or the pages of a PDF. A picture and a PDF are given to the view
-- (`files.attach`) and the page draws them by the name that comes back; the one given before is let go, so
-- that the view holds one picture, not every one the cursor passed.

local pencere = require("@pencere")
local fs, files, image, path, text, time =
	pencere.fs, pencere.files, pencere.image, pencere.path, pencere.text, pencere.time
local folder = require("folder")

local preview = {}

-- How much of a file the page is shown, bytes.
local HEAD = 256 * 1024

-- A picture past what a view takes (8 MiB, 4096 points a side) is shown through a smaller copy.
local SIDE = 2048
local MOST = 8 * 1024 * 1024

local IMAGES = { png = true, jpg = true, jpeg = true, svg = true }

local held: string? = nil

-- Lets go of the picture the view was given last.
function preview.release()
	if held ~= nil then
		files.detach(held)
		held = nil
	end
end

local function owner_of(stat: any): string
	return stat.owner or tostring(stat.uid)
end

-- What the page is told of `where`, a path (or a name with its bytes): `{ kind, name, size, modified, mode, owner }`
-- and what the kind adds: text (`text`, `truncated`), a picture (`image`: the name to draw it by, `width`,
-- `height`), a PDF (`pdf`: the name, `pages`, `width`, `height`).
function preview.of(where: string): any
	preview.release()
	local stat = fs.stat(where)
	if stat == nil then
		error({ code = "not-found", message = "There is nothing there." })
	end
	local told: any = {
		path = text.to_wire(where),
		name = text.to_wire(path.basename(where)),
		size = stat.size,
		modified = stat.modified,
		mode = string.format("%04o", stat.mode),
		owner = owner_of(stat),
		kind = "none",
	}
	if stat.kind == "dir" then
		told.kind = "dir"
		return told
	elseif stat.kind ~= "file" then
		return told
	end
	local ext = folder.extension_of(told.name)
	if IMAGES[ext] or ext == "pdf" then
		local ok, info = pcall(image.info, where)
		if ok then
			if ext == "pdf" then
				told.kind = "pdf"
				told.pdf = { name = files.attach(where), pages = info.pages, width = info.width, height = info.height }
				held = told.pdf.name
			else
				told.kind = "image"
				local whole = stat.size <= MOST and info.width <= 4096 and info.height <= 4096
				local name = whole and files.attach(where)
					or files.attach_data(image.thumbnail(where, { width = SIDE, height = SIDE }))
				told.image = { name = name, width = info.width, height = info.height }
				held = name
			end
			return told
		end
	end
	local head = fs.read(where, { length = HEAD })
	local whole, valid = text.valid(head)
	-- A cut in the middle of a letter is not a file that is not text.
	if not whole and #head - valid > 3 then
		told.kind = "binary"
		return told
	end
	told.kind = (ext == "md" or ext == "markdown") and "markdown" or "text"
	told.text = text.to_wire(string.sub(head, 1, valid))
	told.truncated = stat.size > #head
	told.ext = ext
	return told
end

return preview
