-- The card of keys (⌘?): every command with the keys it has, in groups, from the same table as the palette. A modal
-- over the page; Esc closes it.

local kit = require("../lib/kit")
local commands = require("./commands")

local b, u, S = kit.b, kit.u, kit.S

local help = {}

local SCROLL = "help/scroll"

-- The groups of the card, in the order they stand in the table.
local ORDER = { "Go", "View", "Sort", "Find", "Edit", "Open", "Preview", "Help" }

function help.is_open()
	return S.overlay == "help"
end

function help.show()
	S.overlay = "help"
end

function help.hide()
	S.overlay = nil
end

local function line(command)
	local row = b.div():row():items_center():gap(8):h(24):no_shrink()
	local box = b.div():row():gap(4):w(150):no_shrink()
	for index, words in command.keys or {} do
		if index > 2 then
			break
		end
		box:child(u:kbd(words))
	end
	row:child(box)
	row:child(b.text(command.title):text_size(13):truncate():min_w(0):grow(1))
	return row
end

local function group(name)
	local box = b.div():id("help/group/" .. name):col():gap(4):mb(14)
	box:child(b.text(string.upper(name)):text_size(11.5):color("dim"))
	for _, command in commands.all() do
		if command.group == name and command.keys ~= nil and (command.only == nil or command.only == S.kept.view) then
			box:child(line(command))
		end
	end
	return box
end

function help.view(root)
	if S.overlay ~= "help" then
		return
	end
	local width = math.min(520, S.width - 32)
	local inner = width - 36
	local body = b.div():col():p(16):pb(0):w(width)
	local head = b.div():row():items_center():gap(8):mb(12):w(inner)
	head:child(b.text("Keys"):text_size(15):weight(700))
	head:child(b.spacer())
	head:child(u:button("help-close", { title = "Close", keys = "escape" }))
	body:child(head)
	local column = b.div():col():w(inner):no_shrink()
	for _, name in ORDER do
		column:child(group(name))
	end
	body:child(b.div():id(SCROLL):scroll():max_h(math.max(S.height - 160, 160)):w(inner):child(column))
	root:child(u:modal("help", { width = width, label = "the keys", top = 40 }, body))
end

-- An action of the card: whether it was one.
function help.action(action)
	if
		(action.from == "help" and action.kind == "dismiss") or (action.from == "help-close" and action.kind == "press")
	then
		S.overlay = nil
		return u:focus(nil)
	end
	return nil
end

return help
