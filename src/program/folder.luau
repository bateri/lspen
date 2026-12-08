-- A folder as the program holds it: what is in it (with what git says of each name), the order and the
-- names a person asked for, and the pieces of that, as the page is told them. The page draws what it is
-- given and keeps none of it: sorting, filtering and git's word are here.

local pencere = require("@pencere")
local fs, text = pencere.fs, pencere.text
local git = require("git")

local folder = {}

export type Entry = {
	-- The bytes of the name, and the name as the page is told it (text made of those bytes).
	raw: string,
	name: string,
	dir: boolean,
	link: boolean,
	size: number,
	modified: number,
	hidden: boolean,
	-- The extension in lower case, without its dot ("" where there is none).
	ext: string,
	-- git's letter for the name ("M", "A", "D", "R", "C", "U" for one git does not know), and the letter of the
	-- strongest change inside a folder.
	git: string?,
	inside: string?,
	-- Whether git ignores it.
	ignored: boolean,
	sort_key: string,
}

export type Arrange = {
	sort: string,
	desc: boolean,
	hidden: boolean,
	filter: string,
}

-- The extension of a name: what follows its last dot, as long as something comes before the dot.
local function extension_of(name: string): string
	local ext = string.match(name, "^.+%.([^.]+)$")
	return ext ~= nil and string.lower(ext) or ""
end
folder.extension_of = extension_of

-- Reads the folder `dir`: its names and git's word on them. A folder that cannot be read raises the failure of
-- `fs.list` (`not-found`, `denied`, `not-a-directory`). Where `withgit` is false git is not asked.
function folder.read(dir: string, withgit: boolean?): ({ Entry }, git.Status?)
	local listed = fs.list(dir, { stat = true })
	local status = withgit ~= false and git.status(dir) or nil
	local entries: { Entry } = {}
	for _, item in listed do
		local letter = status ~= nil and status.letters[item.name] or nil
		table.insert(entries, {
			raw = item.name,
			name = text.to_wire(item.name),
			dir = item.kind == "dir" or (item.kind == "link" and item.kind_at == "dir"),
			link = item.kind == "link",
			size = item.size,
			modified = item.modified,
			hidden = item.hidden or string.sub(item.name, 1, 1) == ".",
			ext = extension_of(item.name),
			git = letter ~= "I" and letter or nil,
			inside = status ~= nil and status.inside[item.name] or nil,
			ignored = letter == "I",
			sort_key = text.sort_key(item.name),
		})
	end
	return entries, status
end

-- The order of two names for `how` (name, modified, size, kind): negative where `a` comes first. Names that are
-- alike in it (two folders have no size, two files the same one) are in the order of their names, whichever way
-- the person turned the sort.
local function compare(how: string, a: Entry, b: Entry, desc: boolean): number
	local order = 0
	if how == "modified" then
		order = a.modified - b.modified
	elseif how == "size" and not (a.dir and b.dir) then
		order = a.size - b.size
	elseif how == "kind" then
		if a.ext ~= b.ext then
			order = a.ext < b.ext and -1 or 1
		end
	elseif how == "name" and a.sort_key ~= b.sort_key then
		order = a.sort_key < b.sort_key and -1 or 1
	end
	if order ~= 0 then
		return desc and -order or order
	end
	if a.sort_key ~= b.sort_key then
		return a.sort_key < b.sort_key and -1 or 1
	end
	return 0
end

-- The names a person sees, in the order they asked for: folders first, hidden names left out unless asked
-- for, and only those with `filter` in them (any case) where there is one.
function folder.arrange(all: { Entry }, how: Arrange): { Entry }
	local needle = how.filter ~= "" and text.lower(how.filter) or nil
	local shown: { Entry } = {}
	for _, entry in all do
		if
			(how.hidden or not entry.hidden)
			and (needle == nil or string.find(text.lower(entry.raw), needle, 1, true) ~= nil)
		then
			table.insert(shown, entry)
		end
	end
	table.sort(shown, function(a, b)
		if a.dir ~= b.dir then
			return a.dir
		end
		return compare(how.sort, a, b, how.desc) < 0
	end)
	return shown
end

-- The entries `first` to `last` of `shown`, as the page is told them.
function folder.wire(shown: { Entry }, first: number, last: number): { any }
	local out = {}
	for index = math.max(first, 1), math.min(last, #shown) do
		local entry = shown[index]
		table.insert(out, {
			name = entry.name,
			dir = entry.dir,
			link = entry.link,
			size = entry.size,
			modified = entry.modified,
			hidden = entry.hidden,
			ignored = entry.ignored,
			git = entry.git,
			inside = entry.inside,
		})
	end
	return out
end

return folder
