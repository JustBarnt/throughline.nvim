-- Test bootstrap: nvim --headless --noplugin -u tests/minit.lua -c "lua MiniTest.run()"
-- Run from the repo root. What it downloads stays in the git-ignored .tests/ folder.
local root = vim.fs.normalize(vim.fn.getcwd())
local mini = root .. "/.tests/deps/mini.nvim"
if not vim.uv.fs_stat(mini) then
  local out = vim.fn.system { "git", "clone", "--filter=blob:none", "https://github.com/nvim-mini/mini.nvim", mini }
  if vim.v.shell_error ~= 0 then
    error("Failed to clone mini.nvim:\n" .. out)
  end
end
vim.opt.rtp:prepend(mini)
vim.opt.rtp:prepend(root)

-- Headless, an error while collecting would stop MiniTest.run before its reporter quits, and Neovim would wait forever.
require("mini.test").setup()
local run = MiniTest.run
MiniTest.run = function(...)
  local ok, err = pcall(run, ...)
  if not ok then
    io.stdout:write("\nThe tests could not be collected:\n" .. tostring(err) .. "\n")
    vim.cmd("silent! 1cquit")
  end
end

-- Neovim bundles only a few parsers. scripts/check.ps1 passes the site folder holding the ones you installed; appended,
-- so it only adds what is missing, and nothing is installed there. A test whose parser is missing is skipped.
if vim.env.NVIM_TEST_PARSERS and vim.env.NVIM_TEST_PARSERS ~= "" then
  vim.opt.rtp:append(vim.env.NVIM_TEST_PARSERS)
end
