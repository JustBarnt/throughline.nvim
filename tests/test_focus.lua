-- Focus mode's editor side, in a child Neovim with plugin/ loaded: extmarks, the autocmds, the command, the colours.
local root = vim.fs.normalize(vim.fn.getcwd())

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local union = {
  "local function union(set, other)",
  "  local orig_len = #set",
  "  for _, el in ipairs(other) do",
  "    table.insert(set, el)",
  "  end",
  "  return orig_len ~= #set",
  "end",
}

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      child.restart { "-u", "NONE" }
      child.lua("vim.opt.rtp:prepend(...)", { root })
      child.lua(
        [[
        vim.cmd("runtime plugin/throughline.lua")
        vim.api.nvim_buf_set_lines(0, 0, -1, false, ...)
        vim.bo.filetype = "lua"
        _G.notes = {}
        vim.notify = function(msg) table.insert(_G.notes, msg) end
      ]],
        { union }
      )
    end,
    post_once = child.stop,
  },
}

--- Puts the cursor on (line, col), 1-based line and 0-based column, and runs the update directly.
local function focus_at(line, col)
  child.lua("vim.api.nvim_win_set_cursor(0, { ... })", { line, col })
  child.lua([[require("throughline.focus").update(vim.api.nvim_get_current_buf())]])
end

--- The focus extmarks in the current buffer, by highlight group.
local function marks()
  return child.lua_get([[(function()
    local counts = {}
    local ns = vim.api.nvim_create_namespace("throughline")
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })) do
      counts[m[4].hl_group] = (counts[m[4].hl_group] or 0) + 1
    end
    return counts
  end)()]])
end

local faded = { ThroughlineDim = 4, ThroughlineCursor = 2 }

-- Longer than the delay.
local function wait()
  vim.uv.sleep(250)
end

T["on orig_len: four parts fade, both occurrences highlight"] = function()
  focus_at(2, 8)
  -- other, the for header and its end, table.insert: four ranges.
  eq(marks(), faded)
end

T["plugin/ loads no module"] = function()
  -- A child of its own: the other cases' setup edits a buffer, which fires the autocmds.
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { root })
  child.lua([[vim.cmd("runtime plugin/throughline.lua")]])
  eq(
    child.lua_get(
      [[vim.tbl_filter(function(m) return vim.startswith(m, "throughline") end, vim.tbl_keys(package.loaded))]]
    ),
    {}
  )
end

T["a cursor move recomputes after the delay, not before"] = function()
  child.lua([[
    vim.g.throughline = { delay = 100 }
    vim.api.nvim_win_set_cursor(0, { 2, 8 })
    vim.api.nvim_exec_autocmds("CursorMoved", { buf = 0 })
  ]])
  eq(marks(), {})
  wait()
  eq(marks(), faded)
end

T["on a keyword or outside a variable, nothing fades"] = function()
  focus_at(2, 8)
  focus_at(1, 2) -- `local`
  eq(marks(), {})
end

T["<Plug>(ThroughlineToggle) clears everything and stops updates; on again, it comes back"] = function()
  focus_at(2, 8)
  child.lua([[vim.keymap.set("n", "Q", "<Plug>(ThroughlineToggle)")]])
  child.type_keys("Q")
  eq(marks(), {})
  focus_at(2, 8)
  eq(marks(), {})
  child.type_keys("Q")
  eq(marks(), faded)
  eq(child.lua_get("_G.notes"), { "Throughline off", "Throughline on" })
end

T[":Throughline takes on, off and toggle"] = function()
  focus_at(2, 8)
  child.cmd("Throughline off")
  eq(marks(), {})
  child.cmd("Throughline on")
  eq(marks(), faded)
  child.cmd("Throughline")
  eq(marks(), {})
  child.cmd("Throughline sideways")
  eq(child.lua_get("_G.notes[#_G.notes]"), "Throughline: expected on, off or toggle")
end

T["vim.g.throughline.enabled = false starts it off"] = function()
  child.lua("vim.g.throughline = { enabled = false }")
  focus_at(2, 8)
  eq(marks(), {})
  child.cmd("Throughline")
  eq(marks(), faded)
end

T["a setting of the wrong kind is refused"] = function()
  for _, bad in ipairs { "{ enabled = 1 }", "{ delay = -1 }", "{ delay = 1.5 }", "{ alpha = 2 }" } do
    child.lua("vim.g.throughline = " .. bad)
    eq(child.lua_get([[pcall(require("throughline.config").get)]]), false)
  end
end

-- Real keys, not a fired InsertEnter: a recompute still pending from the setup must also see insert mode and stay out.
T["insert mode clears the fading, leaving it brings it back"] = function()
  focus_at(2, 8)
  child.type_keys("a")
  wait()
  eq(marks(), {})
  child.type_keys("<Esc>")
  wait()
  eq(marks().ThroughlineDim ~= nil, true)
end

T["only in filetypes with rules"] = function()
  child.lua([[vim.bo.filetype = "text"]])
  focus_at(2, 8)
  eq(marks(), {})
end

T["register adds a language and its filetypes"] = function()
  child.lua([[
    local throughline = require("throughline")
    throughline.register("mylang", require("throughline.lang.lua"), { filetypes = { "my" } })
    vim.bo.filetype = "my"
  ]])
  eq(child.lua_get([[require("throughline").supports(0)]]), true)
  eq(child.lua_get([[vim.tbl_contains(require("throughline").languages(), "mylang")]]), true)
  eq(child.lua_get([[pcall(require("throughline").register, "broken", {})]]), false)
end

local function dim()
  return child.lua_get([[vim.api.nvim_get_hl(0, { name = "ThroughlineDim" }).fg]])
end

T["the faded colour is blended from Normal and follows the colorscheme"] = function()
  eq(child.lua_get([[require("throughline.focus").blend(0xffffff, 0x000000, 0.4)]]), "#666666")
  child.lua([[vim.api.nvim_set_hl(0, "Normal", { fg = "#ffffff", bg = "#000000" })]])
  focus_at(2, 8)
  eq(dim(), 0x666666)
  child.lua([[
    vim.api.nvim_set_hl(0, "Normal", { fg = "#000000", bg = "#ffffff" })
    vim.api.nvim_exec_autocmds("ColorScheme", {})
  ]])
  eq(dim(), 0x999999)
end

T["a ThroughlineDim set by someone else is kept"] = function()
  child.lua([[vim.api.nvim_set_hl(0, "ThroughlineDim", { fg = "#ff0000" })]])
  focus_at(2, 8)
  child.lua([[vim.api.nvim_exec_autocmds("ColorScheme", {})]])
  eq(dim(), 0xff0000)
end

T[":checkhealth throughline reports no error"] = function()
  child.cmd("checkhealth throughline")
  local text = table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  eq(text:find("ERROR"), nil)
  eq(text:find("Treesitter parsers") ~= nil, true)
end

return T
