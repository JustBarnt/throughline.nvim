# throughline.nvim

Focus mode for Neovim: rest the cursor on a variable, and the code that neither feeds its value nor is fed by it fades.

It follows real data flow inside the function, not matching names, using only Treesitter. No language server is needed.

```lua
local function union(set, other)
  local orig_len = #set
  for _, el in ipairs(other) do
    table.insert(set, el)
  end
  return orig_len ~= #set
end
```

With the cursor on `other`, the parameter, only `set` and `local orig_len = #set` fade. The loop and the `return` stay, because `other` reaches them through `el` and `set`.

## Languages

Lua, PHP, C#, C, C++, JavaScript, TypeScript and TSX, and the scripts inside Svelte, HTML and PHP files. Another language can be added with `require("throughline").register()`.

## Requirements

- Neovim 0.13 or newer
- A Treesitter parser for each language you want it in

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "justbarnt/throughline.nvim",
  lazy = false,
  keys = { { "<leader>uf", "<Plug>(ThroughlineToggle)", desc = "Toggle: Focus Mode" } },
}
```

With `vim.pack`:

```lua
vim.pack.add({ "https://github.com/justbarnt/throughline.nvim" })
vim.keymap.set("n", "<leader>uf", "<Plug>(ThroughlineToggle)", { desc = "Toggle: Focus Mode" })
```

There is no `setup()`. `:h throughline` covers the options, `:Throughline`, the highlights and the Lua API.

## Credits

The idea, and the `union` example, come from [Flowistry](https://github.com/willcrichton/flowistry), which does this for Rust.

## Development

```pwsh
pwsh scripts/check.ps1
```
