local assert = require "luassert"
local lines = require "treewalker.lines"
local load_fixture = require "tests.load_fixture"
local tw = require 'treewalker'
local h = require 'tests.treewalker.helpers'

describe("Movement in an empty JavaScript file", function()
  it("treats Down as a no-op", function()
    load_fixture("/empty.js")
    tw.down()
    h.assert_cursor_at(1, 1)
  end)
end)

describe("Swapping in a typescript file:", function()
  before_each(function()
    load_fixture("/javascript.js")
  end)

  h.ensure_has_parser("javascript")

  it("leaves the buffer and cursor unchanged when same-indent swap targets overlap", function()
    vim.fn.cursor(60, 3) -- foo()
    local original = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    tw.swap_up()
    assert.same(original, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    h.assert_cursor_at(60, 3)
  end)

  it("swaps non-ASCII strings when the file encoding is UTF-16", function()
    vim.bo.fileencoding = "utf-16"
    vim.fn.cursor(64, 17) -- "é"
    tw.swap_right()
    assert.same('const labels = ["雪", "é"];', lines.get_line(64))
  end)

  it("selects the correct range when moving out from inside something with a callback", function()
    tw.setup({ select = true })
    vim.fn.cursor(49, 7)
    tw.move_out()
    h.assert_selected(48, 5, 51, 5)
    h.assert_cursor_at(48, 5)
  end)
  describe("scope_confined", function()
    before_each(function()
      tw.setup({ scope_confined = true })
    end)

    it("confines move_down", function()
      h.assert_confined_by_parent(5, 3, 'down')
    end)

    it("confines move_up", function()
      h.assert_confined_by_parent(7, 1, 'up')
    end)

    it("confines swap_down", function()
      h.assert_swap_confined_by_parent(5, 3, 'down')
    end)

    it("confines swap_up", function()
      h.assert_swap_confined_by_parent(7, 1, 'up')
    end)

    it("confines swap_right", function()
      h.assert_swap_confined_by_parent(5, 3, 'right')
    end)

    it("confines swap_left", function()
      h.assert_swap_confined_by_parent(7, 1, 'left')
    end)
  end)
end)
