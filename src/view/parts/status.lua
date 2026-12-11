-- The line at the foot of the page: how many names there are (and how many the filter let through), what git says
-- of the folder (the branch, how far it is from its upstream, how much changed), where it is when the page is on
-- another machine, and the few keys a person starts with.

local kit = require("../lib/kit")
local commands = require("./commands")
local format = require("../lib/format")
local files = require("./files")

local b, S, SIZE = kit.b, kit.S, kit.SIZE

local status = {}

local function chip(words, color)
	return b.text(words):color(color or "dim"):text_size(12):no_shrink()
end

-- The keys a person starts with, from the table, each once: a key that has a button is on its tip.
local function hints(narrow)
	local row = b.div():row():items_center():gap(14):no_shrink()
	if commands.enabled(commands.get("cancel")) then
		return row:child(chip(commands.label("cancel") .. "  " .. commands.get("cancel").hint))
	end
	for _, id in { "enter", "palette", "help" } do
		local command = commands.get(id)
		if command ~= nil and (not narrow or id == "palette") then
			row:child(chip(commands.label(id) .. "  " .. command.hint))
		end
	end
	return row
end

function status.view(width)
	local row = b.div():row():items_center():gap(14):h(SIZE.status):px(12):no_shrink():w_full()
	local narrow = width < 520
	if S.boot ~= nil and S.boot.remote then
		row:child(chip((S.boot.user or "") .. "@" .. (S.boot.host or ""), "info"))
	end
	local here = S.here
	if here ~= nil then
		local words = format.items(here.total)
		if here.filter ~= "" then
			words = string.format("%d of %s", here.total, format.items(here.visible))
		end
		row:child(chip(words))
		if next(S.list.marks) ~= nil or next(S.tree.marks) ~= nil then
			row:child(chip(string.format("%d marked", #files.marked()), "info"))
		end
		if S.busy ~= nil then
			local busy = S.busy
			local at = math.min(math.floor(busy.done or 0) + 1, busy.total or 1)
			row:child(chip(string.format("%s %d of %d", busy.words, at, busy.total or 1), "info"))
		end
		local why = files.uncarriable()
		if why ~= nil then
			row:child(chip(why, "warning"))
		end
		if here.git ~= nil and not narrow then
			local git = here.git
			local line = git.branch
			if git.ahead > 0 then
				line = line .. string.format("  \u{2191}%d", git.ahead)
			end
			if git.behind > 0 then
				line = line .. string.format("  \u{2193}%d", git.behind)
			end
			if git.changed > 0 then
				line = line .. string.format("  %d changed", git.changed)
			end
			row:child(chip(line, git.changed > 0 and "warning" or "dim"))
		end
	end
	row:child(b.div():grow(1))
	row:child(hints(narrow))
	return row
end

return status
