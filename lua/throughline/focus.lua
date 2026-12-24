-- Focus mode: fades the parts of a function that neither feed nor are fed by the value under the cursor, so the code
-- that matters stands out. The analysis is init.lua; this is the editor side. On in every filetype the analysis
-- supports; <Plug>(ThroughlineToggle) toggles it everywhere. plugin/throughline.lua has the autocmds that call it.

local config = require("throughline.config")
local throughline = require("throughline")

---@class throughline.focus
local M = {}

---@type boolean? what toggle() or set() chose; nil until then, and vim.g.throughline.enabled decides
local enabled

local ns = vim.api.nvim_create_namespace("throughline")
---@type table<integer, uv.uv_timer_t>
local timers = {}
--- The ThroughlineDim this module set, so a user's or a colorscheme's own isn't replaced.
---@type table?
local ours

--- Whether focus mode is on.
---@return boolean
function M.is_enabled()
  if enabled == nil then
    return config.get().enabled
  end
  return enabled
end
--- A colour from nvim_get_hl (0xRRGGBB) split into its channels, to blend each one separately.
---@param hex integer
---@return integer r, integer g, integer b
local function rgb(hex)
  return bit.rshift(bit.band(hex, 0xFF0000), 16), bit.rshift(bit.band(hex, 0x00FF00), 8), bit.band(hex, 0x0000FF)
end

--- `fg` moved toward `bg`: alpha 1 is fg, 0 is bg.
---@param fg integer
---@param bg integer
---@param alpha number
---@return string
function M.blend(fg, bg, alpha)
  local fr, fg_, fb = rgb(fg)
  local br, bg_, bb = rgb(bg)
  local function mix(f, b)
    return math.floor(f * alpha + b * (1 - alpha) + 0.5)
  end
  return string.format("#%02x%02x%02x", mix(fr, br), mix(fg_, bg_), mix(fb, bb))
end

--- ThroughlineDim, from the colorscheme's Normal. Without colours in Normal (a terminal's defaults), Comment's look.
--- A ThroughlineDim that someone else set is left alone.
function M.set_highlight()
  local current = vim.api.nvim_get_hl(0, { name = "ThroughlineDim" })
  if next(current) ~= nil and not vim.deep_equal(current, ours) then
    return
  end
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  if normal.fg and normal.bg then
    vim.api.nvim_set_hl(0, "ThroughlineDim", { fg = M.blend(normal.fg, normal.bg, config.get().alpha) })
  else
    vim.api.nvim_set_hl(0, "ThroughlineDim", { link = "Comment" })
  end
  ours = vim.api.nvim_get_hl(0, { name = "ThroughlineDim" })
end
--- Removes the buffer's fading. Does nothing for a buffer that no longer exists, as a scheduled call can outlive it.
---@param buf integer
function M.clear(buf)
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  end
end

--- Replaces the buffer's fading with `result` in one step, so nothing flickers in between. nil clears it.
---@param buf integer
---@param result throughline.Result?
function M.render(buf, result)
  M.clear(buf)
  if not result then
    return
  end
  if not ours then
    M.set_highlight()
  end
  -- Above Treesitter (100) and semantic tokens (125): only the foreground is set, so bold or italic stay.
  for _, r in ipairs(result.faded) do
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, r[1], r[2], {
      end_row = r[3],
      end_col = r[4],
      hl_group = "ThroughlineDim",
      priority = 1000,
    })
  end
  for _, r in ipairs(result.occurrences) do
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, r[1], r[2], {
      end_row = r[3],
      end_col = r[4],
      hl_group = "ThroughlineCursor",
      priority = 1001,
    })
  end
end

--- Recomputes the fading for the cursor in the current window, if `buf` is still the one shown there. The analysis
--- runs now, on the cursor as it is now, so a result can never belong to an older position.
---@param buf integer
function M.update(buf)
  if not M.is_enabled() or not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf then
    return
  end
  if vim.api.nvim_get_mode().mode ~= "n" then
    return
  end
  if not throughline.supports(buf) then
    M.clear(buf)
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  local ok, result = pcall(throughline.analyze, buf, cursor[1] - 1, cursor[2])
  if not ok then
    -- Once per session: a bug in the analysis shouldn't repeat on every cursor move.
    vim.notify_once("throughline: " .. tostring(result), vim.log.levels.WARN)
    result = nil
  end
  M.render(buf, result)
end

--- Runs update once the cursor has rested for the configured delay. Each call restarts the wait.
---@param buf integer
function M.schedule(buf)
  if not M.is_enabled() then
    return
  end
  local timer = timers[buf]
  if not timer then
    timer = assert(vim.uv.new_timer())
    timers[buf] = timer
  end
  timer:stop()
  timer:start(
    config.get().delay,
    0,
    vim.schedule_wrap(function()
      M.update(buf)
    end)
  )
end

--- Drops the buffer's timer, for a buffer being wiped.
---@param buf integer
function M.detach(buf)
  local timer = timers[buf]
  if timer then
    timer:stop()
    timer:close()
    timers[buf] = nil
  end
end

--- Turns focus mode on or off in every buffer.
---@param on boolean
function M.set(on)
  enabled = on
  if on then
    M.update(vim.api.nvim_get_current_buf())
  else
    for _, timer in pairs(timers) do
      timer:stop()
    end
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      M.clear(buf)
    end
  end
  vim.notify("Throughline " .. (on and "on" or "off"), vim.log.levels.INFO)
end

--- Turns focus mode off or on in every buffer.
function M.toggle()
  M.set(not M.is_enabled())
end

M.namespace = ns

return M
