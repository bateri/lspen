-- Where a person goes most: the folders of the home folder that most have, the projects (the folders with git
-- that they were in lately) and the room the disk has. All of it is of the machine the program runs on.

local pencere = require("@pencere")
local fs, path, text = pencere.fs, pencere.path, pencere.text

local places = {}

local NAMES = { "Desktop", "Documents", "Downloads", "Pictures" }

-- The top of the git repository `dir` is in (the folder that has `.git`), nil where it is in none.
function places.project_of(dir: string): string?
	local at = dir
	while true do
		if fs.exists(path.join(at, ".git")) then
			return at
		end
		local up = path.dirname(at)
		if up == at then
			return nil
		end
		at = up
	end
end

-- `{ places, projects, disk }`: the home folder and its usual folders that are there, the repositories the
-- folders in `recent` are in (each once, in the order of `recent`), and what the disk of `dir` has free.
function places.list(dir: string, recent: { string }): any
	local home = pencere.os.home()
	local found = {}
	if home ~= nil then
		table.insert(
			found,
			{ name = text.to_wire(pencere.os.username() or "Home"), path = text.to_wire(home), home = true }
		)
		for _, name in NAMES do
			local where = path.join(home, name)
			local stat = fs.stat(where)
			if stat ~= nil and stat.kind == "dir" then
				table.insert(found, { name = name, path = text.to_wire(where) })
			end
		end
	end
	local projects, seen = {}, {}
	for _, folder in recent do
		local top = fs.exists(folder) and places.project_of(folder) or nil
		if top ~= nil and not seen[top] and #projects < 6 then
			seen[top] = true
			table.insert(projects, { name = text.to_wire(path.basename(top)), path = text.to_wire(top) })
		end
	end
	local ok, space = pcall(fs.space, dir)
	return {
		places = found,
		projects = projects,
		disk = ok and { total = space.total, free = space.available } or nil,
	}
end

return places
