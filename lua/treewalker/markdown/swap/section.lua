local classify = require "treewalker.classify"
local lines = require "treewalker.lines"
local markdown_anchor = require "treewalker.markdown.anchor"
local nodes = require "treewalker.nodes"
local ops = require "treewalker.operations"

local M = {}

---@param anchor MarkdownAnchor
---@return boolean
local function starts_list_item(anchor)
  local ancestor = anchor.section.heading:parent()
  while ancestor and nodes.get_srow(ancestor) == anchor.start do
    if classify.is_markdown_list_item(ancestor) then return true end
    ancestor = ancestor:parent()
  end
  return false
end

---@param anchor MarkdownAnchor
---@param preceding_row integer
---@return string|nil
local function setext_separator(anchor, preceding_row)
  local heading = anchor.section.heading
  if not classify.is_markdown_setext_heading(heading) then return nil end

  local container = anchor.section.container
  if preceding_row < nodes.get_srow(container) then return nil end
  local preceding_line = lines.get_line(preceding_row)
  local col = preceding_line and preceding_line:find("%S%s*$")
  if not col then return nil end

  local node = container:descendant_for_range(preceding_row - 1, col - 1, preceding_row - 1, col)
  while node and node ~= container do
    if classify.is_markdown_paragraph(node) then
      -- A blank line must still carry any enclosing quote prefixes.
      local title = lines.get_line(anchor.start) or ""
      return (title:sub(1, nodes.get_scol(heading) - 1):gsub("%s+$", ""))
    end
    node = node:parent()
  end
end

-- Swap two markdown section anchors.
---@param current MarkdownAnchor
---@param target MarkdownAnchor
---@param direction "up" | "down"
---@return boolean, integer|nil
function M.swap_markdown_sections(current, target, direction)
  if current.level ~= target.level then return false, nil end
  if current.parent_row ~= target.parent_row then return false, nil end
  if starts_list_item(current) or starts_list_item(target) then return false, nil end

  local earlier, later = current, target
  if direction == "up" then earlier, later = target, current end
  local before_earlier = setext_separator(later, earlier.start - 1)
  -- If the ranges touch, the later section now precedes the moved earlier one.
  local adjacent = earlier.finish + 1 == later.start
  local before_later = setext_separator(earlier, adjacent and later.finish or later.start - 1)
  local later_destination = earlier.start + later.finish - earlier.finish
  local following = markdown_anchor.from_heading_row(later.finish + 1)
  local after_later = following and following.is_heading and following.section.container == earlier.section.container
    and setext_separator(following, earlier.finish)

  -- Create an extmark at the current cursor position to track it during edits
  local ns_id = vim.api.nvim_create_namespace("treewalker_swap")
  local extmark_id = vim.api.nvim_buf_set_extmark(0, ns_id, current.heading_row - 1, 0, {})

  -- Perform the swap
  local ok, _ = ops.swap_buffer_ranges(
    current.start, current.finish,
    target.start, target.finish
  )

  if not ok then
    -- Clean up the extmark
    vim.api.nvim_buf_del_extmark(0, ns_id, extmark_id)
    return false, nil
  end

  if after_later then lines.insert_lines(later.finish, { after_later }) end
  if before_later then lines.insert_lines(later_destination - 1, { before_later }) end
  if before_earlier then lines.insert_lines(earlier.start - 1, { before_earlier }) end

  -- Get the position where our cursor should be from the extmark
  local pos = vim.api.nvim_buf_get_extmark_by_id(0, ns_id, extmark_id, {})

  -- Clean up the extmark
  vim.api.nvim_buf_del_extmark(0, ns_id, extmark_id)

  if direction == "down" then
    return true, pos[1] + 1
  end

  return true, target.heading_row + (before_earlier and 1 or 0)
end

-- Swap down in markdown file: handling finding neighbor heading and calling swap_markdown_sections
function M.swap_down_markdown()
  local current = markdown_anchor.current_heading(vim.fn.line('.'))
  if not current then return end

  local target = markdown_anchor.next_swappable_sibling(current)
  if not target then return end

  local success, new_pos = M.swap_markdown_sections(current, target, "down")
  if not success then return end
  if new_pos then vim.fn.cursor(new_pos, 1) end
end

-- Swap up in markdown file: handling finding neighbor heading and calling swap_markdown_sections
function M.swap_up_markdown()
  local current = markdown_anchor.current_heading(vim.fn.line('.'))
  if not current then return end

  local target = markdown_anchor.prev_swappable_sibling(current)
  if not target then return end

  local success, new_pos = M.swap_markdown_sections(current, target, "up")
  if not success then return end
  if new_pos then vim.fn.cursor(new_pos, 1) end
end

return M
