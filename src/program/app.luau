-- lspen: the program. It runs in the terminal pane, on the machine the pane is on (this one, or a server
-- over ssh), and shows the view of src/view/ there. It knows the folders and the files; the view draws them.
--
--   lspen [DIR]      the folder to start in (the home folder where none is given)
--   lspen --version  the version, from version.luau (which `make release-prepare` sets)
--
-- This file is the entry and nothing more: it reads the command line and serves the calls (calls.luau) and the
-- topic of what changed in the folder (watch.luau). The sentences of both are docs/calls.md.

local pencere = require("@pencere")
local calls = require("calls")
local version = require("version")

local read = pencere.args.parse({
	usage = "lspen [DIR]\nlspen --version",
	help = "A file browser in the pane: the folders and files of this machine.",
	options = { version = { help = "Say the version of lspen." } },
})
if read.options.version then
	pencere.io.write("lspen " .. version .. "\n")
	pencere.exit(0)
end
local app = calls.new({ start = read.positionals[1] })

local outcome = pencere.serve({
	-- What a terminal writes above the view, and the icon it draws beside it (tools/icon.mjs draws them).
	title = "lspen",
	icons = {
		{ file = "assets/icon-32-dark.png", theme = "dark" },
		{ file = "assets/icon-64-dark.png", theme = "dark" },
		{ file = "assets/icon-32-light.png", theme = "light" },
		{ file = "assets/icon-64-light.png", theme = "light" },
	},
	calls = app.calls,
	topics = app.topics,
	fallback = function()
		pencere.io.write("lspen: this terminal shows no views.\n")
	end,
})

-- After the view: ⌃C ends the app with the status a shell gives it.
pencere.exit(outcome.status)
