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
    $dirs += @("$r\git\cmd", "$r\claude-code", "$r\codex", "$r\quota-axi", "$r\quota-axi\node_modules\.bin",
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
  $env:Path = ((@($dirs | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique) + @($env:Path)) -join ';')
}

function Get-OpenCodeDataHome {
  # OpenCode saves its sign-in under %USERPROFILE%\.local\share, but quota-axi looks in %LOCALAPPDATA% on Windows.
  # Returns the XDG_DATA_HOME that points the reader at the file, or nothing when it already finds it.
  if ($env:XDG_DATA_HOME -or -not $env:USERPROFILE) { return }
  if ($env:LOCALAPPDATA -and (Test-Path -LiteralPath "$env:LOCALAPPDATA\opencode\auth.json" -PathType Leaf)) { return }
  $dataHome = Join-Path $env:USERPROFILE '.local\share'
  if (Test-Path -LiteralPath "$dataHome\opencode\auth.json" -PathType Leaf) { $dataHome }
}

function Get-QuotaReading([string[]]$Providers, [string]$NodeExecutable, [string]$ReaderScript) {
  # One quota-axi call for the given providers, with direct `agy -p /quota` as a fallback.
  # Returns the parsed JSON, or $null if both fail.
  $ErrorActionPreference = 'Continue'   # see Test-PlanPreflight
  # agy's background update check opens its own console window, which flashes on screen during a reading.
  $autoUpdate = $env:AGY_CLI_DISABLE_AUTO_UPDATE
  $env:AGY_CLI_DISABLE_AUTO_UPDATE = 'true'
  $parsed = $null
  $cmd = Get-Command 'quota-axi' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd -or ($NodeExecutable -and $ReaderScript)) {
    try {
      $read = {
        param([string[]]$Ids)
        $text = if ($NodeExecutable -and $ReaderScript) {
          & $NodeExecutable $ReaderScript --provider ($Ids -join ',') --full --json 2>$null | Out-String
        } else {
          & $cmd.Source --provider ($Ids -join ',') --full --json 2>$null | Out-String
        }
        if ($text.Trim()) { $text | ConvertFrom-Json -ErrorAction Stop }
      }
      # Only these providers get the redirected data folder: other readers (Devin) use XDG_DATA_HOME too.
      $dataHome = Get-OpenCodeDataHome
      $redirected = @(if ($dataHome) { $Providers | Where-Object { $_ -in 'opencode-go', 'zai' } })
      $direct = @($Providers | Where-Object { $_ -notin $redirected })
      if ($direct.Count) { $parsed = & $read $direct }
      if ($redirected.Count -and ($parsed -or -not $direct.Count)) {
        $extra = $null
        try {
          $env:XDG_DATA_HOME = $dataHome
          $extra = & $read $redirected
        } catch { }   # a failed OpenCode read must not discard the other providers
        finally { Remove-Item Env:XDG_DATA_HOME -ErrorAction SilentlyContinue }
        if (-not $parsed) { $parsed = $extra }
        elseif ($extra.providers) { $parsed.providers = @($parsed.providers) + @($extra.providers) }
      }
    } catch { $parsed = $null }
  }
  $freshAgy = $parsed.providers | Where-Object {
    $_.provider -eq 'agy' -and $_.state.status -eq 'fresh' -and !$_.state.stale -and $_.windows.Count
  }
  if (($Providers -contains 'agy') -and !$freshAgy -and (-not $env:ORCH_TOOLS_DIR)) {
    $agyCmd = Get-Command 'agy' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($agyCmd) {
      try {
        $agyText = & $agyCmd.Source -p '/quota' --output-format json 2>$null | Out-String
        if ($agyText.Trim()) {
          $agyObj = $agyText | ConvertFrom-Json -ErrorAction Stop
          $map = @{
            'gemini-5h'     = @{ id = 'gemini_5h'; kind = 'session' }
            'gemini-weekly' = @{ id = 'gemini_weekly'; kind = 'weekly' }
            '3p-5h'         = @{ id = 'claude_gpt_5h'; kind = 'session' }
            '3p-weekly'     = @{ id = 'claude_gpt_weekly'; kind = 'weekly' }
          }
          $wins = @()
          foreach ($g in @($agyObj.command.data.groups)) {
            foreach ($b in @($g.buckets)) {
              $m = $map[[string]$b.id]
              if ($m -and $null -ne $b.remaining_fraction) {
                $wins += [pscustomobject]@{
                  id = $m.id
                  kind = $m.kind
                  percentRemaining = [Math]::Floor([double]$b.remaining_fraction * 100)
                  resetsAt = [string]$b.reset_time
                }
              }
            }
          }
          if ($wins.Count) {
            if (-not $parsed) { $parsed = [pscustomobject]@{ schemaVersion = 5; providers = @() } }
            $others = @(@($parsed.providers) | Where-Object { $_ -and $_.provider -ne 'agy' })
            $parsed.providers = $others + @([pscustomobject]@{ provider = 'agy'; source = 'agy-direct'; windows = $wins; state = [pscustomobject]@{ status = 'fresh'; stale = $false } })
          }
        }
      } catch { }
    }
  }
  $env:AGY_CLI_DISABLE_AUTO_UPDATE = $autoUpdate
  return $parsed
}
