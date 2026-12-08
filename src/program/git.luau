-- What git says of the names of a folder: the branch and how far it is from its upstream, the letter of
-- each name that changed, and a dot on the folders that have a change inside. It runs `git status` once
-- for the folder (a name with a dash is kept from being an option by `--`) and reads it as the porcelain
-- format 2 says it, so that what is read is the same on every machine git runs on.

local pencere = require("@pencere")
local process = pencere.process

local git = {}

-- What a change of the index and the work tree is to a person: a letter, the more telling one wins where
-- a name has more (a conflict over a change over an addition over a name git does not know).
local RANK = { C = 5, D = 4, M = 4, R = 4, A = 3, U = 2, I = 1 }

local function letter_of(xy: string): string
	local x, y = string.sub(xy, 1, 1), string.sub(xy, 2, 2)
	if x == "U" or y == "U" or xy == "AA" or xy == "DD" then
		return "C"
	elseif x == "D" or y == "D" then
		return "D"
	elseif x == "R" or x == "C" then
		return "R"
	elseif x == "A" then
		return "A"
	end
	return "M"
end

local function stronger(a: string?, b: string): string
	if a == nil or (RANK[b] or 0) > (RANK[a] or 0) then
		return b
	end
	return a
end

export type Status = {
	-- The branch that is checked out ("(detached)" where none is), and how far it is from its upstream.
	branch: string,
	ahead: number,
	behind: number,
	-- The number of names that changed in the whole repository.
	changed: number,
	-- The path of the folder below the top of the repository, "" at the top.
	prefix: string,
	-- The letter of each name of the folder (M, A, D, R, C, U new, I ignored), and which names have a change
	-- inside (the letter that is the strongest of them), by name.
	letters: { [string]: string },
	inside: { [string]: string },
}

-- The status of `dir`, or nil where it is not in a repository (or git is not there).
function git.status(dir: string): Status?
	if process.which("git") == nil then
		return nil
	end
	local top = process.run({
		argv = { "git", "-C", dir, "rev-parse", "--show-prefix" },
		timeout = 5,
		stderr = "discard",
	})
	if not top.ok then
		return nil
	end
	local prefix = top.stdout
	local result = process.run({
		argv = { "git", "-C", dir, "status", "--porcelain=v2", "-z", "--branch", "--ignored=matching", "--", "." },
		timeout = 20,
		max_output = 16 * 1024 * 1024,
		stderr = "discard",
		raw = true,
	})
	if not result.ok then
		return nil
	end
	local status: Status = {
		branch = "(detached)",
		ahead = 0,
		behind = 0,
		changed = 0,
		prefix = prefix,
		letters = {},
		inside = {},
	}
	local fields = {}
	for field in string.gmatch(result.stdout, "([^%z]+)") do
		table.insert(fields, field)
	end
	local index = 1
	while index <= #fields do
		local line = fields[index]
		index += 1
		local kind = string.sub(line, 1, 1)
		local path, letter
		if kind == "#" then
			local head = string.match(line, "^# branch%.head (.+)$")
			if head ~= nil and head ~= "(detached)" then
				status.branch = head
			end
			local ahead, behind = string.match(line, "^# branch%.ab %+(%d+) %-(%d+)$")
			if ahead ~= nil then
				status.ahead, status.behind = tonumber(ahead) :: number, tonumber(behind) :: number
			end
		elseif kind == "1" then
			local xy, rest = string.match(line, "^1 (%S%S) %S+ %S+ %S+ %S+ %S+ %S+ (.+)$")
			path, letter = rest, letter_of(xy or "..")
		elseif kind == "2" then
			-- A rename: the name it had follows as a field of its own.
			local xy, rest = string.match(line, "^2 (%S%S) %S+ %S+ %S+ %S+ %S+ %S+ %S+ (.+)$")
			path, letter = rest, letter_of(xy or "..")
			index += 1
		elseif kind == "u" then
			local rest = string.match(line, "^u %S%S %S+ %S+ %S+ %S+ %S+ %S+ %S+ (.+)$")
			path, letter = rest, "C"
		elseif kind == "?" then
			path, letter = string.sub(line, 3), "U"
		elseif kind == "!" then
			path, letter = string.sub(line, 3), "I"
		end
		if path ~= nil and letter ~= nil then
			if letter ~= "I" then
				status.changed += 1
			end
			-- The path is from the top of the repository: the first name below the folder is the one it is on.
			if prefix == "" or string.sub(path, 1, #prefix) == prefix then
				local below = string.sub(path, #prefix + 1)
				local name, rest = string.match(below, "^([^/]+)(/?.*)$")
				if name ~= nil then
					if rest == "" or rest == "/" then
						status.letters[name] = stronger(status.letters[name], letter)
					elseif letter ~= "I" then
						status.inside[name] = stronger(status.inside[name], letter)
					end
				end
			end
		end
	end
	return status
end

return git
