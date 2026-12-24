--- Settings from `vim.g.throughline`, read on each use: it can be set at any time.
---@class throughline.config
local M = {}

---@class throughline.Config
---@field enabled boolean whether focus mode starts on
---@field delay integer how long the cursor rests before the fading is recomputed, in ms
---@field alpha number how much of the text colour faded text keeps, blended toward the background, 0 to 1

-- A timer of its own, so 'updatetime' stays as it is.
---@type throughline.Config
M.defaults = { enabled = true, delay = 100, alpha = 0.4 }

--- The defaults with the user's settings over them. Errors on a setting of the wrong type or out of range.
---@return throughline.Config
function M.get()
  local config = vim.tbl_extend("force", M.defaults, vim.g.throughline or {})
  vim.validate("throughline.enabled", config.enabled, "boolean")
  vim.validate("throughline.delay", config.delay, function(v)
    return type(v) == "number" and v >= 0 and v % 1 == 0
  end, "a whole number of ms, 0 or more")
  vim.validate("throughline.alpha", config.alpha, function(v)
    return type(v) == "number" and v >= 0 and v <= 1
  end, "a number from 0 to 1")
  return config
end

return M
