# How it works

What the user sees is in `:h throughline`. Two parts, kept apart so the analysis tests on plain strings
with no editor state:

| Part | Code | Does |
| --- | --- | --- |
| Editor side | `throughline.focus` | The toggle, the timer, the extmarks, `ThroughlineDim`, clearing in insert mode |
| Analysis | `throughline`, `lua/throughline/` | A buffer and a position in, the ranges to fade and the variable's occurrences out |

## The editor side

`CursorMoved`, `TextChanged`, `BufEnter` and `InsertLeave` call `schedule`, which restarts
the buffer's own timer: `update` runs once the cursor has rested `delay` (100 ms). `update`
analyzes the cursor as it is then, in normal mode only, so a result can't belong to an older position.
`render` clears the buffer's namespace and sets the new extmarks in the same step:
`ThroughlineDim` on the faded ranges at priority 1000, above Treesitter (100) and semantic tokens (125), setting only
the foreground so bold and italic stay; `ThroughlineCursor` on the occurrences, at 1001. `InsertEnter` and `BufLeave`
clear, `BufWipeout` closes the buffer's timer, and `ColorScheme` blends `ThroughlineDim` again
(`set_highlight`).

## The analysis

`analyze` parses the cursor's line only, so a large file's injections aren't all parsed,
takes the language at the cursor (`language_for_range`, which is how a `<script>` in Svelte or HTML gets JavaScript),
and hands that tree to `analyze_tree`. That walks up from the node at the cursor to
the smallest enclosing function (a closure is a function of its own) and runs three passes:

1. Build: `core.lua`'s `builder` and the language's rules (`lang/lua.lua`, `lang/php.lua`,
   `lang/cs.lua`, `lang/cpp.lua`, `lang/js.lua`) split the function into units (each parameter, each statement, each loop or `if`
   header), resolve every name to a variable through block scopes, and note what each unit reads and writes. A write
   is strong when it replaces the value (`x = e`) and partial when it changes part of it (`t.k = e`, a call that may
   change `t`). A closure's writes to outer variables count at every call in the function
   (`calls_run_closures`).
2. Flow: reaching definitions in program order (`exec_unit`). A strong write replaces the
   writes reaching its variable, a partial one joins them, both branches of an `if` reach the code after it
   (`merge`), and a loop runs until the state entering it stops growing
   (`exec_loop`). A `goto` switches to
   `flow_insensitive`: every write reaches every read of its variable.
3. Slice: from the unit at the cursor, backward along `deps` (the writes reaching what it
   reads, and the headers controlling it) and forward along their reverse (`dependents`),
   with `reach` stopping at units already in the slice, which also ends a loop's cycles. A
   read slices from the writes reaching it; a write, from itself; a declaration without a value (`var x;`), from every
   write of the variable.

Every unit outside the slice is faded. An `if` or loop header controls the units in its body, and after a branch
that can leave (`return`, `break`, `throw`) the header controls the rest of the block too
(`after_exit`).

Measured over real code, the analysis at every identifier: 93,000 in this config, snacks.nvim and nvim-dap (Lua),
slowest 33 ms; 55,212 in VSNeo's 213 `.cs` files, slowest 30 ms; 110,072 in Waku's 573 C++ files, slowest 24 ms; 79
JavaScript and TypeScript files with Svelte among them. None raised an error.

Decisions:

| Chosen | Why |
| --- | --- |
| Real flow, not name matches | `table.insert(set, el)` never mentions `other`, so matching names would fade the `return` that `other` reaches through `el` and `set`. Flowistry's demo, ported to Lua, is the acceptance test |
| When unsure, keep it bright | Hiding a real flow is worse than showing an extra line, the trade-off Flowistry makes |
| Treesitter only, inside one function | No language server needed: it works in any buffer and in headless tests |
| Reaching definitions, not "anything that wrote the variable" | `local orig_len = #set` reads `set` before the loop changes it; without program order it would stay bright when focusing the last `#set` |
| Units as exact ranges, not lines | A parameter can fade inside a bright signature, and a header apart from its body |
| Calls known not to change their arguments, per language | The call rule is where most extra brightness comes from: without the list, `print(set)` counts as changing `set` |
| clangd's semantic tokens for C++ call arguments | They say exactly which arguments a call can change, and Neovim already holds them: 0.004 to 0.025 ms per position. A fresh request took 1.1 to 2.1 s, so the tokens are only read, never requested |
| No `textDocument/documentHighlight` | It matches names, not flow, and it is asynchronous, so the analysis would wait on the server. Roslyn, lua_ls and intelephense were probed too: none told the rules anything new |
| A timer of its own, not `updatetime` | The old version set the global `updatetime` to 300 |
| The old fading stays until the new one is ready | The old version cleared on every cursor move and redrew on `CursorHold`: it flickered |
| An error notifies once per session | A bug in the analysis would otherwise repeat on every cursor move |
