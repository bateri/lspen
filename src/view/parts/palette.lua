-- The palette (F1): a field over every command that can be done now, with its keys. From the same table as the
-- card of keys and the menu of a right click.

local fuzzy = require("@pencere/fuzzy")
local kit = require("../lib/kit")
local commands = require("./commands")
local side = require("./side")

local b, u, S, act = kit.b, kit.u, kit.S, kit.act

local palette = {}

local P = { items = nil, state = nil, serial = 0, mode = "commands" }

local LIMIT = 40

function palette.is_open()
	return S.overlay == "palette"
end

-- `mode` is "commands" (what can be done now) or "places" (the folders the side lists).
function palette.show(mode)
	P.mode = mode or "commands"
	P.items = P.mode == "places" and side.items() or commands.items()
	-- A palette of its own each time: the host keeps the text of a field of the same name, and one opened again
	-- would begin with the words of the last.
	P.serial += 1
	P.state = { query = "", cursor = nil, field = { value = "" } }
	S.overlay = "palette"
end

function palette.hide()
	S.overlay = nil
end

local function found(query, items)
	local rows = {}
	if query == "" then
		for index = 1, math.min(#items, 200) do
			rows[#rows + 1] = items[index]
		end
		return rows
	end
	for _, match in fuzzy.filter(query, items, { text = "title", limit = LIMIT }) do
		rows[#rows + 1] = match.item
	end
	return rows
end

function palette.view(root)
	if S.overlay ~= "palette" then
		return
	end
	root:child(u:palette("palette" .. P.serial, {
		items = P.items,
		state = P.state,
		label = P.mode == "places" and "Places" or "Commands",
		hint = P.mode == "places" and "Find a place" or "Find a command",
		filter = found,
		footer = {
			{ keys = "enter", title = "Do it" },
			{ keys = "escape", title = "Close" },
		},
	}))
end

-- An action of the palette: whether it was one, and its reply.
function palette.action(action)
	if type(action.from) ~= "string" or string.match(action.from, "^palette%d+$") == nil then
		return nil
	end
	if action.kind == "dismiss" then
		S.overlay = nil
		return u:focus(nil)
	elseif action.kind == "query" then
		P.state.cursor = nil
		return true
	elseif action.kind == "pick" then
		S.overlay = nil
		-- The keyboard goes back to the page before the command is done: a command may put it in a field.
		local back = u:focus(nil)
		if P.mode == "places" then
			return b.merge(back, act.open_place(action.item.key))
		end
		return b.merge(back, act.run(action.item.key))
	end
	return true
end

return palette
