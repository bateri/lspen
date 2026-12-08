-- Words for what the program tells: a size, a time, a count.

local format = {}

local UNITS = { "B", "KB", "MB", "GB", "TB" }

-- A size in bytes, as people read it: 214 B, 1.1 KB, 88 KB, 1.2 MB.
function format.size(bytes)
	if bytes == nil then
		return ""
	end
	local value, unit = bytes, 1
	while value >= 1000 and unit < #UNITS do
		value = value / 1000
		unit += 1
	end
	if unit == 1 then
		return string.format("%d B", value)
	elseif value < 10 then
		return string.format("%.1f %s", value, UNITS[unit])
	end
	return string.format("%d %s", math.floor(value + 0.5), UNITS[unit])
end

-- The date of a day number (days since 1970-01-01): year, month, day (the civil calendar's, proleptic).
local function civil(days)
	days += 719468
	local era = (days >= 0 and days or days - 146096) // 146097
	local doe = days - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local year = yoe + era * 400
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local day = doy - (153 * mp + 2) // 5 + 1
	local month = mp < 10 and mp + 3 or mp - 9
	return month <= 2 and year + 1 or year, month, day
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

-- When a file changed, as a person says it: "2 min ago", "Today 09:12", "Yesterday", "Nov 30", "Nov 30, 2025".
-- `seconds` is the time now (Unix time) and `offset` how far the person's time is ahead of UTC (`kit.wall`).
function format.when(modified, seconds, offset)
	if modified == nil or seconds == nil then
		return ""
	end
	local now = seconds + offset
	local then_ = modified + offset
	local ago = now - then_
	if ago < 0 then
		ago = 0
	end
	if ago < 60 then
		return "Just now"
	elseif ago < 3600 then
		return string.format("%d min ago", ago // 60)
	end
	local today, day = now // 86400, then_ // 86400
	local clock = string.format("%02d:%02d", then_ % 86400 // 3600, then_ % 3600 // 60)
	if day == today then
		return "Today " .. clock
	elseif day == today - 1 then
		return "Yesterday"
	end
	local year, month, number = civil(day)
	local this_year = civil(today)
	if year == this_year then
		return string.format("%s %d", MONTHS[month], number)
	end
	return string.format("%s %d, %d", MONTHS[month], number, year)
end

-- "1 item", "14 items".
function format.items(count)
	return count == 1 and "1 item" or string.format("%d items", count)
end

return format
