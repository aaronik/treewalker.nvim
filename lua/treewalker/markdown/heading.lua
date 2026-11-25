-- Markdown heading/section/relationship API for Treewalker.nvim
-- Uses Treesitter AST exclusively

local classify = require "treewalker.classify"
local nodes = require "treewalker.nodes"

local M = {}

---@class MarkdownSection
---@field heading TSNode
---@field row integer
---@field finish integer
---@field level integer
---@field parent MarkdownSection?
---@field container TSNode

---@type { root: TSNode, sections: MarkdownSection[] }?
local outline

vim.api.nvim_create_autocmd("BufLeave", {
  group = vim.api.nvim_create_augroup("TreewalkerMarkdownOutline", { clear = true }),
  callback = function() outline = nil end,
})

------------------------------------------------------------
-- Shared AST utilities
------------------------------------------------------------

---@param container TSNode
---@return integer
local function last_content_row(container)
  local _, _, row, col = container:range()
  if col == 0 then return row end

  -- An inner block can end after consuming only the outer block's prefix on the next row.
  local tail = container:descendant_for_range(row, col - 1, row, col)
  if tail and classify.is_markdown_block_continuation(tail) then return row end
  return row + 1
end

-- Heading info extraction using Treesitter AST
--- Extract heading info using treesitter.
--- Get section heading row and node from a section without assuming the parser
--- wraps Setext headings in sections (some versions leave them inside the previous section).
---@param root TSNode
---@return MarkdownSection[]
function M.sections(root)
  -- Fresh root handles can refer to the same tree; edits/reparses replace it.
  if outline and outline.root:equal(root) then return outline.sections end

  local sections = {} ---@type MarkdownSection[]

  ---@param container TSNode
  local function collect(container)
    local stack = {} ---@type MarkdownSection[]
    local last = last_content_row(container)

    ---@param node TSNode
    local function visit(node)
      for child in node:iter_children() do
        -- Get section level from a section node's heading marker.
        local level = classify.markdown_heading_level(child)
        if level then
          local row = nodes.get_srow(child)
          -- Look for parent section: close siblings and descendants at this heading.
          while #stack > 0 do
            -- Get the heading level of this parent section using ast_utils (already recorded on the stack).
            if stack[#stack].level < level then break end
            table.remove(stack).finish = row - 1
          end
          local section = {
            heading = child,
            row = row,
            finish = last,
            level = level,
            parent = stack[#stack],
            container = container,
          }
          sections[#sections + 1] = section
          stack[#stack + 1] = section
        elseif classify.is_markdown_section(child) then
          visit(child)
        elseif child:named_child_count() > 0 then
          -- A heading in a quote or list cannot close a section outside that container.
          collect(child)
        end
      end
    end
    visit(container)
  end

  collect(root)
  outline = { root = root, sections = sections }
  return sections
end

--- Generic section traversal helper
-- Traverse sections until a predicate chooses a heading row.
---@param root TSNode
---@param predicate fun(section: MarkdownSection, row: integer, level: integer): boolean, integer?
---@return TSNode|nil, integer|nil
function M.find_section_matching(root, predicate)
  for _, section in ipairs(M.sections(root)) do
    local matches, row = predicate(section, section.row, section.level)
    if matches then
      row = row or section.row
      return nodes.get_at_row(row), row
    end
  end
  return nil, nil
end

------------------------------------------------------------
-- Section detection utilities (bounds etc)
------------------------------------------------------------

--- Returns (level, start_row, end_row) for the section containing row using treesitter.
---@param row integer
---@return integer|nil, integer|nil, integer|nil
function M.get_section_bounds(row)
  -- Find the section node that contains a heading at this row
  local root = nodes.get_root()
  if root then
    for _, section in ipairs(M.sections(root)) do
      if section.row == row then return section.level, row, section.finish end
    end
  end
  return nil, nil, nil
end

return M
