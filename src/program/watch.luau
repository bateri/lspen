-- What changes in a folder: the page subscribes to the topic `changes` for the folder it shows and is told that
-- something did; it asks for the folder again. A burst of changes (a build, a copy) is one value that is told
-- late (`latest`: what has not gone yet is replaced), and the page asks again once for it.

local pencere = require("@pencere")
local fs = pencere.fs

local watch = {}

-- Feeds `sub` while the folder `params.dir` is watched. A folder that cannot be watched is shown all the same: the
-- subscription ends with the failure and the page keeps what it has.
function watch.run(params: any, sub: any)
	local dir = pencere.text.from_wire(params.dir)
	local count = 0
	local watcher = fs.watch(dir, function(changes)
		count += #changes
		sub:push({ dir = params.dir, changes = count }, { latest = true })
	end, { recursive = false })
	sub:on_end(function()
		watcher:stop()
	end)
end

return watch
