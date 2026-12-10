--- @since 26.9.1
-- Async dashboard bridge. Shell commands are never constructed from paths.
local snapshot = ya.sync(function()
    return tostring(cx.active.current.cwd)
end)

local function helper()
    local config = os.getenv("YAZI_CONFIG_HOME")
    if not config or config == "" then
        config = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/yazi"
    end
    return config .. "/plugins/home.yazi/dashboard.py"
end

local function notify(message)
    ya.notify { title = "Home dashboard", content = tostring(message), level = "error", timeout = 8 }
end

return {
    setup = function(st, opts)
        opts = opts or {}
        -- Respect explicit directory/file arguments, even when they equal the cwd.
        st.startup = opts.startup ~= false and #rt.args.entries == 0
        st.started = false
        ps.sub("cd", function(body)
            local tab = cx.tabs[body.tab]
            local cwd = tostring((tab or cx.active).current.cwd)
            ya.emit("plugin", { "home", "record", cwd })
            if st.startup and not st.started then
                st.started = true
                ya.emit("plugin", { "home" })
            end
        end)
    end,
    entry = function(_, job)
        local action = job.args[1]
        if action == "record" then
            local output, err = Command("python3"):arg { helper(), "--record", job.args[2] or snapshot() }:output()
            if not output or not output.status.success then
                notify(output and output.stderr or err)
            end
            return
        end
        local cwd = snapshot()
        local permit = ui.hide()
        local child, err = Command("python3")
            :arg { helper(), "--cwd", cwd }
            :stdin(Command.INHERIT):stdout(Command.INHERIT):stderr(Command.PIPED):spawn()
        if not child then
            permit:drop()
            return notify(err)
        end
        local output, wait_err = child:wait_with_output()
        permit:drop()
        if not output or not output.status.success then
            return notify(output and output.stderr or wait_err)
        end
        if output.stderr == "__YAZI_HOME_QUIT__" then
            ya.emit("quit", {})
        elseif output.stderr ~= "" then
            ya.emit("cd", { output.stderr })
        end
    end,
}
