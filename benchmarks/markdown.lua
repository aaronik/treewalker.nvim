local tw = require 'treewalker'
local uv = vim.uv or vim.loop

local fixture = {} ---@type string[]
for section = 1, 1000 do
  vim.list_extend(fixture, {
    ('## Section %d'):format(section), '', 'A paragraph.', '', '### Details', '', '- A list item',
  })
end
vim.bo.filetype = 'markdown'
vim.api.nvim_buf_set_lines(0, 0, -1, false, fixture)
tw.setup({ highlight = false, jumplist = false })

---@param start integer
---@param step integer
---@param move fun(): boolean
local function navigate(start, step, move)
  for offset = 1, 250 do
    assert(move())
    assert(vim.api.nvim_win_get_cursor(0)[1] == start + step * offset)
  end
end

local first = 7 * 374 + 1
vim.api.nvim_win_set_cursor(0, { first, 0 })
assert(tw.down()) -- Warm up the parser and outline before timing the moves.
vim.api.nvim_win_set_cursor(0, { first, 0 })
local start = uv.hrtime()
navigate(first, 7, tw.down)
navigate(first + 7 * 250, -7, tw.up)
print(('7000 lines, 500 moves: %.1f ms'):format((uv.hrtime() - start) / 1e6))
