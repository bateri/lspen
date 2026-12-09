-- The preview of the name the cursor is on: what it is (its size, when it changed), and the file itself, in the
-- way its kind has: text and code in an editor that cannot be written in and is coloured by the kit's language of
-- the file, Markdown as it reads, a picture whole, and a PDF a page at a time. The program reads the file
-- (`preview`) and gives the view the picture and the PDF (`files.attach`); the page draws what it is told.

local Syntax = require("@pencere/syntax")
local languages = require("@pencere/languages")
local markdown = require("@pencere/markdown")
local kit = require("../lib/kit")
local kinds = require("../lib/kinds")
local format = require("../lib/format")
local nav = require("./nav")
local commands = require("./commands")

local b, u, S, act = kit.b, kit.u, kit.S, kit.act

local preview = {}

-- What the preview is of now: the name it was asked for, the call that is going, what the program told, and what
-- the page made of the text (the editor, its language's colouring, the Markdown document).
local P = {
	path = nil,
	call = nil,
	told = nil,
	failure = nil,
	page = 1,
	serial = 0,
	editor = nil,
	syntax = nil,
	loaded = false,
}

local document = markdown.document()
local OPTIONS = {
	id = "markdown",
	headings = { 21, 18, 16, 14.5, 13.5, 13 },
	colors = { link = "info", code = "raised1", head = "raised1" },
	link = function(href)
		if string.match(href, "^https?://") then
			return { link = href }
		end
		return nil
	end,
}

-- The colouring asks of the editor go first in a reply.
kit.asking(function()
	local syntax = P.syntax
	if syntax ~= nil then
		local asks = syntax:asks()
		if #asks > 0 then
			return { editor = { [P.editor] = asks } }
		end
	end
	return nil
end)

local function clear()
	if P.call ~= nil then
		b.cancel(P.call)
		P.call = nil
	end
	P.path, P.told, P.failure, P.page, P.editor, P.syntax, P.loaded = nil, nil, nil, 1, nil, nil, false
end

-- The language of a file made of text, or nil (plain).
local function language_of(name, text)
	local first = string.match(text, "^[^\n]*")
	local ok, found = pcall(languages.detect, name, first)
	if ok and found ~= nil then
		local loaded_ok, language = pcall(languages.load, found)
		if loaded_ok then
			return language
		end
	end
	return nil
end

-- The preview is asked for the name the cursor is on (or for none): a folder is told at once, a file by the program.
function preview.follow()
	local item = nav.cursor_entry()
	local path = item ~= nil and S.preview_on and item.path or nil
	if path == P.path then
		return nil
	end
	clear()
	P.path = path
	if item == nil or path == nil then
		return nil
	end
	if item.dir then
		P.told = {
			kind = "dir",
			path = path,
			name = item.name,
			size = item.size,
			modified = item.modified,
		}
		return true
	end
	P.call = kit.call("preview", { path = path }, function(told, err)
		P.call = nil
		if P.path ~= path then
			return true
		end
		if err ~= nil then
			P.failure = kit.said(err)
			return true
		end
		P.told = told
		if told.kind == "text" then
			P.serial += 1
			P.editor = "preview" .. P.serial
			local language = language_of(told.name, told.text)
			P.language = language
			if language ~= nil and language.syntax ~= nil then
				P.syntax = Syntax.new(language.syntax, P.editor, { step = 4096, margin = 60 })
			end
		elseif told.kind == "markdown" then
			document:set(told.text)
		end
		return true
	end)
	return true
end

-- The folder or the preview was closed: the program lets go of the picture it gave the view.
function preview.hide()
	local had = P.path ~= nil
	clear()
	if had then
		kit.call("unpreview", {}, nil)
	end
end

-- Whether the PDF shown has a page `by` pages from the one it is on.
commands.pdf_page = function(by)
	local told = P.told
	return told ~= nil and told.kind == "pdf" and P.page + by >= 1 and P.page + by <= told.pdf.pages
end

function preview.page(by)
	if commands.pdf_page(by) then
		P.page += by
	end
	return true
end

local function meta(told)
	local parts = {}
	if told.kind ~= "dir" and told.size ~= nil then
		parts[#parts + 1] = format.size(told.size)
	end
	if told.kind == "pdf" then
		parts[#parts + 1] = told.pdf.pages == 1 and "1 page" or string.format("%d pages", told.pdf.pages)
	elseif told.kind == "image" then
		parts[#parts + 1] = string.format("%d \u{00D7} %d", told.image.width, told.image.height)
	end
	if told.modified ~= nil then
		local seconds, offset = kit.wall()
		parts[#parts + 1] = "Modified " .. format.when(told.modified, seconds, offset)
	end
	if told.mode ~= nil then
		parts[#parts + 1] = told.mode .. " " .. (told.owner or "")
	end
	return table.concat(parts, "  \u{00B7}  ")
end

local function head(told)
	local kind = kinds.of({ name = told.name, dir = told.kind == "dir" })
	local box = b.div():col():gap(4):px(14):pt(12):pb(10):no_shrink()
	local line = b.div():row():items_center():gap(8):min_w(0)
	line:child(kit.icon(kind.icon, 18, kind.color))
	line:child(b.text(told.name):weight(650):truncate():min_w(0):grow(1))
	box:child(line)
	box:child(b.text(meta(told)):color("dim"):text_size(12):truncate())
	return box
end

local function words(text, more)
	local box = b.div():grow(1):col():items_center():justify_center():gap(6):p(16)
	box:child(b.text(text):color("dim"):align("center"))
	if more ~= nil then
		box:child(b.text(more):color("quiet"):text_size(12):align("center"))
	end
	return box
end

local function body(told)
	local kind = told.kind
	if kind == "text" then
		local options = table.clone(P.language ~= nil and P.language.config or {})
		options.read_only = true
		local box = b.div():col():grow(1):min_h(0)
		box:child(b.editor(P.editor, options):grow(1):min_h(0):label(told.name))
		if told.truncated then
			box:child(
				b.div()
					:px(14)
					:py(6)
					:no_shrink()
					:child(b.text("Only the start of the file is shown"):color("quiet"):text_size(12))
			)
		end
		return box
	elseif kind == "markdown" then
		return b.div()
			:id("preview-markdown")
			:grow(1)
			:min_h(0)
			:family("system")
			:text_size(13.5)
			:px(14)
			:pt(4)
			:child(document:list("preview-md", OPTIONS):size_full())
	elseif kind == "image" then
		return b.div()
			:id("preview-image")
			:grow(1)
			:min_h(0)
			:p(12)
			:child(b.image(told.image.name):size_full():fit("contain"):role("image"):label(told.name))
	elseif kind == "pdf" then
		local box = b.div():col():grow(1):min_h(0)
		box:child(
			b.div():id("preview-pdf"):grow(1):min_h(0):p(12):child(
				b.image(told.pdf.name)
					:page(P.page)
					:size_full()
					:fit("contain")
					:role("image")
					:label(told.name .. ", page " .. P.page)
			)
		)
		local nav_row = b.div():row():items_center():justify_center():gap(10):h(36):no_shrink()
		nav_row:child(u:icon_button("pdf-previous", {
			icon = "assets/icons/arrow-left.svg",
			label = "Previous page",
			keys = commands.first("pdf_previous"),
			disabled = not commands.pdf_page(-1),
		}))
		nav_row:child(b.text(string.format("Page %d of %d", P.page, told.pdf.pages)):color("dim"):text_size(12))
		nav_row:child(u:icon_button("pdf-next", {
			icon = "assets/icons/arrow-right.svg",
			label = "Next page",
			keys = commands.first("pdf_next"),
			disabled = not commands.pdf_page(1),
		}))
		box:child(nav_row)
		return box
	elseif kind == "dir" then
		return words("Folder", "Open it to see what is in it")
	elseif kind == "binary" then
		return words("No preview", "This file is not text")
	end
	return words("No preview")
end

-- The preview, `width` points wide.
function preview.view(width)
	-- One plain surface, as the side is: the page's rule stands between it and the view, the head's rule under the
	-- name, and the file on the same ground (no box of its own, and no box in a box).
	local box = b.div():id("preview-pane"):col():w(width):no_shrink():min_h(0):h_full()
	if P.failure ~= nil then
		return box:child(words("No preview", P.failure))
	elseif P.told == nil then
		if P.path ~= nil then
			return box:child(b.div():grow(1):col():items_center():justify_center():child(u:spinner(20)))
		end
		return box:child(words("Nothing chosen"))
	end
	box:child(head(P.told))
	box:child(b.div():h(1):w_full():no_shrink():bg("border"))
	box:child(body(P.told))
	return box
end

-- An event of the page, before the rest of the page has it: the editor that was made is given its text, and the
-- language's colouring is told what it asks (what is in view, what changed).
function preview.event(event)
	if P.syntax ~= nil then
		P.syntax:handle(event)
	end
	if
		event.type == "editor_ready"
		and P.editor ~= nil
		and event.editor == P.editor
		and not P.loaded
		and P.told ~= nil
	then
		P.loaded = true
		kit.gather({ editor = { [P.editor] = { { load = P.told.text } } } })
		return true
	end
	return nil
end

-- A press on a link of the Markdown shown.
function preview.handle(event)
	if P.told ~= nil and P.told.kind == "markdown" then
		return markdown.handle(event)
	end
	return nil
end

-- The page was laid out: the blocks of the Markdown made are as tall as the layout says.
function preview.settle()
	if P.told ~= nil and P.told.kind == "markdown" then
		return document:settle()
	end
	return false
end

-- An action of the preview's buttons.
function preview.action(action)
	if action.kind == "press" and action.from == "pdf-next" then
		return b.merge(preview.page(1), act.focus_view())
	elseif action.kind == "press" and action.from == "pdf-previous" then
		return b.merge(preview.page(-1), act.focus_view())
	end
	return nil
end

return preview
