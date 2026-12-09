-- The folder as a tree: the names of it, and a folder that is opened shows what is in it, asked of the program when
-- it is opened (`children`) and kept until the folder that is open is another. The cursor is a path: it may be in a
-- folder opened in the tree, and the preview is of that.

local kit = require("../lib/kit")
local kinds = require("../lib/kinds")
local format = require("../lib/format")
local nav = require("./nav")
local files = require("./files")

local b, u, S, act = kit.b, kit.u, kit.S, kit.act

local tree = {}

local ID = "tree"
tree.ID = ID
-- The element the keyboard goes to: the tree's list.
tree.FOCUS = ID .. "/list"

-- How many names of the folder that is open are the tree's top level, at the most.
local MOST = 3000

local TONES = { M = "warn", R = "warn", A = "ok", U = "ok", D = "bad", C = "bad" }

-- The top level of the tree and what is under each folder, as keys (paths), made again where what they are made of
-- changed.
local made = { version = nil, roots = nil, below = {} }

local function roots_of()
	local roots = {}
	for place = 1, math.min(S.here.total, MOST) do
		local entry = S.items[place]
		if entry == nil then
			break
		end
		roots[#roots + 1] = entry.path
	end
	return roots
end

local function children(key)
	local entry = nav.entry_of_path(key)
	if entry == nil or not entry.dir then
		return nil
	end
	local kids = S.kids[key]
	if kids == nil then
		-- Not read yet: it is, when the folder is opened.
		return {}
	end
	if kids.keys == nil then
		kids.keys = {}
		for _, kid in kids.entries do
			kids.keys[#kids.keys + 1] = kid.path
		end
	end
	return kids.keys
end

local function item(key)
	local entry = nav.entry_of_path(key)
	if entry == nil then
		return { title = key }
	end
	local kind = kinds.of(entry)
	return {
		title = entry.name,
		icon = "assets/icons/" .. kind.icon .. ".svg",
		-- The picture is the colour of the kind, as in the other views, and the name keeps its own.
		icon_tone = kit.carries("ui.tree.icon_tone") and kind.color or nil,
		hint = (not entry.dir and entry.size ~= nil) and format.size(entry.size) or nil,
		badge = entry.git,
		badge_tone = entry.git and TONES[entry.git] or nil,
		tip = files.uncarriable_tip(key) or entry.name,
		carry = files.carry_of(key, S.tree.marks[key] == true),
	}
end

-- The tree of the folder that is open.
function tree.view()
	if S.here == nil then
		return b.div():grow(1)
	end
	nav.need(1, math.min(S.here.total, MOST))
	if made.version ~= S.version or made.roots == nil then
		made.roots, made.version = roots_of(), S.version
	end
	if S.here.total == 0 then
		return b.div():col():grow(1):min_w(0):min_h(0):child(act.empty_words())
	end
	local props = files.props("tree")
	props.roots = made.roots
	props.children = children
	props.item = item
	props.state = S.tree
	props.active = true
	props.inset = 4
	return b.div():col():grow(1):min_w(0):min_h(0):child(u:tree(ID, props))
end

-- An action of the tree: whether it was one, and its reply.
function tree.action(action)
	if action.from ~= ID then
		return nil
	end
	if action.kind == "select" then
		files.drop_marks(action)
		act.cursor_moved()
	elseif action.kind == "expand" then
		if action.open then
			nav.children(action.key, true)
		end
		S.version += 1
	elseif action.kind == "open" then
		return act.open_entry(nav.entry_of_path(action.key))
	elseif action.kind == "mark" then
		act.marks_changed()
	elseif action.kind == "move" then
		return files.moved(action)
	end
	return true
end

return tree
