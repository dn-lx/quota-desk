function Set-OrchestraPath {
  # Prepend the tool folders, keep the inherited PATH. Node is chosen by version number, not folder name.
  # ORCH_TOOLS_DIR overrides the tool root (the tests use it to put stub CLIs first).
  param([string]$ToolsDir = $(if ($env:ORCH_TOOLS_DIR) { $env:ORCH_TOOLS_DIR } else { "$env:LOCALAPPDATA\orch-tools" }))
  $roots = if ($env:ORCH_TOOLS_DIR) { @($ToolsDir) } else { @($ToolsDir, "$env:USERPROFILE\.local\orch-tools") | Select-Object -Unique }
  $dirs = @()
  foreach ($r in $roots) {
    if (-not (Test-Path $r)) { continue }
    $node = Get-ChildItem $r -Directory -Filter 'node-v*' -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^node-v(\d+)\.(\d+)\.(\d+)' } |
      Sort-Object { [version]("{0}.{1}.{2}" -f ($_.Name -replace '^node-v(\d+)\.(\d+)\.(\d+).*$', '$1'), ($_.Name -replace '^node-v(\d+)\.(\d+)\.(\d+).*$', '$2'), ($_.Name -replace '^node-v(\d+)\.(\d+)\.(\d+).*$', '$3')) } -Descending |
      Select-Object -First 1
    if ($node) { $dirs += $node.FullName }
    if (Test-Path "$r\node") { $dirs += "$r\node" }
    $dirs += @("$r\git\cmd", "$r\claude-code", "$r\codex",
      "$r\ccusage\node_modules\.bin", "$r\copilot", "$r\copilot\node_modules\.bin",
      "$r\opencode\node_modules\opencode-ai\bin", "$r\opencode\node_modules\.bin")
  }
  # uv tools (graphify, headroom, scrapling-mcp), agy CLI, and Desktop-bundled claude.exe when ORCH_TOOLS_DIR is not overriding.
  if (-not $env:ORCH_TOOLS_DIR) {
    $dirs += @("$env:LOCALAPPDATA\agy\bin", "$env:USERPROFILE\.local\bin")
    $desktopClaude = Get-ChildItem "$env:LOCALAPPDATA\Claude-Data\claude_pzs8sxrjxfjjc\claude-code" -Recurse -Filter 'claude.exe' -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($desktopClaude) { $dirs += $desktopClaude.DirectoryName }
    try {
      $codexPkg = Get-AppxPackage OpenAI.Codex -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($codexPkg -and (Test-Path (Join-Path $codexPkg.InstallLocation 'app\resources\codex.exe'))) {
        $dirs += (Join-Path $codexPkg.InstallLocation 'app\resources')
      }
    } catch { }
  }
  # Programs installed after this process started are only in the saved PATH, so that is added at the end.
  $saved = if (-not $env:ORCH_TOOLS_DIR) { 'User', 'Machine' | ForEach-Object { [Environment]::GetEnvironmentVariable('Path', $_) } }
  $env:Path = ((@($dirs | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique) + @($env:Path) + @($saved | Where-Object { $_ })) -join ';')
}
