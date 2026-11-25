local anchor = require "treewalker.anchor"

local M = {}

-- Convert a node to an anchor while preserving existing anchors.
---@param value TreewalkerAnchor | TSNode
---@return TreewalkerAnchor
local function as_anchor(value)
  -- Narrow to TreewalkerAnchor before returning or passing to from_node.
  if type(value) == "table" and value.node then
    ---@cast value TreewalkerAnchor
    return value
  end

  ---@cast value TSNode
  return anchor.from_node(value)
end

---@param current MarkdownSection
---@param candidate MarkdownSection
---@return boolean
function M.markdown_leaves_scope(current, candidate)
  -- Returns the section bounds of the parent heading.
  local parent = current.parent
  return current.container ~= candidate.container
    or (parent ~= nil and (candidate.row <= parent.row or candidate.row > parent.finish))
end

-- Reject moves that leave the current parent when confinement is enabled.
---@param current TreewalkerAnchor | MarkdownAnchor | TSNode
---@param candidate TreewalkerAnchor | MarkdownAnchor | TSNode
---@param opts Opts
---@return boolean
function M.should_confine(current, candidate, opts)
  if opts.scope_confined ~= true then
    return false
  end

  if type(current) == "table" and current.section then
    ---@cast current MarkdownAnchor
    ---@cast candidate MarkdownAnchor
    return M.markdown_leaves_scope(current.section, candidate.section)
  end

  ---@cast current TreewalkerAnchor|TSNode
  ---@cast candidate TreewalkerAnchor|TSNode
  local current_anchor = as_anchor(current)
  local current_parent = current_anchor.node:parent()
  if not current_parent then
    return false
  end

  local candidate_anchor = as_anchor(candidate)
  return not vim.treesitter.is_ancestor(current_parent, candidate_anchor.node)
end

return M
