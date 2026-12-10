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

-- Refresh plugin colors on startup and native theme changes.
require("noctalia-theme"):setup()
