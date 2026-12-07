--- @since 26.9.1
-- Read only the visible byte range; no shell interpolation or full-file dump.
local M = {}

function M:peek(job)
    local width = job.area.w
    local cols = width >= 78 and 16 or width >= 46 and 8 or width >= 30 and 4 or 1
    local rows = math.max(1, job.area.h)
    local last = math.max(0, math.ceil(job.file.cha.len / cols) - rows)
    local skip = math.min(math.max(0, job.skip), last)
    if skip < job.skip then
        return ya.emit("peek", { skip, only_if = job.file.url, upper_bound = true })
    end
    local output, err = Command("xxd"):arg {
        "-g", "1", "-c", tostring(cols), "-s", tostring(skip * cols),
        "-l", tostring(rows * cols), tostring(job.file.url),
    }:output()
    if not output or not output.status.success then
        ya.notify {
            title = "xxd preview",
            content = output and output.stderr or tostring(err),
            level = "error", timeout = 5,
        }
        return require("code"):peek(job)
    end
    ya.preview_widget(job, ui.Text.parse(output.stdout):area(job.area))
end

function M:seek(job)
    local hovered = cx.active.current.hovered
    if hovered and hovered.url == job.file.url then
        ya.emit("peek", {
            math.max(0, cx.active.preview.skip + job.units),
            only_if = job.file.url,
        })
    end
end

return M
