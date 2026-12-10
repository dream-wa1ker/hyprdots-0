-- Run with a temporary XDG_CONFIG_HOME containing a fixture flavor.
local config = assert(os.getenv("XDG_CONFIG_HOME"))
local root = arg[1] or "/home/rev/.config/yazi"
local applied, search, callback
package.preload.yatline = function() return { setup = function(_, value) applied = value end } end
package.preload.fr = function() return { setup = function(_, value) search = value end } end
ps = { sub = function(event, fn) assert(event == "theme"); callback = fn end }
ya = { render = function() end }
local theme = assert(loadfile(root .. "/plugins/noctalia-theme.yazi/main.lua"))()
local path = config .. "/yazi/flavors/noctalia.yazi/flavor.toml"
local function write(primary)
    local file = assert(io.open(path, "w"))
    file:write(([[
[mgr]
cwd = { fg = "#dddddd" }
[mode]
normal_main = { bg = "%s", fg = "#111111" }
normal_alt = { bg = "#222222", fg = "#aaaaaa" }
select_main = { bg = "#bbbbbb" }
unset_main = { bg = "#cccccc" }
[status]
progress_normal = { bg = "#000000" }
progress_error = { fg = "#ff0000" }
]]):format(primary)); file:close()
end
write("#123456"); theme.setup()
assert(applied.style_a.bg == "#123456" and search.fzf:find("#123456", 1, true))
write("#abcdef"); callback()
assert(applied.style_a.bg == "#abcdef" and search.fzf:find("#abcdef", 1, true))
local previous = applied
local file = assert(io.open(path, "w")); file:write("incomplete write"); file:close(); callback()
assert(applied == previous, "incomplete generation must retain the valid palette")
print("PASS: Yatline/search palette changes on native theme events; incomplete writes retain previous colors")
