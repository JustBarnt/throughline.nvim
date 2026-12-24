-- The highlight, the autocmds, :Throughline and the <Plug> map. Nothing is required here: each callback loads what it
-- needs.
if vim.g.loaded_throughline then
  return
end
vim.g.loaded_throughline = true

if vim.fn.has("nvim-0.13") == 0 then
  vim.notify_once("throughline.nvim needs Neovim 0.13 or newer", vim.log.levels.WARN)
  return
end

local group = vim.api.nvim_create_augroup("throughline", { clear = true })

-- `default`: a colour set by the user or the colorscheme wins. A colorscheme clears highlights, hence the autocmd.
-- ThroughlineDim is blended from Normal, so focus.lua sets it, once there is something to fade.
local function set_hl()
  vim.api.nvim_set_hl(0, "ThroughlineCursor", { link = "LspReferenceText", default = true })
  if package.loaded["throughline.focus"] then
    require("throughline.focus").set_highlight()
  end
end
set_hl()
vim.api.nvim_create_autocmd("ColorScheme", { group = group, desc = "Throughline colours", callback = set_hl })

vim.api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "BufEnter", "InsertLeave" }, {
  group = group,
  desc = "Throughline: recompute once the cursor rests",
  callback = function(args)
    -- A buffer with no filetype has nothing to fade: don't load for the empty buffer Neovim starts with.
    if package.loaded["throughline.focus"] or vim.bo[args.buf].filetype ~= "" then
      require("throughline.focus").schedule(args.buf)
    end
  end,
})
-- In insert mode the tree changes under the fading; it comes back on InsertLeave. Nothing to clear or drop until
-- something has been faded, so these don't load the module.
vim.api.nvim_create_autocmd({ "InsertEnter", "BufLeave" }, {
  group = group,
  desc = "Throughline: clear",
  callback = function(args)
    if package.loaded["throughline.focus"] then
      require("throughline.focus").clear(args.buf)
    end
  end,
})
vim.api.nvim_create_autocmd("BufWipeout", {
  group = group,
  desc = "Throughline: drop the buffer's timer",
  callback = function(args)
    if package.loaded["throughline.focus"] then
      require("throughline.focus").detach(args.buf)
    end
  end,
})

vim.api.nvim_create_user_command("Throughline", function(opts)
  local focus = require("throughline.focus")
  if opts.args == "on" or opts.args == "off" then
    focus.set(opts.args == "on")
  elseif opts.args == "toggle" or opts.args == "" then
    focus.toggle()
  else
    vim.notify("Throughline: expected on, off or toggle", vim.log.levels.ERROR)
  end
end, {
  nargs = "?",
  desc = "Turn focus mode on or off",
  complete = function(lead)
    return vim.tbl_filter(function(word)
      return vim.startswith(word, lead)
    end, { "on", "off", "toggle" })
  end,
})

vim.keymap.set("n", "<Plug>(ThroughlineToggle)", function()
  require("throughline.focus").toggle()
end, { desc = "Toggle: Focus Mode" })
