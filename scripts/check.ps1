#Requires -Version 7
# Formatting, a silent headless load, and the tests.
$root = Split-Path $PSScriptRoot -Parent
# The parsers installed in your own data folder, for the tests to read (tests/minit.lua).
$env:NVIM_TEST_PARSERS = (& nvim --headless --clean -c 'lua io.stdout:write(vim.fn.stdpath("data") .. "/site")' -c 'qa' 2>&1 |
    Out-String).Trim()
Push-Location $root
try {
  $failed = @()
  stylua --check .
  if ($LASTEXITCODE -ne 0) { $failed += 'stylua' }
  $out = (nvim --headless --clean --cmd 'set rtp^=.' '+qa' 2>&1 | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $out) { $failed += 'load'; Write-Host $out }
  nvim --headless --noplugin -u tests/minit.lua -c 'lua MiniTest.run()'
  if ($LASTEXITCODE -ne 0) { $failed += 'tests' }
} finally {
  Pop-Location
}
if ($failed) { Write-Host "`nFailed: $($failed -join ', ')"; exit 1 }
Write-Host "`nAll checks passed."
