-- Rounded pane borders; colors follow the active Noctalia flavor.
require("full-border"):setup {
    set = "rounded",
}

-- Yatline: Noctalia palette and rounded section separators.
require("yatline"):setup {
    section_separator = { open = "", close = "" },
    part_separator = { open = "│", close = "│" },
    inverse_separator = { open = "", close = "" },
    padding = { inner = 1, outer = 1 },
    style_a = {
        fg = "#003543",
        bg = "#87d1eb",
        bg_mode = { normal = "#87d1eb", select = "#b3cad4", un_set = "#c2c3eb" },
    },
    style_b = { bg = "#40484b", fg = "#dee3e6" },
    style_c = { bg = "#0f1416", fg = "#b3cad4" },
    permissions_t_fg = "#b3cad4",
    permissions_r_fg = "#87d1eb",
    permissions_w_fg = "#c2c3eb",
    permissions_x_fg = "#ffb4ab",
    permissions_s_fg = "#40484b",
    selected = { icon = "󰻭", fg = "#c2c3eb" },
    copied = { icon = "", fg = "#87d1eb" },
    cut = { icon = "", fg = "#ffb4ab" },
    files = { icon = "", fg = "#87d1eb" },
    filtereds = { icon = "", fg = "#c2c3eb" },
    total = { icon = "󰮍", fg = "#b3cad4" },
    success = { icon = "", fg = "#87d1eb" },
    failed = { icon = "", fg = "#ffb4ab" },
    tab_width = 16,
    header_line = {
        left = {
            section_a = { { type = "line", name = "tabs" } },
            section_c = { { type = "string", name = "tab_path", params = { true, 36, 14 } } },
        },
        right = {},
    },
    status_line = {
        left = {
            section_a = { { type = "string", name = "tab_mode" } },
            section_b = { { type = "string", name = "hovered_size" } },
            section_c = {
                { type = "string", name = "hovered_name", params = { true, 24, 9 } },
                { type = "coloreds", name = "count" },
            },
        },
        right = {
            section_a = { { type = "string", name = "cursor_position" } },
            section_b = { { type = "string", name = "cursor_percentage" } },
            section_c = { { type = "coloreds", name = "permissions" } },
        },
    },
}

-- Git status indicators in the file list.
require("git"):setup { order = 1500 }

-- Personal start page, bookmarks, and local directory history.
require("home"):setup { startup = true }

-- Content search with colors matching Noctalia.
require("fr"):setup {
    fzf = "--border=rounded --color=fg:#dee3e6,bg:#0f1416,hl:#87d1eb,fg+:#dee3e6,bg+:#40484b,hl+:#c2c3eb,prompt:#87d1eb,pointer:#c2c3eb,marker:#c2c3eb,border:#87d1eb",
}
