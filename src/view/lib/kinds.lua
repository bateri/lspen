-- Files as the page shows them: an icon by kind in one of the terminal's colours, the words of the kind, and what
-- git says of a name in a letter and a colour. The icons are src/assets/icons (Tabler's, MIT).

local kinds = {}

-- An icon of src/assets/icons and the role it is drawn in.
local function kind(icon, color)
	return { icon = icon, color = color }
end

local BY_NAME = {
	dockerfile = kind("brand-docker", "info"),
	containerfile = kind("brand-docker", "info"),
	["docker-compose.yml"] = kind("brand-docker", "info"),
	["docker-compose.yaml"] = kind("brand-docker", "info"),
	["compose.yaml"] = kind("brand-docker", "info"),
	["compose.yml"] = kind("brand-docker", "info"),
	[".gitignore"] = kind("brand-git", "error"),
	[".gitattributes"] = kind("brand-git", "error"),
	[".gitmodules"] = kind("brand-git", "error"),
	["package.json"] = kind("brand-npm", "error"),
	["package-lock.json"] = kind("lock", "dim"),
	["cargo.lock"] = kind("lock", "dim"),
	["yarn.lock"] = kind("lock", "dim"),
	["pnpm-lock.yaml"] = kind("lock", "dim"),
	["poetry.lock"] = kind("lock", "dim"),
	license = kind("license", "warning"),
	["license.md"] = kind("license", "warning"),
	["license.txt"] = kind("license", "warning"),
	copying = kind("license", "warning"),
	makefile = kind("file-settings", "warning"),
	gnumakefile = kind("file-settings", "warning"),
	[".editorconfig"] = kind("file-settings", "dim"),
	[".env"] = kind("file-settings", "warning"),
}

local BY_EXTENSION = {
	ts = kind("brand-typescript", "info"),
	mts = kind("brand-typescript", "info"),
	cts = kind("brand-typescript", "info"),
	tsx = kind("brand-react", "info"),
	jsx = kind("brand-react", "warning"),
	js = kind("brand-javascript", "warning"),
	mjs = kind("brand-javascript", "warning"),
	cjs = kind("brand-javascript", "warning"),
	json = kind("json", "warning"),
	jsonc = kind("json", "warning"),
	json5 = kind("json", "warning"),
	md = kind("markdown", "accent"),
	mdx = kind("markdown", "accent"),
	markdown = kind("markdown", "accent"),
	py = kind("brand-python", "warning"),
	pyi = kind("brand-python", "warning"),
	rs = kind("brand-rust", "error"),
	go = kind("brand-golang", "info"),
	html = kind("brand-html5", "error"),
	htm = kind("brand-html5", "error"),
	css = kind("brand-css3", "accent"),
	scss = kind("brand-sass", "error"),
	sass = kind("brand-sass", "error"),
	less = kind("brand-css3", "accent"),
	vue = kind("brand-vue", "success"),
	svelte = kind("brand-svelte", "error"),
	swift = kind("brand-swift", "error"),
	kt = kind("brand-kotlin", "accent"),
	kts = kind("brand-kotlin", "accent"),
	java = kind("coffee", "error"),
	c = kind("letter-c", "info"),
	h = kind("letter-c", "accent"),
	cc = kind("brand-cpp", "info"),
	cpp = kind("brand-cpp", "info"),
	cxx = kind("brand-cpp", "info"),
	hpp = kind("brand-cpp", "accent"),
	hh = kind("brand-cpp", "accent"),
	cs = kind("brand-c-sharp", "accent"),
	php = kind("brand-php", "accent"),
	rb = kind("diamond", "error"),
	graphql = kind("brand-graphql", "error"),
	gql = kind("brand-graphql", "error"),
	sh = kind("terminal-2", "success"),
	bash = kind("terminal-2", "success"),
	zsh = kind("terminal-2", "success"),
	fish = kind("terminal-2", "success"),
	lua = kind("file-code", "info"),
	luau = kind("file-code", "info"),
	sql = kind("database", "warning"),
	toml = kind("toml", "dim"),
	yml = kind("file-settings", "error"),
	yaml = kind("file-settings", "error"),
	ini = kind("file-settings", "dim"),
	conf = kind("file-settings", "dim"),
	cfg = kind("file-settings", "dim"),
	properties = kind("file-settings", "dim"),
	env = kind("file-settings", "warning"),
	lock = kind("lock", "dim"),
	csv = kind("table", "success"),
	tsv = kind("table", "success"),
	diff = kind("file-diff", "warning"),
	patch = kind("file-diff", "warning"),
	txt = kind("file-text", "dim"),
	log = kind("file-text", "dim"),
	png = kind("photo", "accent"),
	jpg = kind("photo", "accent"),
	jpeg = kind("photo", "accent"),
	gif = kind("photo", "accent"),
	webp = kind("photo", "accent"),
	ico = kind("photo", "accent"),
	svg = kind("photo", "warning"),
	pdf = kind("file-type-pdf", "error"),
	zip = kind("file-zip", "dim"),
	gz = kind("file-zip", "dim"),
	tar = kind("file-zip", "dim"),
	wasm = kind("binary", "accent"),
	xml = kind("file-code", "warning"),
	zig = kind("file-code", "warning"),
	ex = kind("file-code", "accent"),
	exs = kind("file-code", "accent"),
	hs = kind("file-code", "accent"),
	mk = kind("file-settings", "warning"),
	proto = kind("braces", "info"),
}

local FILE = kind("file", "dim")
local FOLDER = kind("folder", "accent")

-- The words of a kind, by extension (the others say their extension in capitals, "RS file").
local WORDS = {
	ts = "TypeScript",
	tsx = "TSX",
	js = "JavaScript",
	jsx = "JSX",
	json = "JSON",
	md = "Markdown",
	markdown = "Markdown",
	py = "Python",
	rs = "Rust",
	go = "Go",
	html = "HTML",
	css = "CSS",
	scss = "SCSS",
	yml = "YAML",
	yaml = "YAML",
	toml = "TOML",
	lua = "Lua",
	luau = "Luau",
	sh = "Shell script",
	sql = "SQL",
	txt = "Plain text",
	log = "Log",
	png = "PNG image",
	jpg = "JPEG image",
	jpeg = "JPEG image",
	gif = "GIF image",
	webp = "WebP image",
	svg = "SVG image",
	pdf = "PDF document",
	zip = "ZIP archive",
	gz = "Gzip archive",
	tar = "Tar archive",
	wasm = "WebAssembly",
	csv = "CSV",
	lock = "Lock file",
	c = "C source",
	h = "C header",
	cpp = "C++ source",
	java = "Java",
	swift = "Swift",
}

-- The extension of a name, in lower case ("" where there is none).
local function extension(name)
	local ext = string.match(name, "^.+%.([^.]+)$")
	return ext ~= nil and string.lower(ext) or ""
end
kinds.extension = extension

-- The kind of an entry: { icon =, color = }.
function kinds.of(entry)
	if entry.dir then
		return FOLDER
	end
	local name = string.lower(entry.name)
	return BY_NAME[name]
		or (string.sub(name, 1, 4) == ".env" and BY_NAME[".env"])
		or (string.sub(name, 1, 10) == "dockerfile" and BY_NAME.dockerfile)
		or BY_EXTENSION[extension(name)]
		or FILE
end

-- The words of the Kind column: "Folder", "Markdown", "PNG image", "RS file".
function kinds.words(entry)
	if entry.dir then
		return entry.link and "Alias" or "Folder"
	end
	local ext = extension(entry.name)
	if WORDS[ext] ~= nil then
		return WORDS[ext]
	elseif ext ~= "" then
		return string.upper(ext) .. " file"
	end
	return "Document"
end

-- What git says of a name, in a letter and the colour it is said in.
kinds.GIT_COLOR = { M = "warning", R = "warning", A = "success", U = "success", D = "error", C = "error" }

return kinds
