-- Keep the cursor off markdown rows that are not drawn (code block borders,
-- setext underlines), where it would disappear. Standalone port of
-- cursor.skip_hidden from the ~/render-markdown.nvim fork.
local M = {}

local group = vim.api.nvim_create_augroup("md_skip_hidden", { clear = true })
local last_rows = {} -- by window

local function hides_row(namespace, buf, row)
    local ns = vim.api.nvim_get_namespaces()[namespace]
    if not ns then
        return false
    end
    local marks = vim.api.nvim_buf_get_extmarks(buf, ns, { row, 0 }, { row, -1 }, { details = true, overlap = true })
    for _, mark in ipairs(marks) do
        -- a mark over several rows ends at column 0 of the row after its text
        if mark[4].conceal_lines and (mark[2] == row or mark[4].end_row > row) then
            return true
        end
    end
    return false
end

-- The row to land on if any of row is drawn; the first row of a closed fold,
-- like j and k do.
local function landing_row(buf, win, row)
    local fold = vim.fn.foldclosed(row + 1)
    if fold ~= -1 then
        return fold - 1
    end
    local height = vim.api.nvim_win_text_height(win, { start_row = row, end_row = row })
    if height.all - height.fill > 0 then
        return row
    end
    -- a mermaid fence is drawn again once the cursor is in it, except for the
    -- borders that render-markdown hides as well
    if hides_row("render-markdown-mermaid.nvim", buf, row) and not hides_row("render-markdown.nvim", buf, row) then
        return row
    end
    return nil
end

local function find(buf, win, row, step)
    local rows = vim.api.nvim_buf_line_count(buf)
    row = row + step
    while row >= 0 and row < rows do
        local target = landing_row(buf, win, row)
        if target then
            return target
        end
        row = row + step
    end
    return nil
end

-- Keep the preferred column, same as a vertical motion would.
local function move(win, row)
    local want = vim.fn.winsaveview().curswant
    local vcol = math.min(want + 1, vim.v.maxcol)
    local col = math.max(vim.fn.virtcol2col(win, row + 1, vcol) - 1, 0)
    vim.fn.winrestview({ lnum = row + 1, col = col, curswant = want })
end

-- Move on in the direction the cursor was going, or back at the buffer edges.
local function update(buf)
    local win = vim.api.nvim_get_current_win()
    local row = vim.api.nvim_win_get_cursor(win)[1] - 1
    if not landing_row(buf, win, row) then
        local step = row < (last_rows[win] or row) and -1 or 1
        local target = find(buf, win, row, step) or find(buf, win, row, -step)
        if target then
            move(win, target)
            row = target
        end
    end
    last_rows[win] = row
end

function M.attach(buf)
    vim.api.nvim_clear_autocmds({ group = group, buffer = buf })
    vim.api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buffer = buf,
        callback = function() update(buf) end,
    })
end

return M
