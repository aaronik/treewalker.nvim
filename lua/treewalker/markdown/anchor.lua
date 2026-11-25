local confinement = require "treewalker.confinement"
local heading = require "treewalker.markdown.heading"
local nodes = require "treewalker.nodes"
local util = require "treewalker.util"

local M = {}

---@class MarkdownAnchor
---@field node TSNode
---@field section MarkdownSection
---@field row integer
---@field heading_row integer
---@field level integer
---@field start integer
---@field finish integer
---@field is_heading boolean
---@field parent_row integer | nil

-- Find the innermost Markdown section containing a line.
---@param row integer
---@return MarkdownSection|nil
local function find_section_at_row(row)
  local root = nodes.get_root()
  if not root then return nil end

  -- Find the current section
  local current = nil ---@type MarkdownSection?
  for _, section in ipairs(heading.sections(root)) do
    if section.row > row then break end
    if row <= section.finish then current = section end
  end
  return current
end

-- Build an anchor for a line within a Markdown section.
---@param section MarkdownSection
---@param row integer
---@return MarkdownAnchor
local function build_anchor(section, row)
  local heading_row = section.row
  local current_node = row == heading_row and section.heading or (nodes.get_at_row(row) or section.heading)
  return {
    node = current_node,
    section = section,
    row = row,
    heading_row = heading_row,
    level = section.level,
    start = heading_row,
    finish = section.finish,
    is_heading = row == heading_row,
    parent_row = section.parent and section.parent.row,
  }
end

-- Create an anchor for a Markdown line or its nearest section.
---@param row integer
---@return MarkdownAnchor | nil
function M.current(row)
  if not util.is_markdown_file() then return nil end

  local section = find_section_at_row(row)
  if not section then
    local nearest = M.find_nearest_next(row) or M.find_nearest_prev(row)
    if not nearest then return nil end
    section = nearest.section
  end

  return build_anchor(section, row)
end

-- Create an anchor from a section heading line.
---@param row integer
---@return MarkdownAnchor | nil
function M.from_heading_row(row)
  local section = find_section_at_row(row)
  if not section then return nil end
  return build_anchor(section, row)
end

-- Create an anchor only when the line is a heading.
---@param row integer | nil
---@return MarkdownAnchor | nil
function M.current_heading(row)
  local current = M.current(row or vim.fn.line('.'))
  if not current or not current.is_heading then return nil end
  return current
end

-- Find the next heading at the same level.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.find_next_same_level(current)
  local root = nodes.get_root()
  if not root then return nil end
  local found_current = false

  local _, target_row = heading.find_section_matching(root, function(_, section_row, section_level)
    if section_row and section_level == current.level then
      if found_current then
        return true
      elseif section_row == current.heading_row then
        found_current = true
      end
    end
    return false
  end)

  if not target_row then return nil end
  return M.from_heading_row(target_row)
end

-- Find the previous heading at the same level.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.find_prev_same_level(current)
  local root = nodes.get_root()
  if not root then return nil end
  local last_match = nil

  local _, target_row = heading.find_section_matching(root, function(_, section_row, section_level)
    if section_row and section_level == current.level then
      if section_row == current.heading_row then
        if last_match then
          return true, last_match
        end
        return false
      end

      last_match = section_row
    end
    return false
  end)

  if target_row then return M.from_heading_row(target_row) end
  return last_match and M.from_heading_row(last_match) or nil
end

-- Find the nearest heading before a line.
---@param row integer
---@return MarkdownAnchor | nil
function M.find_nearest_prev(row)
  local root = nodes.get_root()
  if not root then return nil end
  local last_match = nil

  local _, target_row = heading.find_section_matching(root, function(_, section_row, _)
    if section_row and section_row < row then
      last_match = section_row
      return false
    elseif section_row and section_row >= row then
      return last_match ~= nil, last_match
    end
    return false
  end)

  if target_row then return M.from_heading_row(target_row) end
  return last_match and M.from_heading_row(last_match) or nil
end

-- Find the nearest heading after a line.
---@param row integer
---@return MarkdownAnchor | nil
function M.find_nearest_next(row)
  local root = nodes.get_root()
  if not root then return nil end

  local _, target_row = heading.find_section_matching(root, function(_, section_row, _)
    return section_row and section_row > row
  end)

  if not target_row then return nil end
  return M.from_heading_row(target_row)
end

-- Make an anchor for a child section below this heading.
---@param child MarkdownSection
---@param current MarkdownAnchor
---@return MarkdownAnchor|nil, boolean
local function child_anchor(child, current)
  if not child.parent or child.parent.row ~= current.heading_row then return nil, false end
  return build_anchor(child, child.row), child.level == current.level + 1
end

-- Find the first child heading, preferring the next level.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.find_in(current)
  if not current.is_heading then return nil end
  local root = nodes.get_root()
  if not root then return nil end
  local fallback = nil
  for _, child in ipairs(heading.sections(root)) do
    local anchor, exact_next_level = child_anchor(child, current)
    if exact_next_level then return anchor end
    fallback = fallback or anchor
  end
  return fallback
end

-- Return to a section heading, then find its parent heading.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.find_out(current)
  if not current.is_heading then
    if current.row < current.start or current.row > current.finish then return nil end
    return build_anchor(current.section, current.start)
  end
  -- Finds the parent heading row and its level for a heading at row using treesitter.
  local parent = current.section.parent
  return parent and build_anchor(parent, parent.row)
end

---@param current MarkdownAnchor
---@param direction "up" | "down"
---@return MarkdownAnchor | nil
local function find_confined_vertical(current, direction)
  local root = nodes.get_root()
  if not root then return nil end

  local previous = nil ---@type MarkdownSection?
  for _, section in ipairs(heading.sections(root)) do
    if direction == "up" and section.row >= current.row then break end

    local in_direction = direction == "up" or section.row > current.row
    local is_peer = section.level == current.level and (section.parent and section.parent.row) == current.parent_row
    if in_direction and (not current.is_heading or is_peer)
      and not confinement.markdown_leaves_scope(current.section, section) then
      if direction == "down" then return build_anchor(section, section.row) end
      previous = section
    end
  end
  return previous and build_anchor(previous, previous.row) or nil
end

-- Move to the previous peer or preceding heading.
---@param current MarkdownAnchor
---@param scope_confined? boolean
---@return MarkdownAnchor | nil
function M.find_up(current, scope_confined)
  if scope_confined then return find_confined_vertical(current, "up") end
  if current.is_heading then
    return M.find_prev_same_level(current)
  end

  return M.find_nearest_prev(current.row)
end

-- Move to the next peer or following heading.
---@param current MarkdownAnchor
---@param scope_confined? boolean
---@return MarkdownAnchor | nil
function M.find_down(current, scope_confined)
  if scope_confined then return find_confined_vertical(current, "down") end
  if current.is_heading then
    return M.find_next_same_level(current)
  end

  return M.find_nearest_next(current.row)
end

-- List headings with the same level and parent in a range.
---@param current MarkdownAnchor
---@param direction integer
---@return MarkdownAnchor|nil
local function swappable_sibling(current, direction)
  if not current.is_heading then return nil end
  local root = nodes.get_root()
  if not root then return nil end
  local previous = nil ---@type MarkdownSection?
  for _, section in ipairs(heading.sections(root)) do
    if section.level == current.level and section.container == current.section.container
      and (section.parent and section.parent.row) == current.parent_row then
      if section.row == current.heading_row and direction < 0 then
        return previous and build_anchor(previous, previous.row)
      elseif section.row > current.heading_row and direction > 0 then
        return build_anchor(section, section.row)
      end
      previous = section
    end
  end
end

-- Find the next heading that can swap with this one.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.next_swappable_sibling(current)
  return swappable_sibling(current, 1)
end

-- Find the previous heading that can swap with this one.
---@param current MarkdownAnchor
---@return MarkdownAnchor | nil
function M.prev_swappable_sibling(current)
  return swappable_sibling(current, -1)
end

return M
