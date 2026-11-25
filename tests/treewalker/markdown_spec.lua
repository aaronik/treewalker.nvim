local load_fixture = require "tests.load_fixture"
local assert = require "luassert"
local spy = require 'luassert.spy'
local tw = require 'treewalker'
local classify = require 'treewalker.classify'
local lines = require 'treewalker.lines'
local heading = require 'treewalker.markdown.heading'
local h = require 'tests.treewalker.helpers'

describe("Markdown outline cache", function()
  it("avoids further traversal across repeated navigation and section bounds lookups", function()
    load_fixture("/markdown.md")
    local visit = spy.on(classify, "markdown_heading_level")
    vim.fn.cursor(4, 1)
    tw.down()
    h.assert_cursor_at(19, 1)
    assert.spy(visit).was.called()
    visit:clear()

    tw.up()
    h.assert_cursor_at(4, 1)
    tw.right()
    h.assert_cursor_at(9, 1)
    tw.left()
    h.assert_cursor_at(4, 1)
    assert.same({ 2, 4, 18 }, { heading.get_section_bounds(4) })
    assert.spy(visit).was_not.called()
    visit:revert()
  end)

  it("uses updated heading levels, rows, and section bounds after an edit", function()
    load_fixture("/markdown-h2s.md")
    vim.fn.cursor(1, 1)
    tw.down()
    h.assert_cursor_at(6, 1)

    vim.api.nvim_buf_set_lines(0, 5, 6, false, { "### Child", "", "## New peer" })
    vim.fn.cursor(1, 1)
    tw.down()
    h.assert_cursor_at(8, 1)
    assert.equal("## New peer", vim.api.nvim_get_current_line())
    tw.up()
    tw.right()
    h.assert_cursor_at(6, 1)
    assert.equal("### Child", vim.api.nvim_get_current_line())
    assert.same({ 3, 6, 7 }, { heading.get_section_bounds(6) })
    tw.left()
    h.assert_cursor_at(1, 1)
    assert.same({ 2, 1, 7 }, { heading.get_section_bounds(1) })
  end)

  it("rebuilds when the parser replaces the tree without a buffer edit", function()
    local buf = load_fixture("/markdown-h2s.md")
    assert.same({ 2, 1, 5 }, { heading.get_section_bounds(1) })
    local parser = assert(vim.treesitter.get_parser(buf))
    parser:invalidate(true)
    local visit = spy.on(classify, "markdown_heading_level")

    assert.same({ 2, 1, 5 }, { heading.get_section_bounds(1) })
    assert.spy(visit).was.called()
    visit:revert()
  end)

  it("uses each buffer's outline and drops it on leaving the buffer", function()
    local first = load_fixture("/markdown-h2s.md")
    vim.fn.cursor(1, 1)
    tw.down()
    h.assert_cursor_at(6, 1)

    local second = load_fixture("/markdown.md")
    vim.fn.cursor(4, 1)
    tw.down()
    h.assert_cursor_at(19, 1)

    vim.api.nvim_set_current_buf(first)
    tw.up()
    h.assert_cursor_at(1, 1)
    vim.api.nvim_set_current_buf(second)
    vim.api.nvim_set_current_buf(first)

    local visit = spy.on(classify, "markdown_heading_level")
    tw.down()
    h.assert_cursor_at(6, 1)
    assert.spy(visit).was.called()
    visit:revert()
  end)
end)

describe("Movement in a markdown file", function()
  before_each(function()
    load_fixture("/markdown.md")
  end)

  h.ensure_has_parser("markdown")

  it("jumps from one header to another at same level", function()
    vim.fn.cursor(4, 1)
    tw.move_down()
    h.assert_cursor_at(19, 1, "## Text Formatting")
    tw.move_up()
    h.assert_cursor_at(4, 1, "## Header")
  end)

  it("moves to inner headings with move_in", function()
    vim.fn.cursor(4, 1)
    tw.move_in()
    h.assert_cursor_at(9, 1, "### Subheader")
  end)

  it("moves Right into a child heading when scope is confined", function()
    vim.fn.cursor(4, 1)

    tw.right({ scope_confined = true })

    h.assert_cursor_at(9, 1, "### Subheader")
  end)

  it("moves Down between peer headings when scope is confined", function()
    vim.fn.cursor(4, 1)

    tw.down({ scope_confined = true })

    h.assert_cursor_at(19, 1, "## Text Formatting")
  end)

  it("moves Up between peer headings when scope is confined", function()
    vim.fn.cursor(19, 1)

    tw.up({ scope_confined = true })

    h.assert_cursor_at(4, 1, "## Header")
  end)

  it("does not move Down outside a heading's parent section when scope is confined", function()
    vim.fn.cursor(9, 1)

    tw.down({ scope_confined = true })

    h.assert_cursor_at(9, 1, "### Subheader")
  end)

  it("does not move Up outside a heading's parent section when scope is confined", function()
    vim.fn.cursor(41, 1)

    tw.up({ scope_confined = true })

    h.assert_cursor_at(41, 1, "### Another Header")
  end)

  it("moves to parent headings with move_out", function()
    vim.fn.cursor(9, 1)
    tw.move_out()
    h.assert_cursor_at(4, 1, "## Header")
  end)

  it("correctly handles h1 headings with underline style (===)", function()
    vim.fn.cursor(1, 1)
    tw.move_down()
    h.assert_cursor_at(1, 1)
    tw.move_in()
    h.assert_cursor_at(4, 1)
    tw.move_down()
    h.assert_cursor_at(19, 1)
  end)

  it("correctly handles h2 headings with underline style (---)", function()
    vim.fn.cursor(19, 1)
    tw.move_down()
    h.assert_cursor_at(38, 1)
  end)

  it("doesn't move from h1 upward", function()
    vim.fn.cursor(1, 1)
    tw.move_up()
    h.assert_cursor_at(1, 1)
  end)

  it("doesn't move outward from h1 headings", function()
    vim.fn.cursor(1, 1)
    tw.move_out()
    h.assert_cursor_at(1, 1)
  end)

  it("stops at document boundaries when moving down", function()
    vim.fn.cursor(110, 1)
    tw.move_down()
    tw.move_down()
    tw.move_down()
    h.assert_cursor_at(110, 1)
  end)

  it("handles no inner headings gracefully", function()
    vim.fn.cursor(14, 1)
    tw.move_in()
    h.assert_cursor_at(14, 1)
  end)

  it("navigates up from text content to the nearest header", function()
    vim.fn.cursor(26, 1)
    tw.move_up()
    h.assert_cursor_at(19, 1)
  end)

  it("navigates down from text content to the nearest header", function()
    vim.fn.cursor(26, 1)
    tw.move_down()
    h.assert_cursor_at(38, 1)
  end)

  it("navigates out from text content to the nearest header", function()
    vim.fn.cursor(26, 1)
    tw.move_out()
    h.assert_cursor_at(19, 1)
  end)

  it("Moves up to same level node the same way it moves down", function()
    vim.fn.cursor(41, 1)
    tw.move_up()
    h.assert_cursor_at(9, 1)
  end)

  it("Moves down to same level node the same way it moves up", function()
    vim.fn.cursor(9, 1)
    tw.move_down()
    h.assert_cursor_at(41, 1)
  end)

  it("Disables move in when not on header", function()
    vim.fn.cursor(28, 1)
    tw.move_in()
    h.assert_cursor_at(28, 1)
  end)

  it("navigates between nested headers of different levels", function()
    vim.fn.cursor(4, 1)
    tw.move_in()
    h.assert_cursor_at(9, 1, "### Subheader")
    tw.move_in()
    h.assert_cursor_at(14, 1, "#### Tertiary Header")
    tw.move_out()
    h.assert_cursor_at(9, 1, "### Subheader")
    tw.move_out()
    h.assert_cursor_at(4, 1, "## Header")
  end)

  it("handles navigation through document sections with various content types", function()
    vim.fn.cursor(19, 1)
    tw.move_down()
    h.assert_cursor_at(38, 1, "## Headers Again")
    tw.move_down()
    h.assert_cursor_at(47, 1, "## Table")
    tw.move_down()
    h.assert_cursor_at(55, 1, "## Details")
    tw.move_down()
    h.assert_cursor_at(63, 1, "## Links")
  end)

  it("handles headings that are out of order", function()
    vim.fn.cursor(68, 1) -- ## Out of order headings

    -- navs between h2s, doesn't somehow get sucked into weird ordered content
    tw.move_down()
    h.assert_cursor_at(79, 1)
    tw.move_up()
    h.assert_cursor_at(68, 1)

    -- Goes in from h2 to h3, skipping h4
    tw.move_in()
    h.assert_cursor_at(73, 1)

    tw.move_in()
    h.assert_cursor_at(75, 1)

    tw.move_out()
    h.assert_cursor_at(73, 1)

    tw.move_out()
    h.assert_cursor_at(68, 1)
  end)

  it("navigates between headers across different content blocks", function()
    vim.fn.cursor(63, 1)
    tw.move_down()
    h.assert_cursor_at(68, 1, "## Footnotes")
    tw.move_down()
    tw.move_down()
    h.assert_cursor_at(92, 1, "## Images")
    tw.move_up()
    h.assert_cursor_at(79, 1, "## References")
  end)

  it("moves out from content to the correct heading level", function()
    vim.fn.cursor(31, 1)
    tw.move_out()
    h.assert_cursor_at(19, 1, "## Text Formatting")
    vim.fn.cursor(108, 1)
    tw.move_out()
    h.assert_cursor_at(104, 1, "## Task List")
  end)

  it("highlights whole h2", function()
    vim.fn.cursor(19, 1)
    tw.move_up()
    h.assert_highlighted(4, 1, 18, 0)
    tw.move_down()
    h.assert_highlighted(19, 1, 37, 0)
    tw.move_down()
    h.assert_highlighted(38, 1, 46, 0)
    tw.move_down()
    h.assert_highlighted(47, 1, 54, 0)
    tw.move_down()
    h.assert_highlighted(55, 1, 62, 0)
    tw.move_down()
    h.assert_highlighted(63, 1, 67, 0)
    tw.move_down()
    h.assert_highlighted(68, 1, 78, 0)
    tw.move_down()
    h.assert_highlighted(79, 1, 91, 0)
    tw.move_down()
    h.assert_highlighted(92, 1, 97, 0)
    tw.move_down()
    h.assert_highlighted(98, 1, 103, 0)
    tw.move_down()
    h.assert_highlighted(104, 1, 109, 0)
    tw.move_down()
    h.assert_highlighted(110, 1, 132, 0)
  end)

  it("moves out in out of order headings", function()
    vim.fn.cursor(71, 1)
    tw.move_out()
    h.assert_cursor_at(68, 1)
  end)

  it("moves in in out of order headings", function()
    vim.fn.cursor(98, 1)
    tw.move_in()
    h.assert_cursor_at(100, 1)
  end)
end)

describe("Confined Markdown navigation", function()
  before_each(function()
    load_fixture("/markdown-confined.md")
  end)

  local confined = { scope_confined = true }
  local unconfined = { scope_confined = false }

  it("moves Down past quoted Setext headings to a same-parent peer", function()
    vim.fn.cursor(9, 1)
    tw.down(confined)
    h.assert_cursor_at(27, 1, "## Last")
  end)

  it("moves Up past quoted Setext headings to a same-parent peer", function()
    vim.fn.cursor(27, 1)
    tw.up(confined)
    h.assert_cursor_at(9, 1, "## First")
  end)

  it("still visits quoted Setext headings when unconfined", function()
    vim.fn.cursor(9, 1)
    tw.down(unconfined)
    h.assert_cursor_at(12, 1, "> Quoted peer")
    vim.fn.cursor(27, 1)
    tw.up(unconfined)
    h.assert_cursor_at(17, 1, "> > Nested quoted peer")
  end)

  it("does not move Down past the last peer in the parent section", function()
    vim.fn.cursor(27, 1)
    tw.down(confined)
    h.assert_cursor_at(27, 1, "## Last")
  end)

  it("does not move Up past the first peer in the parent section", function()
    vim.fn.cursor(9, 1)
    tw.up(confined)
    h.assert_cursor_at(9, 1, "## First")
  end)

  it("does not wrap Up from the first heading when confined", function()
    vim.fn.cursor(1, 1)
    tw.up(confined)
    h.assert_cursor_at(1, 1, "## Standalone")
  end)

  it("does not move from a heading into a different branch of its parent section", function()
    vim.fn.cursor(37, 1)
    tw.down(confined)
    h.assert_cursor_at(37, 1, "### Shallow peer")
  end)

  it("does not leave the quote when moving from a quoted heading", function()
    vim.fn.cursor(12, 1)
    tw.up(confined)
    h.assert_cursor_at(12, 1, "> Quoted peer")
    tw.down(confined)
    h.assert_cursor_at(12, 1, "> Quoted peer")
  end)

  it("moves Down from content to the nearest allowed heading at any level", function()
    vim.fn.cursor(10, 1)
    tw.down(confined)
    h.assert_cursor_at(24, 1, "### Child")
  end)

  it("moves Up from content past quoted headings to its own heading", function()
    vim.fn.cursor(22, 1)
    tw.up(confined)
    h.assert_cursor_at(9, 1, "## First")
  end)

  it("does not move Down from content beyond the parent section", function()
    vim.fn.cursor(28, 1)
    tw.down(confined)
    h.assert_cursor_at(28, 1, "Last body.")
  end)

  it("keeps movement from quoted content within its quote", function()
    vim.fn.cursor(15, 1)
    tw.down(confined)
    h.assert_cursor_at(15, 1, "> Quoted body.")
    tw.up(confined)
    h.assert_cursor_at(12, 1, "> Quoted peer")
  end)
end)

describe("Swapping in a markdown file:", function()
  before_each(function()
    load_fixture("/markdown.md")
  end)

  h.ensure_has_parser("markdown")

  it("swaps only work when on headers", function()
    -- Test from various non-header positions
    local original_content = lines.get_lines(0, -1)

    -- Test from paragraph text
    vim.fn.cursor(7, 1)
    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))

    -- Test from list item
    vim.fn.cursor(22, 1)
    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))

    -- Test from code block
    vim.fn.cursor(31, 1)
    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))

    -- Test from inline code
    vim.fn.cursor(36, 1)
    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))
  end)

  it("swaps h2 headers down with their content", function()
    local first = lines.get_lines(4, 17)
    local second = lines.get_lines(19, 36)
    vim.fn.cursor(4, 1)
    tw.swap_down()
    assert.same(first, lines.get_lines(23, 36))
    assert.same(second, lines.get_lines(4, 21))
    h.assert_cursor_at(23, 1)
  end)

  it("swaps h2 headers up with their content", function()
    local first = lines.get_lines(4, 17)
    local second = lines.get_lines(19, 36)
    vim.fn.cursor(19, 1)
    tw.swap_up()
    assert.same(first, lines.get_lines(23, 36))
    assert.same(second, lines.get_lines(4, 21))
    h.assert_cursor_at(4, 1)
  end)

  it("left and right swap are disabled", function()
    -- Lines to test cursor positions on
    local test_lines = { 4, 5, 10, 20, 30, 40, 50 }

    for _, line_num in ipairs(test_lines) do
      vim.fn.cursor(line_num, 1)
      local original_content = lines.get_lines(0, -1)

      tw.swap_left()
      assert.same(original_content, lines.get_lines(0, -1))

      tw.swap_right()
      assert.same(original_content, lines.get_lines(0, -1))
    end
  end)

  it("doesn't swap when not on header", function()
    vim.fn.cursor(7, 1)
    local original_content = lines.get_lines(0, -1)

    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))

    vim.fn.cursor(30, 1)
    assert.same(original_content, lines.get_lines(0, -1))

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))
  end)

  it("doesn't break when swapping single h1", function()
    vim.fn.cursor(1, 1)
    local original_content = lines.get_lines(0, -1)
    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))

    -- Try to swap down (test requires there's no second h1)
    vim.fn.cursor(1, 1)
    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))
  end)

  it("doesn't swap headers of different levels", function()
    local original_content = lines.get_lines(0, -1)
    vim.fn.cursor(41, 1)

    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))
    h.assert_cursor_at(41, 1)

    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))
    h.assert_cursor_at(41, 1)
  end)

  it("doesn't swap headers outside of their parent blocks", function()
    local original_content = lines.get_lines(0, -1)
    vim.fn.cursor(14, 1)

    tw.swap_down()
    assert.same(original_content, lines.get_lines(0, -1))
    h.assert_cursor_at(14, 1)

    tw.swap_up()
    assert.same(original_content, lines.get_lines(0, -1))
    h.assert_cursor_at(14, 1)
  end)
end)

describe("Setext headings", function()
  before_each(function()
    load_fixture("/markdown-frontmatter.md")
  end)

  it("does not swap subsections across Setext parents", function()
    local original = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    vim.fn.cursor(23, 1) -- ## A under First
    tw.swap_down()
    assert.same(original, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    vim.fn.cursor(36, 1) -- ### One under C
    tw.swap_down()
    assert.same(original, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("swaps a Setext and an ATX subsection within one parent with their bodies", function()
    vim.fn.cursor(33, 1) -- C, underlined with a dash
    tw.swap_up()
    assert.same({ "C", "-", "", "### One", "", "## B", "", "> Quoted", "> ======", "", "D" }, lines.get_lines(28, 38))
    h.assert_cursor_at(28, 1, "C")
  end)

  it("swaps whole underlined chapters without absorbing the next chapter", function()
    local first = lines.get_lines(20, 24)
    local second = lines.get_lines(25, 41)
    vim.fn.cursor(20, 1)
    tw.swap_down()
    assert.same(second, lines.get_lines(20, 36))
    assert.same(first, lines.get_lines(37, 41))
  end)

  it("navigates both Setext heading levels by their title rows", function()
    vim.fn.cursor(20, 1) -- First
    tw.down()
    h.assert_cursor_at(25, 1, "Second")
    tw.right()
    h.assert_cursor_at(28, 1, "## B")
    tw.down()
    h.assert_cursor_at(33, 1, "C")
    tw.right()
    h.assert_cursor_at(36, 1, "### One")
    tw.left()
    h.assert_cursor_at(33, 1, "C")
    tw.left()
    h.assert_cursor_at(25, 1, "Second")
  end)

  it("keeps confined movement within the underlined chapter", function()
    vim.fn.cursor(23, 1) -- ## A
    tw.down({ scope_confined = true })
    h.assert_cursor_at(23, 1, "## A")
  end)
end)

describe("Markdown swap boundaries", function()
  h.ensure_has_parser("markdown")

  ---@return string[]
  local function buffer_lines()
    return vim.api.nvim_buf_get_lines(0, 0, -1, false)
  end

  for _, direction in ipairs({ "up", "down" }) do
    local down = direction == "down"
    local swap = down and tw.swap_down or tw.swap_up

    it("keeps a Setext heading separate from the preceding body when swapping " .. direction, function()
      load_fixture("/markdown-swap-setext.md")
      vim.fn.cursor(down and 1 or 4, 1)
      swap()

      local level = heading.get_section_bounds(5)
      assert.same(1, level)
      assert.same({ "# B", "", "Body", "", "A", "===", "" }, buffer_lines())
      h.assert_cursor_at(down and 5 or 1, 1)
    end)

    it("preserves the following Setext title when swapping " .. direction, function()
      load_fixture("/markdown-swap-following-setext.md")
      vim.fn.cursor(down and 1 or 4, 1)
      swap()

      local sections = heading.sections(vim.treesitter.get_parser():parse()[1]:root())
      assert.equal(3, #sections)
      assert.equal("C\n===", vim.trim(vim.treesitter.get_node_text(sections[3].heading, 0)))
      assert.same({ "# B", "", "body B", "", "# A", "", "body A", "", "C", "===" }, buffer_lines())
      h.assert_cursor_at(down and 5 or 1, 1)
    end)

    it("keeps a Setext heading separate from quoted preamble when swapping " .. direction, function()
      load_fixture("/markdown-swap-setext-quote.md")
      vim.fn.cursor(down and 2 or 3, 1)
      swap()

      local level = heading.get_section_bounds(3)
      assert.same(1, level)
      assert.same({ "> Intro", ">", "> D", "> ===", "> # C" }, buffer_lines())
      h.assert_cursor_at(down and 5 or 3, 1)
    end)

    it("swaps nested quote headings without moving the outer heading when swapping " .. direction, function()
      load_fixture("/markdown-swap-quote.md")
      vim.fn.cursor(down and 1 or 2, 1)
      swap()

      assert.same({ "> > ## B", "> > ## A", "> # Outside" }, buffer_lines())
      h.assert_cursor_at(down and 2 or 1, 1)
    end)

    it("does not move a list item's opening marker when swapping " .. direction, function()
      load_fixture("/markdown-swap-list.md")
      local original = buffer_lines()
      local row = down and 1 or 2
      local col = down and 1 or 3
      vim.fn.cursor(row, col)
      swap()

      assert.same(original, buffer_lines())
      h.assert_cursor_at(row, col)
    end)

    it("swaps headings on continuation lines of a list item when swapping " .. direction, function()
      load_fixture("/markdown-swap-list.md")
      vim.fn.cursor(down and 8 or 9, 1)
      swap()

      assert.same({ "- item", "", "  ## D", "  ## C", "- tail" }, lines.get_lines(6, 10))
      h.assert_cursor_at(down and 9 or 8, 1)
    end)
  end
end)

describe("Swapping in a markdown file with h2s at the top:", function()
  before_each(function()
    load_fixture("/markdown-h2s.md")
  end)

  h.ensure_has_parser("markdown")

  it("stays on the first heading when moving up with a peer below it", function()
    vim.fn.cursor(1, 1)
    tw.up({ highlight = false })
    h.assert_cursor_at(1, 1, "## Something")
  end)

  it("swaps h2s even when they're at the top of the file (#40)", function()
    local first = lines.get_lines(1, 4)
    local second = lines.get_lines(6, 9)
    vim.fn.cursor(1, 1)

    tw.swap_down()

    assert.same(second, lines.get_lines(1, 4))
    assert.same(first, lines.get_lines(6, 9))
  end)
  describe("scope_confined", function()
    before_each(function()
      tw.setup({ scope_confined = true })
    end)

    it("allows moving Down between top-level headings", function()
      vim.fn.cursor(1, 1)
      tw.move_down()
      h.assert_cursor_at(6, 1, "## Something else")
    end)

    it("allows moving Up between top-level headings", function()
      vim.fn.cursor(6, 1)
      tw.move_up()
      h.assert_cursor_at(1, 1, "## Something")
    end)

    it("confines swap_down", function()
      h.assert_swap_confined_by_parent(33, 1, 'down')
    end)

    it("confines swap_up", function()
      h.assert_swap_confined_by_parent(19, 1, 'up')
    end)

    it("confines swap_right", function()
      h.assert_swap_confined_by_parent(33, 1, 'right')
    end)

    it("confines swap_left", function()
      h.assert_swap_confined_by_parent(19, 1, 'left')
    end)
  end)
end)

describe("Movement with the cursor outside any heading (preamble/frontmatter)", function()
  before_each(function()
    tw.setup({ scope_confined = false })
    load_fixture("/markdown-frontmatter.md")
  end)

  h.ensure_has_parser("markdown")

  it("moves down from frontmatter to the first heading", function()
    vim.fn.cursor(2, 1)
    tw.move_down()
    h.assert_cursor_at(8, 1, "# First Heading")
  end)

  it("moves down from preamble text to the first heading", function()
    vim.fn.cursor(6, 1)
    tw.move_down()
    h.assert_cursor_at(8, 1, "# First Heading")
  end)

  it("doesn't move up from frontmatter (no heading above)", function()
    vim.fn.cursor(2, 1)
    tw.move_up()
    h.assert_cursor_at(2, 1)
  end)

  it("doesn't move in from frontmatter", function()
    vim.fn.cursor(2, 1)
    tw.move_in()
    h.assert_cursor_at(2, 1)
  end)

  it("doesn't move out from frontmatter", function()
    vim.fn.cursor(2, 1)
    tw.move_out()
    h.assert_cursor_at(2, 1)
  end)
end)
