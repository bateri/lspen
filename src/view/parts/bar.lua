-- The bar over the page: back, forward and the enclosing folder, the path (each part of it opens that folder),
-- the filter, the four views and the two switches (the places, the preview). What does not fit goes: the path
-- keeps its last part, and the four views are one button with a menu.

local kit = require("../lib/kit")
local commands = require("./commands")
local nav = require("./nav")

local b, u, S, SIZE, act = kit.b, kit.u, kit.S, kit.SIZE, kit.act

local bar = {}

local FILTER = "filter"
local VIEWS_MENU = "views"

-- The four views, in the order they always stand in.
local VIEWS = {
	{ key = "list", title = "List", icon = "assets/icons/list.svg", command = "view_list" },
	{ key = "columns", title = "Columns", icon = "assets/icons/columns.svg", command = "view_columns" },
	{ key = "tree", title = "Tree", icon = "assets/icons/list-tree.svg", command = "view_tree" },
	{ key = "icons", title = "Icons", icon = "assets/icons/layout-grid.svg", command = "view_icons" },
}

bar.FILTER = FILTER

-- Whether the keyboard is in the filter's field.
function bar.typing()
	return u.holder == FILTER
end

-- The keyboard goes to the filter's field.
function bar.focus()
	return u:focus(FILTER)
end

-- Puts `words` in the filter's field: the page's own table and, at once, the host's field (what is typed after it
-- goes on the end of it, not on what the field held before). The reply.
function bar.put(words)
	S.filter.value = words
	local name = u:part(FILTER, "field")
	u:field_text(name, words)
	return { fill = { [name] = { text = words } } }
end

-- The keyboard goes back to the page, to the list.
function bar.leave()
	return u:focus(nil)
end

-- Whether the view is one that can be shown now.
local function offered(key)
	return commands.available[key] == true
end

local function button(id, icon, label, command, extra)
	local props = { icon = icon, label = label, keys = command ~= nil and commands.first(command) or nil }
	for name, value in extra or {} do
		props[name] = value
	end
	return u:icon_button(id, props)
end

-- The parts of the folder's path, each pressable: a part opens that folder. Only as many as the room has.
local function path_row(room)
	local dir = S.here ~= nil and S.here.dir or ""
	local parts = { { name = "/", path = "/" } }
	local at = ""
	for name in string.gmatch(dir, "[^/]+") do
		at = at .. "/" .. name
		parts[#parts + 1] = { name = name, path = at }
	end
	-- As many of the last parts as the room holds (a part is about 7 points a letter, and its padding and the arrow).
	local first, used = #parts, 0
	for index = #parts, 1, -1 do
		local take = #parts[index].name * 7 + 26
		if used + take > room and index < #parts then
			break
		end
		used += take
		first = index
	end
	local row = b.div():row():items_center():gap(2):min_w(0):grow(1):clip():justify_start()
	for index = first, #parts do
		local part = parts[index]
		local last = index == #parts
		local id = "path/" .. index
		local over = u:hovered(id)
		-- A part is a folder names are put down in, but the one that is open: it is where they are.
		local hot = part.path ~= dir and kit.dropping_on(id)
		local label = b.text(part.name == "/" and "Root" or part.name)
			:color(last and "foreground" or (hot and "foreground" or "dim"))
			:weight(last and 650 or 450)
			:no_shrink()
		local box = b.div()
			:row()
			:items_center()
			:px(6)
			:h(24)
			:rounded(5)
			:bg(hot and b.alpha("accent", 0.18) or (over and b.alpha("foreground", 0.08) or nil))
			:child(label)
		if hot then
			box:outline(1.5, "accent", -1)
		end
		box = kit.pressable(box, id, "Open " .. part.name, function()
			if part.path == dir then
				return true
			end
			return nav.open(part.path, "go")
		end)
		if part.path ~= dir then
			box = kit.droppable(box, id, part.path)
		end
		row:child(box)
		if not last then
			row:child(kit.icon("chevron-right", 12, "quiet"))
		end
	end
	return row
end

local function views(narrow)
	local row = b.div():row():items_center():gap(2):no_shrink()
	if narrow then
		local current = nil
		for _, view in VIEWS do
			if view.key == commands.current() then
				current = view
			end
		end
		current = current or VIEWS[1]
		row:child(u:icon_button("view-menu", { icon = current.icon, label = "View: " .. current.title }))
		return row
	end
	for _, view in VIEWS do
		local on = commands.current() == view.key
		local ok = offered(view.key)
		row:child(u:icon_button("view-" .. view.key, {
			icon = view.icon,
			label = ok and (view.title .. " view")
				or (
					view.key == "icons" and "Icons view needs a newer bateri: update it"
					or view.title .. " view is not available"
				),
			on = on,
			disabled = not ok,
		}))
	end
	return row
end

-- The bar, `width` points wide, for a layout.
function bar.view(width)
	local narrow = width < 640
	local row = b.div():row():items_center():gap(6):h(SIZE.bar):px(10):no_shrink():w_full()
	row:child(button("back", "assets/icons/arrow-left.svg", "Back", "back", { disabled = #S.back == 0 }))
	row:child(button("forward", "assets/icons/arrow-right.svg", "Forward", "forward", { disabled = #S.forward == 0 }))
	row:child(
		button(
			"up",
			"assets/icons/chevron-up.svg",
			"Enclosing folder",
			"up",
			{ disabled = S.here == nil or S.here.up == nil }
		)
	)
	-- The field says what it filters, and the key where there is room for it.
	local filter_w = narrow and 150 or 190
	local room = math.max(width - (narrow and 0 or 150) - 3 * 30 - filter_w - 2 * 30 - 120, 80)
	row:child(path_row(room))
	row:child(b.div():w(filter_w):no_shrink():child(u:input(FILTER, {
		label = "Filter this folder",
		hint = narrow and "Filter this folder" or ("Filter this folder " .. (commands.label("filter") or "")),
		state = S.filter,
		escape = true,
	})))
	row:child(views(narrow))
	row:child(button("side", "assets/icons/layout-sidebar-left.svg", "Places", "side", { on = S.side_on }))
	row:child(button("preview", "assets/icons/layout-sidebar-right.svg", "Preview", "preview", { on = S.preview_on }))
	return row
end

-- The menu of the four views, below its button; the reply.
function bar.views_menu()
	local entries = {}
	for _, view in VIEWS do
		entries[#entries + 1] = { key = view.command, title = view.title, enabled = offered(view.key) }
	end
	return u:menu(VIEWS_MENU, entries, { near = "view-menu" })
end

-- An action of the bar's controls: whether it was one, and its reply.
function bar.action(action)
	local from, kind = action.from, action.kind
	if from == FILTER then
		if kind == "change" then
			return act.filter(action.text)
		elseif kind == "submit" then
			return bar.leave()
		elseif kind == "escape" then
			return act.clear_filter()
		end
		return true
	elseif kind == "press" then
		-- A press on a button does what it says and leaves the keyboard with the list.
		local result = nil
		if from == "back" then
			result = nav.go_back()
		elseif from == "forward" then
			result = nav.go_forward()
		elseif from == "up" then
			result = nav.go_up()
		elseif from == "side" then
			result = act.run("side")
		elseif from == "preview" then
			result = act.run("preview")
		elseif from == "view-menu" then
			return bar.views_menu()
		elseif string.sub(from, 1, 5) == "view-" then
			result = act.run("view_" .. string.sub(from, 6))
		end
		if result ~= nil then
			S.refocus = true
			return b.merge(result, act.focus_view())
		end
	elseif from == VIEWS_MENU and kind == "menu" then
		return act.run(action.entry)
	end
	return nil
end

return bar
