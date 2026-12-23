-- Every translation has each of Text.lua's lines with the same placeholders, and names Shortest Path Forever's
-- setting as that addon does in the same language.
local LOCALES = { "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
local SHORTEST_PATH = os.getenv("SHORTEST_PATH_FOREVER") or "../shortest-path-forever"

local client
function GetLocale() -- luacheck: ignore
	return client
end

local failures = 0
local function check(holds, message, ...)
	if not holds then
		failures = failures + 1
		print(message:format(...))
	end
end

local function load(path, ns)
	assert(loadfile(path))("UnchartedForever", ns)
	return ns
end

local function placeholders(text)
	local found = {}
	for placeholder in text:gsub("%%%%", ""):gmatch("%%[%d.$]*%a?") do
		found[#found + 1] = placeholder
	end
	return table.concat(found, " ")
end

local file = assert(io.open("UnchartedForever.toc"))
local manifest = file:read("*a"):gsub("\r", "")
file:close()
local textLoads = assert(manifest:find("\nText.lua\n", 1, true))

local english = load("Text.lua", {}).Text
for _, locale in ipairs(LOCALES) do
	local path = "Locales/" .. locale .. ".lua"
	client = "enUS"
	check(next(load(path, { Text = {} }).Text) == nil, "%s changes the text of an English client", path)

	client = locale
	local translated = load(path, { Text = {} }).Text
	for key, line in pairs(english) do
		local translation = translated[key]
		if key == "addon" then
			check(not translation, "%s translates the addon's name", path)
		elseif not translation then
			check(false, "%s lacks %s", path, key)
		else
			local expected, got = placeholders(line), placeholders(translation)
			check(got == expected, "%s: %s has placeholders %q, not %q", path, key, got, expected)
		end
	end
	for key in pairs(translated) do
		check(english[key], "%s has %s, which Text.lua lacks", path, key)
	end

	local label = load(SHORTEST_PATH .. "/" .. path, { L = {} }).L["Enable journeys"]
	check(label, "Shortest Path Forever has no %s label for its journeys setting", locale)
	check(
		not label or (translated.journeysOff or ""):find(label, 1, true),
		"%s: journeysOff doesn't name the setting %q",
		path,
		label
	)

	local loads = manifest:find("\nLocales\\" .. locale .. ".lua\n", 1, true)
	check(loads and loads > textLoads, "the manifest doesn't load %s after Text.lua", path)
	check(manifest:find("\n## Notes%-" .. locale .. ": %S"), "the manifest has no description in %s", locale)
end
os.exit(failures == 0 and 0 or 1)
