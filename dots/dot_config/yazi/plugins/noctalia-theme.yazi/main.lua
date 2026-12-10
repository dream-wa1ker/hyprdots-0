-- Apply the generated Noctalia flavor to Yatline and content search.
-- Reads on startup/theme events only; no polling or subprocesses.
local M = {}
function M.refresh()
    local config = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
    local file = io.open(config .. "/yazi/flavors/noctalia.yazi/flavor.toml", "r")
    if not file then return end
    local text = file:read("*a"); file:close()
    -- Read the fixed inline style format emitted by Noctalia's Yazi template.
    local function color(name, field)
        local style = text:match("\n%s*" .. name .. "%s*=%s*({[^\n]+})")
        return style and style:match(field .. '%s*=%s*"(#[%da-fA-F]+)"')
    end
    local p = {
        primary = color("normal_main", "bg"), on_primary = color("normal_main", "fg"),
        secondary = color("select_main", "bg"), tertiary = color("unset_main", "bg"),
        surface = color("progress_normal", "bg"), panel = color("normal_alt", "bg"),
        text = color("cwd", "fg"), muted = color("normal_alt", "fg"), error = color("progress_error", "fg"),
    }
    for _, role in ipairs({"primary", "on_primary", "secondary", "tertiary", "surface", "panel", "text", "muted", "error"}) do
        if not p[role] or not p[role]:match("^#%x%x%x%x%x%x$") then return end
    end
    require("yatline"):setup {
        style_a = { fg = p.on_primary, bg = p.primary,
            bg_mode = { normal = p.primary, select = p.secondary, un_set = p.tertiary } },
        style_b = { bg = p.panel, fg = p.text }, style_c = { bg = p.surface, fg = p.secondary },
        permissions_t_fg = p.secondary, permissions_r_fg = p.primary,
        permissions_w_fg = p.tertiary, permissions_x_fg = p.error, permissions_s_fg = p.muted,
        selected = { icon = "󰻭", fg = p.tertiary }, copied = { icon = "", fg = p.primary },
        cut = { icon = "", fg = p.error }, files = { icon = "", fg = p.primary },
        filtereds = { icon = "", fg = p.tertiary }, total = { icon = "󰮍", fg = p.secondary },
        success = { icon = "", fg = p.primary }, failed = { icon = "", fg = p.error },
    }
    require("fr"):setup { fzf = ("--border=rounded --color=fg:%s,bg:%s,hl:%s,fg+:%s,bg+:%s,hl+:%s,prompt:%s,pointer:%s,marker:%s,border:%s")
        :format(p.text, p.surface, p.primary, p.text, p.panel, p.tertiary, p.primary, p.tertiary, p.tertiary, p.primary) }
end
function M.setup()
    M.refresh()
    ps.sub("theme", function() M.refresh(); ya.render() end)
end
return M
