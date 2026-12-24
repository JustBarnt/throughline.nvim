--- `:checkhealth throughline`
local M = {}

function M.check()
  vim.health.start("throughline")
  if vim.fn.has("nvim-0.13") == 1 then
    vim.health.ok("Neovim 0.13 or newer")
  else
    vim.health.error("Neovim is older than 0.13")
  end
  local ok, config = pcall(require("throughline.config").get)
  if ok then
    vim.health.ok("vim.g.throughline is valid")
  else
    vim.health.error("vim.g.throughline: " .. tostring(config))
  end

  vim.health.start("throughline: Treesitter parsers")
  for _, lang in ipairs(require("throughline").languages()) do
    -- language.add returns nil for a missing parser and raises for a broken one.
    local found, added = pcall(vim.treesitter.language.add, lang)
    if found and added then
      vim.health.ok(lang)
    else
      vim.health.warn(("%s: no parser, so its buffers are skipped"):format(lang), "Install the parser if you want it")
    end
  end
end

return M
