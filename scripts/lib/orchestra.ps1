# Shared functions for dispatch.ps1 and its tests. Windows PowerShell 5.1. Keep this file pure ASCII.
# Dot-source it:  . "$PSScriptRoot\lib\orchestra.ps1"

$script:Utf8NoBom = New-Object Text.UTF8Encoding $false

# Agents that may not be dispatched at all until verified (see orchestra/assignments.md). Empty: all verified.
# Copilot was verified 2026-11-26 (Copilot Free); its monthly premium allowance is enforced by the usage check.
# Copilot Pro since 2026-11-29: workers must pin one of these models, so the family is known (cross-provider
# review) and the cost is predictable. Probed 2026-11-29 at 1 premium request per call; gemini-3.8-flash is left
# out (14 premium requests for a one-word reply). Not on the plan: Opus, Fable, gpt-6.2-sol/astra, Gemini argon/neon.
$script:CopilotModels = @('claude-sonnet-5.5', 'claude-haiku-5.5', 'gemini-4-hydrogen', 'gpt-6.1-terra', 'gpt-6-luna', 'mai-code-2', 'mai-code-2-flash')
$script:BlockedAgents = @()
# OpenCode models: free OpenCode Zen models (public data only) plus an explicit allowlist of API models.
# 'public' = free tiers that may keep or train on prompts (plan data_scope must be 'public').
# 'zdr'    = paid OpenRouter models sent with zero data retention (orchestra/opencode-private.json); any data.
# Smoke-tested 2026-11-29 (a file edit through OpenCode 1.19.6). Groq is not listed: its free tier allows
# ~8k tokens per minute and OpenCode's system prompt alone is ~19k, so every call is refused. Also left out after the
# B1 benchmark (they answered but never edited a file): openrouter glm-5.3, nemotron-3.5-lightning:free.
$script:OpenCodeModelPattern = '^opencode/([a-z0-9.-]+-free|big-pickle)$'
$script:OpenCodeApiModels = @{
  'openrouter/deepseek/deepseek-v4.1-flash'           = 'zdr'
  'openrouter/deepseek/deepseek-v4-pro'               = 'zdr'
  'openrouter/qwen/qwen3-coder-next'                  = 'zdr'
  'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free' = 'public'
  'nvidia/nvidia/nemotron-3-ultra-550b-a55b'          = 'public'
  'nvidia/mistralai/mistral-large-4-1t-a52b'          = 'public'
  'nvidia/minimaxai/minimax-m3.1-flash'               = 'public'
  'cloudflare-workers-ai/@cf/openai/gpt-oss-120b'     = 'public'
}
# Environment variables removed from every worker, so no worker can silently bill an API key.
# An OpenCode API worker gets back only its own provider's variables (Get-OpenCodeWorkerEnv).
$script:StrippedEnvPattern = '(?i)(API_KEY|APIKEY|API_TOKEN|ACCESS_TOKEN|AUTH_TOKEN|SECRET|PASSWORD|_PAT$|^GH_TOKEN$|^GITHUB_TOKEN$|^COPILOT_GITHUB_TOKEN$|^NETLIFY_AUTH_TOKEN$|^ANTHROPIC_BASE_URL$|^OPENAI_BASE_URL$|^CLOUDFLARE_ACCOUNT_ID$)'

function Get-OpenCodeModelScope([string]$Model) {
  # 'public', 'zdr', or '' (not allowed).
  if ($Model -match $script:OpenCodeModelPattern) { return 'public' }
  if ($script:OpenCodeApiModels.ContainsKey($Model)) { return [string]$script:OpenCodeApiModels[$Model] }
  return ''
}

function Get-UserOrProcessEnv([string]$Name) {
  # The app may not have been restarted since a key was saved: fall back to the saved user variable.
  $v = [Environment]::GetEnvironmentVariable($Name, 'Process')
  if (-not $v) { $v = [Environment]::GetEnvironmentVariable($Name, 'User') }
  return $v
}

function Get-OpenCodeWorkerEnv([string]$Model) {
  # Provider variables an OpenCode worker needs for this model, as name -> value. Empty for Zen models.
  # Names are the ones OpenCode reads (models.dev): Cloudflare wants CLOUDFLARE_API_KEY, saved here as
  # CLOUDFLARE_API_TOKEN. Values travel to the worker job in memory only.
  $need = @{}
  if ($Model -like 'openrouter/*') { $need['OPENROUTER_API_KEY'] = 'OPENROUTER_API_KEY' }
  elseif ($Model -like 'nvidia/*') { $need['NVIDIA_API_KEY'] = 'NVIDIA_API_KEY' }
  elseif ($Model -like 'cloudflare-workers-ai/*') { $need['CLOUDFLARE_API_KEY'] = 'CLOUDFLARE_API_TOKEN'; $need['CLOUDFLARE_ACCOUNT_ID'] = 'CLOUDFLARE_ACCOUNT_ID' }
  $out = @{}
  foreach ($k in $need.Keys) { $out[$k] = Get-UserOrProcessEnv $need[$k] }
  return $out
}

function Get-OpenCodeConfigFile([string]$Model, [string]$OrchestraDir) {
  # Zero-data-retention config for 'zdr' models, the plain worker config for everything else.
  $name = if ((Get-OpenCodeModelScope $Model) -eq 'zdr') { 'opencode-private.json' } else { 'opencode-worker.json' }
  return (Join-Path $OrchestraDir $name)
}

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

function Get-Prop($obj, [string]$name) {
  if ($null -eq $obj) { return $null }
  $p = $obj.PSObject.Properties[$name]
  if ($p) { return $p.Value } else { return $null }
}

function Test-ResultContract {
  # Decide whether a worker turn succeeded. Returns ok, reason, tokens, cost, summary.
  # Missing fields count as failure: an empty object, truncated JSON or a partial stream is never success.
  param([string]$Agent, [string]$Stdout, [int]$ExitCode)
  $r = [ordered]@{ ok = $false; reason = ''; tokens = $null; cache_tokens = $null; cost = 0; summary = '' }
  if ($ExitCode -ne 0) { $r.reason = "native exit code $ExitCode" }
  $text = if ($Stdout) { $Stdout.Trim() } else { '' }
  if (-not $text) { $r.reason = ($r.reason + ' empty output').Trim(); return [pscustomobject]$r }

  if ($Agent -eq 'codex') {
    $complete = $false
    $started = $false
    foreach ($line in ($text -split "\r?\n")) {
      if (-not $line.Trim()) { continue }
      try { $event = $line | ConvertFrom-Json -ErrorAction Stop } catch { $r.reason = 'invalid Codex JSONL'; break }
      $type = Get-Prop $event 'type'
      if (-not $type -or $complete) { $r.reason = 'unexpected Codex event'; break }
      if ($type -in @('error', 'turn.failed')) { $r.reason = 'Codex turn failed'; break }
      if ($type -eq 'turn.started') { $started = $true }
      if ($type -eq 'item.completed' -and $event.item.type -eq 'agent_message' -and $event.item.phase -ne 'commentary') {
        $r.summary = [string]$event.item.text
      }
      if ($type -eq 'turn.completed') {
        $complete = $true
        if ($event.usage) {
          $r.tokens = [long]$event.usage.input_tokens + [long]$event.usage.output_tokens
          $r.cache_tokens = $event.usage.cached_input_tokens
        }
      }
    }
    if (-not $r.reason -and (-not $started -or -not $complete -or -not $r.summary.Trim())) { $r.reason = 'incomplete Codex turn or missing final answer' }
  } elseif ($Agent -like 'claude-*' -or $Agent -eq 'agy') {
    try { $o = $text | ConvertFrom-Json -ErrorAction Stop } catch { $r.reason = ($r.reason + ' output is not one JSON object').Trim(); return [pscustomobject]$r }
    if ($Agent -like 'claude-*') {
      $isErr = Get-Prop $o 'is_error'; $res = Get-Prop $o 'result'
      $r.cost = Get-Prop $o 'total_cost_usd'
      $u = Get-Prop $o 'usage'
      if ($u) { $r.tokens = [int](Get-Prop $u 'input_tokens') + [int](Get-Prop $u 'output_tokens') + [int](Get-Prop $u 'cache_creation_input_tokens') + [int](Get-Prop $u 'cache_read_input_tokens') }
      if ($u) { $r.cache_tokens = [int](Get-Prop $u 'cache_read_input_tokens') }
      $r.summary = [string]$res
      if ($isErr -ne $false) { $r.reason = ($r.reason + ' is_error is not false').Trim() }
      elseif (-not ([string]$res).Trim()) { $r.reason = ($r.reason + ' empty result').Trim() }
    } else {
      $st = Get-Prop $o 'status'; $resp = Get-Prop $o 'response'
      $u = Get-Prop $o 'usage'; if ($u) { $r.tokens = Get-Prop $u 'total_tokens' }
      $r.summary = [string]$resp
      $denied = Get-Prop $o 'denied_actions'
      if ($st -ne 'SUCCESS') { $r.reason = ($r.reason + ' invalid AGY status').Trim() }
      elseif (-not ([string]$resp).Trim()) { $r.reason = ($r.reason + ' empty response' + $(if ($denied) { ' after a denied action' } else { '' })).Trim() }
    }
  } elseif ($Agent -eq 'opencode') {
    $events = @()
    foreach ($line in ($text -split "`r?`n")) {
      $l = $line.Trim(); if (-not $l.StartsWith('{')) { continue }
      try { $events += ($l | ConvertFrom-Json -ErrorAction Stop) } catch { $r.reason = ($r.reason + ' truncated JSON line').Trim(); return [pscustomobject]$r }
    }
    $finish = @($events | Where-Object { (Get-Prop $_ 'type') -eq 'step_finish' })
    $texts = @($events | Where-Object { (Get-Prop $_ 'type') -eq 'text' })
    $errors = @($events | Where-Object { (Get-Prop $_ 'type') -eq 'error' })
    $r.tokens = ($finish | ForEach-Object { [int](Get-Prop (Get-Prop (Get-Prop $_ 'part') 'tokens') 'total') } | Measure-Object -Sum).Sum
    # API models report their price per step (0 for free models); summed so log.jsonl shows real spend.
    $r.cost = [Math]::Round([double](($finish | ForEach-Object { [double](Get-Prop (Get-Prop $_ 'part') 'cost') } | Measure-Object -Sum).Sum), 6)
    if ($texts.Count) { $r.summary = [string](Get-Prop (Get-Prop $texts[-1] 'part') 'text') }
    $lastReason = if ($finish.Count) { Get-Prop (Get-Prop $finish[-1] 'part') 'reason' } else { $null }
    if ($errors.Count) { $r.reason = ($r.reason + ' error event in stream').Trim() }
    elseif ($lastReason -ne 'stop') { $r.reason = ($r.reason + ' invalid OpenCode terminal event').Trim() }
    elseif (-not $r.summary.Trim()) { $r.reason = ($r.reason + ' no final text').Trim() }
  } elseif ($Agent -eq 'copilot') {
    # JSON lines; success = a final 'result' event with exitCode 0 and a non-empty last assistant message.
    $res = $null; $lastMsg = ''; $denied = 0
    foreach ($line in ($text -split "`r?`n")) {
      if ($line -match '"type"\s*:\s*"result"') { try { $res = $line | ConvertFrom-Json -ErrorAction Stop } catch { } }
      elseif ($line -match '"type"\s*:\s*"assistant\.message"') {
        try { $m = $line | ConvertFrom-Json -ErrorAction Stop; $c = [string](Get-Prop (Get-Prop $m 'data') 'content'); if ($c.Trim()) { $lastMsg = $c } } catch { }
      }
      elseif ($line -match '"type"\s*:\s*"tool\.execution_complete"' -and $line -match '"success"\s*:\s*false') { $denied++ }
    }
    $r.summary = $lastMsg
    $code = Get-Prop $res 'exitCode'
    if ($null -eq $res) { $r.reason = ($r.reason + ' no result event').Trim() }
    elseif ($null -eq $code) { $r.reason = ($r.reason + ' result has no exitCode').Trim() }
    elseif ([int]$code -ne 0) { $r.reason = ($r.reason + " exitCode $code").Trim() }
    elseif (-not $lastMsg.Trim()) { $r.reason = ($r.reason + ' no final assistant message' + $(if ($denied) { " after $denied refused tool call(s)" } else { '' })).Trim() }
  } else {
    $r.reason = "unknown agent '$Agent'"
    return [pscustomobject]$r
  }
  $r.ok = -not $r.reason
  return [pscustomobject]$r
}

# Match the model actually passed to the CLI. Keep omitted models/efforts unknown in telemetry.
$script:WorkerCandidates = (Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot '../../orchestra/candidates.json') | ConvertFrom-Json).candidates
function Get-WorkerIdentity([string]$Agent, [string]$Model, [string]$Effort) {
  if (-not $Model -and $Agent -like 'claude-*') { $Model = $Agent.Substring(7) }
  $catalogAgent = if ($Agent -eq 'claude') { "claude-$Model" } else { $Agent }
  foreach ($candidate in $script:WorkerCandidates) {
    if ($candidate.agent -ne $catalogAgent) { continue }
    if ($candidate.effort_style -eq 'suffix') {
      foreach ($allowed in $candidate.efforts) {
        if ($Model -eq "$($candidate.model)-$allowed" -and (-not $Effort -or $Effort -eq $allowed)) {
          return @{ candidate_id = $candidate.id; model = $Model; effort = $allowed }
        }
      }
    } elseif ($Model -eq $candidate.model) {
      return @{ candidate_id = $candidate.id; model = $Model; effort = $Effort }
    }
  }
  return @{ candidate_id = $null; model = $Model; effort = $Effort }
}

function Get-WorkerFailure([string]$Reason, [string]$StderrPath, [string]$Output, $NativeExit, [bool]$TimedOut) {
  # Only emit fixed labels. Provider output can contain prompts, URLs, credentials or customer data.
  $tail = if ($StderrPath -and (Test-Path -LiteralPath $StderrPath -PathType Leaf)) {
    (Get-Content -LiteralPath $StderrPath -Tail 20 -ErrorAction SilentlyContinue) -join " "
  } else { '' }
  $evidence = "$Reason $tail"
  # Inspect provider output only for failed calls. Review prose can mention these strings, so
  # use structured CLI failures or stderr for anything beyond a generic exit classification.
  if ($Output -and ($NativeExit -or $Reason -match 'turn failed|status |exitCode|is_error')) {
    $evidence += " " + $Output.Substring([Math]::Max(0, $Output.Length - 4096))
  }
  if ($TimedOut) { return 'timeout' }
  if ($Reason -match 'outside.*files|HEAD moved') { return 'scope' }
  if ($evidence -match 'rate.limit|resource_exhausted|quota exceeded|too many requests|(?<!\d)429(?!\d)') { return 'rate_limit' }
  if ($evidence -match 'unauthori[sz]ed|authentication failed|not logged in|token expired|permission_denied|(?<!\d)(401|403)(?!\d)') { return 'auth' }
  if ($evidence -match 'sandbox.*(failed|unavailable)|runtime provisioning|not recognized as the name|command not found|ENOENT') { return 'runtime' }
  if ($Reason -match 'verdict') { return 'invalid_verdict' }
  if ($Reason -match 'job error|job returned nothing') { return 'job_error' }
  if ($Reason -match 'denied action|refused tool') { return 'tool_denied' }
  if ($Reason -match 'empty|missing final answer|no final text|no final assistant message') { return 'empty' }
  if ($Reason -match 'JSON|event|incomplete|status|exitCode|is_error') { return 'invalid_result' }
  if ($NativeExit) { return 'nonzero_exit' }
  return 'other'
}

function Test-RouteGate {
  # Spend and data rules that must hold before any worker starts. Returns a list of reasons; empty means allowed.
  param($Subtask, $Plan, [string]$LogPath, [int]$MaxCallsPerAgent = 6, [int]$AlreadyReserved = 0)
  $why = @()
  $agent = [string]$Subtask.agent
  if ($script:BlockedAgents -contains $agent) { $why += "agent '$agent' is blocked until verified (orchestra/assignments.md)" }
  if ($agent -notmatch '^(claude-(haiku|sonnet|opus)|codex|agy|opencode|copilot)$') { $why += "unknown agent '$agent'" }
  if ($agent -eq 'agy' -and -not (Get-WorkerIdentity $agent ([string]$Subtask.model) ([string](Get-Prop $Subtask 'effort'))).candidate_id) {
    $why += 'agy needs a catalog model with an allowed effort suffix (orchestra/candidates.json)'
  }
  if ($agent -eq 'copilot' -and $script:CopilotModels -notcontains [string]$Subtask.model) { $why += "copilot model '$($Subtask.model)' is not allowed; pin one of: $($script:CopilotModels -join ', ')" }
  if ($agent -eq 'opencode') {
    $scope = Get-OpenCodeModelScope ([string]$Subtask.model)
    if (-not $scope) { $why += "opencode model '$($Subtask.model)' is not an allowed model (free Zen models or the API allowlist in scripts/lib/orchestra.ps1)" }
    elseif ($scope -eq 'public' -and (Get-Prop $Plan 'data_scope') -ne 'public') { $why += "opencode model '$($Subtask.model)' needs plan data_scope 'public' (free providers may keep prompts)" }
    if ($scope) {
      $envs = Get-OpenCodeWorkerEnv ([string]$Subtask.model)
      foreach ($k in $envs.Keys) { if (-not $envs[$k]) { $why += "opencode model '$($Subtask.model)' needs $k (save it as a user environment variable)" } }
    }
  }
  $used = 0
  if ($LogPath -and (Test-Path $LogPath)) {
    foreach ($line in [IO.File]::ReadAllLines($LogPath, $script:Utf8NoBom)) {
      try { $e = $line | ConvertFrom-Json } catch { continue }
      if ((Get-Prop $e 'run') -eq $Plan.run -and (Get-Prop $e 'agent') -eq $agent -and (Get-Prop $e 'type') -ne 'deploy') { $used++ }
    }
  }
  if (($used + $AlreadyReserved) -ge $MaxCallsPerAgent) { $why += "call limit reached for '$agent' in run '$($Plan.run)' ($used logged, limit $MaxCallsPerAgent)" }
  return $why
}

function Test-PathOwned([string]$Path, [string[]]$Patterns) {
  # True when a repository path (forward slashes) matches one of a subtask's 'files' entries (* wildcards allowed).
  foreach ($a in @($Patterns | Where-Object { $_ } | ForEach-Object { ([string]$_ -replace '\\', '/').Trim() })) {
    if ($Path -eq $a -or $Path -like $a) { return $true }
  }
  return $false
}

function Get-RepoChanges([string]$Repo) {
  # Every path git reports as changed, created, deleted or renamed (both sides of a rename) in the
  # working tree and index. Returns ok=$false when git fails, so callers can fail closed.
  $ErrorActionPreference = 'Continue'   # PS 5.1 throws on native stderr under Stop
  # git prints UTF-8; PowerShell 5.1 decodes native output with the console code page unless told otherwise.
  $prevEnc = [Console]::OutputEncoding
  $paths = @()
  try {
    [Console]::OutputEncoding = $script:Utf8NoBom
    $raw = & git -C $Repo -c core.quotepath=off status --porcelain=v1 -z --untracked-files=all 2>$null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ok = $false; paths = @() } }
    $parts = (@($raw) -join "`n") -split [char]0
    for ($i = 0; $i -lt $parts.Count; $i++) {
      $p = $parts[$i]
      if ($p.Length -lt 4) { continue }
      $code = $p.Substring(0, 2); $paths += $p.Substring(3)
      if ($code -match 'R|C') { $i++; if ($i -lt $parts.Count -and $parts[$i]) { $paths += $parts[$i] } }  # source path of a rename/copy
    }
  } finally { [Console]::OutputEncoding = $prevEnc }
  return [pscustomobject]@{ ok = $true; paths = @($paths | Where-Object { $_ } | Select-Object -Unique) }
}

function Get-RepoHead([string]$Repo) {
  $ErrorActionPreference = 'Continue'
  $h = (& git -C $Repo rev-parse HEAD 2>$null)
  if ($LASTEXITCODE -ne 0 -or -not $h) { return '' }
  return ([string]$h).Trim()
}

function Get-FileHashText([string]$Full) {
  if (-not (Test-Path -LiteralPath $Full -PathType Leaf)) { return 'deleted' }
  $sha = [Security.Cryptography.SHA256]::Create()
  return [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Full))).Replace('-', '')
}

function Get-ChangeSnapshot([string]$Repo) {
  # HEAD plus a content hash of every path that is already changed. Taken before a batch starts, so the
  # attribution afterwards can tell a worker's change from an unrelated edit that was already there.
  $c = Get-RepoChanges $Repo
  if (-not $c.ok) { return $null }
  $files = @{}
  foreach ($p in $c.paths) { $files[$p] = Get-FileHashText (Join-Path $Repo $p) }
  return [pscustomobject]@{ head = (Get-RepoHead $Repo); files = $files }
}

function Get-BatchAttribution {
  # After a batch: assign every path that changed since the snapshot to the one worker whose 'files'
  # list owns it. Returns byId (id -> paths) and unowned (paths no worker owns, a worker commit, or a
  # git failure). Unowned changes cannot be attributed, so dispatch fails every task of the batch on them.
  param([string]$Repo, $Before, $Work)
  $byId = @{}
  foreach ($w in $Work) { $byId[$w.id] = @() }
  $unowned = @()
  $now = Get-RepoChanges $Repo
  if (-not $now.ok -or $null -eq $Before) { return [pscustomobject]@{ byId = $byId; unowned = @("<git status failed in $Repo; scope unknown>") } }
  foreach ($path in $now.paths) {
    if ($Before.files.ContainsKey($path) -and $Before.files[$path] -eq (Get-FileHashText (Join-Path $Repo $path))) { continue }
    $owners = @($Work | Where-Object { Test-PathOwned $path $_.files })
    if ($owners.Count -eq 1) { $byId[$owners[0].id] += $path } else { $unowned += $path }
  }
  # A change that was there before and is gone now (reverted by a worker).
  foreach ($path in @($Before.files.Keys)) { if ($now.paths -notcontains $path) { $unowned += $path } }
  $head = Get-RepoHead $Repo
  if ($head -ne $Before.head) { $unowned += "<HEAD moved from $($Before.head) to $head; workers must not run git>" }
  return [pscustomobject]@{ byId = $byId; unowned = $unowned }
}

function Get-OwnedChanges([string]$Repo, [string[]]$Patterns) {
  # Changed paths in the checkout that a subtask's 'files' list owns; $null when git fails.
  $c = Get-RepoChanges $Repo
  if (-not $c.ok) { return $null }
  return , @($c.paths | Where-Object { Test-PathOwned $_ $Patterns })
}

function Get-PathsFingerprint([string]$Repo, [string[]]$Paths) {
  # SHA-256 over HEAD and the content of the given paths. accept.ps1 records it; commit.ps1 refuses
  # to commit if those files changed after acceptance.
  $sb = New-Object Text.StringBuilder
  [void]$sb.Append("HEAD $(Get-RepoHead $Repo)`n")
  foreach ($p in @($Paths | Where-Object { $_ } | Sort-Object -Unique)) { [void]$sb.Append("$p $(Get-FileHashText (Join-Path $Repo $p))`n") }
  $sha = [Security.Cryptography.SHA256]::Create()
  return ([BitConverter]::ToString($sha.ComputeHash($script:Utf8NoBom.GetBytes($sb.ToString())))).Replace('-', '').ToLowerInvariant()
}

function Get-FilesOverlap([string[]]$A, [string[]]$B, [string[]]$Known = @()) {
  # '' when two 'files' lists cannot touch the same path, else a description of the overlap.
  # Literal paths and wildcards are compared both ways; two wildcards are compared on the known paths
  # (tracked files and current changes), so an overlap with no existing file is not detected.
  $na = @($A | Where-Object { $_ } | ForEach-Object { ([string]$_ -replace '\\', '/').Trim() })
  $nb = @($B | Where-Object { $_ } | ForEach-Object { ([string]$_ -replace '\\', '/').Trim() })
  foreach ($x in $na) {
    foreach ($y in $nb) {
      if ($x -eq $y -or $x -like $y -or $y -like $x) { return "$x / $y" }
      if ($x -match '[*?]' -and $y -match '[*?]') {
        foreach ($k in $Known) { if ($k -like $x -and $k -like $y) { return "$x / $y (both match $k)" } }
      }
    }
  }
  return ''
}

function Get-TrackedFiles([string]$Repo) {
  $ErrorActionPreference = 'Continue'
  $prevEnc = [Console]::OutputEncoding
  try {
    [Console]::OutputEncoding = $script:Utf8NoBom
    $raw = & git -C $Repo -c core.quotepath=off ls-files -z 2>$null
  } finally { [Console]::OutputEncoding = $prevEnc }
  return @((@($raw) -join "`n") -split [char]0 | Where-Object { $_ })
}

function Test-PlanPreflight {
  # Validate the plan and the shared checkout before any worker can write. Returns a list of problems.
  # All workers of a batch edit plan.repo itself, so their 'files' lists must not overlap, and the
  # checkout may be dirty only in files no selected worker owns.
  param($Plan, [string[]]$Ids, [string]$OrchDir)
  $ErrorActionPreference = 'Continue'   # git failures are reported as problems, not thrown (PS 5.1 throws on native stderr under Stop)
  $problems = @()
  foreach ($d in @($Ids | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })) { $problems += "id '$d' was selected more than once" }
  $all = @($Plan.subtasks)
  $dupes = $all | Group-Object id | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }
  foreach ($d in $dupes) { $problems += "duplicate subtask id '$d'" }
  $known = @($all | ForEach-Object { $_.id })
  foreach ($st in $all) { foreach ($dep in @($st.deps)) { if ($dep -and $known -notcontains $dep) { $problems += "subtask '$($st.id)' depends on unknown '$dep'" } } }
  $repo = Get-Prop $Plan 'repo'
  if (-not $repo) { $problems += 'plan has no repo'; return $problems }
  $top = (& git -C $repo rev-parse --show-toplevel 2>$null)
  if ($LASTEXITCODE -ne 0 -or -not $top) { $problems += "repo '$repo' is not a git repository"; return $problems }
  $branch = (& git -C $repo branch --show-current 2>$null)
  $want = [string](Get-Prop $Plan 'branch')
  if (-not $branch) { $problems += "checkout '$repo' is not on a branch (detached HEAD)" }
  elseif ($want -and $branch -ne $want) { $problems += "checkout '$repo' is on branch '$branch', plan.branch is '$want'" }
  $selected = @()
  foreach ($id in $Ids) {
    $st = $all | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if (-not $st) { $problems += "no subtask '$id' in the plan"; continue }
    $selected += $st
    foreach ($dep in @($st.deps)) {
      if (-not $dep) { continue }
      $d = $all | Where-Object { $_.id -eq $dep } | Select-Object -First 1
      if ($d -and (Get-Prop $d 'status') -ne 'accepted') { $problems += "subtask '$id' depends on '$dep', which is not marked accepted in the plan" }
    }
    $brief = Join-Path $OrchDir "briefs\$id.md"
    if (-not (Test-Path $brief)) { $problems += "no brief for '$id' at $brief" }
    else {
      $text = [IO.File]::ReadAllText($brief, $script:Utf8NoBom)
      if ($text -notmatch '^# Brief:') { $problems += "brief '$id' must start with '# Brief:'" }
      $moj = [string][char]0x00C3 + '|' + [char]0x00E2 + [char]0x20AC
      if ($text -match $moj) { $problems += "brief '$id' looks double-encoded (mojibake)" }
    }
    if (-not @(@($st.files) | Where-Object { $_ }).Count) { $problems += "subtask '$id' lists no files; the scope check needs them" }
  }
  # One Codex worker per batch: multiple concurrent Codex jobs have not been qualified.
  $codex = @($selected | Where-Object { $_.agent -eq 'codex' })
  if ($codex.Count -gt 1) { $problems += "more than one codex worker in one batch ($(@($codex | ForEach-Object { $_.id }) -join ', ')); run them in separate batches" }
  $changes = Get-RepoChanges $repo
  if (-not $changes.ok) { $problems += "git status failed in '$repo'"; return $problems }
  $knownPaths = @(Get-TrackedFiles $repo) + @($changes.paths)
  for ($i = 0; $i -lt $selected.Count; $i++) {
    for ($j = $i + 1; $j -lt $selected.Count; $j++) {
      $o = Get-FilesOverlap @($selected[$i].files) @($selected[$j].files) $knownPaths
      if ($o) { $problems += "subtasks '$($selected[$i].id)' and '$($selected[$j].id)' share files ($o); run them in separate batches or add a dependency" }
    }
  }
  foreach ($p in $changes.paths) {
    $owners = @($selected | Where-Object { Test-PathOwned $p @($_.files) } | ForEach-Object { $_.id })
    if ($owners.Count) { $problems += "checkout has an uncommitted change in '$p', which $($owners -join ', ') owns; commit or revert it first" }
  }
  return $problems
}

function Stop-ProcessTree([int]$Id) {
  # Stop a process and all its descendants, children first.
  foreach ($k in @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$Id" -ErrorAction SilentlyContinue)) { Stop-ProcessTree ([int]$k.ProcessId) }
  Stop-Process -Id $Id -Force -ErrorAction SilentlyContinue
}

function Get-QuotaProvider([string]$Agent) {
  # quota-axi provider name for an agent; '' when the agent has no quota reading (opencode).
  if ($Agent -like 'claude-*') { return 'claude' }
  if (@('codex', 'agy', 'copilot') -contains $Agent) { return $Agent }
  return ''
}

function Get-RoutingThreshold([string]$Path, [string]$Name) {
  # One thresholds.<Name> number from orchestra/routing.yaml (a small flat file). $null if absent.
  if (-not (Test-Path $Path)) { return $null }
  foreach ($line in [IO.File]::ReadAllLines($Path, $script:Utf8NoBom)) {
    if ($line -match ('^\s*' + [regex]::Escape($Name) + '\s*:\s*([0-9]+(\.[0-9]+)?)\s*(#.*)?$')) { return [double]$Matches[1] }
  }
  return $null
}

function Get-RoutingString([string]$Path, [string]$Name) {
  # One string setting from orchestra/routing.yaml. '' if absent.
  if (-not (Test-Path $Path)) { return '' }
  foreach ($line in [IO.File]::ReadAllLines($Path, $script:Utf8NoBom)) {
    if ($line -match ('^\s*' + [regex]::Escape($Name) + '\s*:\s*([A-Za-z0-9_:-]+)\s*(#.*)?$')) { return $Matches[1] }
  }
  return ''
}

function Get-SkipUsedPct([string]$Path) { Get-RoutingThreshold $Path 'skip_used_pct' }

function Get-QuotaReading([string[]]$Providers) {
  # One quota-axi call for the given providers, plus direct `agy -p /quota` merge when querying agy live.
  # Returns the parsed JSON, or $null if both fail.
  $ErrorActionPreference = 'Continue'   # see Test-PlanPreflight
  $parsed = $null
  $cmd = Get-Command 'quota-axi' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) {
    try {
      $text = & $cmd.Source --provider ($Providers -join ',') --allow-keychain-prompt --json 2>$null | Out-String
      if ($text.Trim()) { $parsed = ($text | ConvertFrom-Json -ErrorAction Stop) }
    } catch { $parsed = $null }
  }
  if (($Providers -contains 'agy') -and (-not $env:ORCH_TOOLS_DIR)) {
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
  return $parsed
}

function Test-QuotaGate {
  # Decide from parsed quota-axi JSON whether a subtask's provider has room. Used % = 100 - percentRemaining.
  # agy: Gemini models use the gemini_* windows, Claude/GPT models the claude_gpt_* windows.
  # Returns state ('ok', 'blocked', 'unknown', 'none'), problems (preflight reasons) and warnings.
  # A missing reading or an unavailable provider is 'unknown': warn, never block.
  # Reserve5h / ReserveWeek (orchestrator reserve, 0 = off): workers sharing OrchestratorQuota ('claude',
  # 'agy:gemini_', or 'agy:claude_gpt_') are also blocked once a window passes them.
  param([string]$Agent, [string]$Model, $Quota, [double]$Threshold, [double]$Reserve5h = 0, [double]$ReserveWeek = 0, [string]$OrchestratorQuota = 'codex')
  $r = [ordered]@{ state = 'none'; problems = @(); warnings = @() }
  $prov = Get-QuotaProvider $Agent
  if (-not $prov) { return [pscustomobject]$r }
  $entry = $null
  if ($Quota) { $entry = @(Get-Prop $Quota 'providers') | Where-Object { $_ -and (Get-Prop $_ 'provider') -eq $prov } | Select-Object -First 1 }
  $wins = @(@(Get-Prop $entry 'windows') | Where-Object { $_ })
  $family = ''
  $poolKey = $prov
  if ($prov -eq 'agy') {
    $prefix = if ($Model -match '(?i)gemini') { 'gemini_' } else { 'claude_gpt_' }
    $family = " ($prefix* windows)"
    $poolKey = "agy:$prefix"
    $wins = @($wins | Where-Object { ([string](Get-Prop $_ 'id')).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) })
  }
  $wins = @($wins | Where-Object { $null -ne (Get-Prop $_ 'percentRemaining') })
  if (-not $wins.Count) {
    $why = if (-not $Quota) { 'no quota reading' } elseif (-not $entry) { 'provider not in the reading' } else { [string](Get-Prop (Get-Prop $entry 'state') 'error') }
    if (-not $why) { $why = 'no usable windows' }
    $r.state = 'unknown'
    $r.warnings += "quota for '$prov'$family is unknown ($why); not blocking $Agent"
    return [pscustomobject]$r
  }
  $r.state = 'ok'
  foreach ($w in $wins) {
    $used = [Math]::Round(100 - [double](Get-Prop $w 'percentRemaining'), 1)
    if ($used -ge $Threshold) {
      $r.state = 'blocked'
      $r.problems += "quota: provider '$prov' window '$(Get-Prop $w 'id')' is at $used% used (skip_used_pct $Threshold) for $Agent"
    } elseif ($OrchestratorQuota -and $poolKey -eq $OrchestratorQuota) {
      $id = [string](Get-Prop $w 'id')
      $short = ($id -match '(?i)5h|five_hour') -or ([string](Get-Prop $w 'kind') -eq 'session')
      $limit = if ($short) { $Reserve5h } else { $ReserveWeek }
      if ($limit -gt 0 -and $used -ge $limit) {
        $r.state = 'blocked'
        $r.problems += "quota: $poolKey window '$id' is at $used% used, past the orchestrator reserve ($limit%); use another provider or pool for $Agent"
      }
    }
  }
  return [pscustomobject]$r
}

function Get-ClaudeWorkerArgs([string]$Model, [string[]]$Checks, [string]$Effort = '', [string]$Type = '') {
  # Arguments for a claude-* worker: lean on purpose. No Skill tool, no slash commands, no MCP servers
  # (--strict-mcp-config with no config also keeps the user's claude.ai connectors away from workers).
  # Re-measured 2026-11-27 (docs/PLUGIN_EVAL.md): skills/plugins on made every worker call cost more
  # with no quality gain. Specialist knowledge goes to the orchestrator's sub-agents (.claude/agents/).
  # With checks: Bash is added and only those exact commands are allowed.
  $c = @($Checks | Where-Object { $_ })
  $tools = 'Read,Edit,Write,Glob,Grep'
  if ($c.Count) { $tools += ',Bash' }
  # Frontend (quality first, user decision 2026-11-27): Skill tool and slash commands on, so the ONE design skill
  # enabled for the target project (install-plugins.ps1 -Enable) works in the worker. MCP stays off.
  if ($Type -eq 'frontend') { $tools += ',Skill' }
  $a = @('-p', '--model', $Model, '--output-format', 'json', '--permission-mode', 'acceptEdits', '--no-session-persistence', '--tools', $tools)
  # Effort from dynamic routing (scripts/route.mjs, orchestra/candidates.json); omitted = the model's default.
  if ($Effort) { $a += @('--effort', $Effort) }
  if ($c.Count) { $a += '--allowedTools'; $a += @($c | ForEach-Object { "Bash($_)" }) }
  if ($Type -ne 'frontend') { $a += '--disable-slash-commands' }
  $a += '--strict-mcp-config'
  return , $a
}

function Get-HeadroomProxy([string]$RoutingFile, [int]$Port = 8787, [int]$WaitSec = 90) {
  # Headroom compression proxy for Claude and Codex workers only (never interactive sessions:
  # a proxied session loses Remote Control). Enabled by 'headroom_workers: true' in routing.yaml.
  # Starts 'headroom proxy' with telemetry and update checks off if it is not running.
  # Returns the base URL, or '' when disabled, not installed or not ready (workers then run direct).
  if ($env:ORCH_TOOLS_DIR) { return '' }   # tests run stub agents; never start a real proxy there
  if (-not (Test-Path $RoutingFile)) { return '' }
  if (-not ([IO.File]::ReadAllText($RoutingFile) -match '(?m)^headroom_workers:\s*true')) { return '' }
  $url = "http://127.0.0.1:$Port"
  $ready = { try { (Invoke-WebRequest -UseBasicParsing "$url/readyz" -TimeoutSec 3).StatusCode -eq 200 } catch { $false } }
  if (& $ready) { return $url }
  $exe = Get-Command headroom -ErrorAction SilentlyContinue
  if (-not $exe) { Write-Host 'note: headroom not installed; workers run without the proxy'; return '' }
  $saved = @{}
  foreach ($k in 'HEADROOM_BEACON', 'HEADROOM_TELEMETRY', 'HEADROOM_UPDATE_CHECK', 'DO_NOT_TRACK') { $saved[$k] = [Environment]::GetEnvironmentVariable($k) }
  $env:HEADROOM_BEACON = 'off'; $env:HEADROOM_TELEMETRY = 'off'; $env:HEADROOM_UPDATE_CHECK = 'off'; $env:DO_NOT_TRACK = '1'
  try { Start-Process -FilePath $exe.Source -ArgumentList @('proxy', '--host', '127.0.0.1', '--port', "$Port") -WindowStyle Hidden | Out-Null }
  finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
  for ($i = 0; $i -lt $WaitSec; $i += 3) { Start-Sleep -Seconds 3; if (& $ready) { return $url } }
  Write-Host "note: headroom proxy not ready after ${WaitSec}s; workers run without it"
  return ''
}

function Test-WorkerChecks($Subtask) {
  # A subtask's optional checks must be single plain commands. Returns a list of problems.
  $why = @()
  $checks = Get-Prop $Subtask 'checks'
  if ($null -eq $checks) { return $why }
  $id = [string]$Subtask.id
  $agent = [string](Get-Prop $Subtask 'agent')
  if (@($checks).Count -and $agent -and $agent -notin @('auto', 'codex') -and $agent -notlike 'claude-*') {
    $why += "subtask '$id' needs a shell-capable Codex or Claude worker to run checks"
  }
  foreach ($c in @($checks)) {
    $s = [string]$c
    # Shell operators, substitution and newlines; also quotes (PS 5.1 splits them in native args) and * (a wildcard rule).
    if (-not $s.Trim()) { $why += "subtask '$id' has an empty checks entry" }
    # ( ) and , would close the Bash(...) allow-list entry and inject another tool rule.
    elseif ($s -match '[&|;<>`"*(),\r\n]' -or $s.Contains('$(')) { $why += "subtask '$id' checks entry '$s' contains a forbidden character" }
    # Workers share one checkout and must not run git at all (the orchestrator commits).
    elseif ($s.TrimStart() -match '^(?i)(git|rm|del|remove-item)(\s|$)') { $why += "subtask '$id' checks entry '$s' starts with a forbidden command" }
  }
  return $why
}

function Write-FileAtomic([string]$Path, [string]$Text) {
  $tmp = "$Path.tmp-$PID"
  [IO.File]::WriteAllText($tmp, $Text, $script:Utf8NoBom)
  Move-Item -Force $tmp $Path
}


function Add-OrchestraLog([string]$OrchDir, $Entry) {
  # Append one JSON line to <orchestra dir>/log.jsonl (accept, commit, note lines; dispatch and review
  # write their own). scripts/agent-stats.mjs joins them per task to report accepted results.
  $p = Join-Path $OrchDir 'log.jsonl'
  [IO.File]::AppendAllText($p, (($Entry | ConvertTo-Json -Compress -Depth 6) + "`n"), $script:Utf8NoBom)
}

# ---- Worktrees for parallel writers (Codex review, adopted 2026-11-27). One worker runs in plan.repo;
# ---- when a batch runs more than one worker at a time, each gets its own worktree and branch
# ---- orch/<run>/<id> at plan.repo's HEAD, and commit.ps1 cherry-picks its commit onto plan.repo's branch.
function Get-WorktreePath([string]$Repo, [string]$Run, [string]$Id) {
  # Sibling folder <repo>-worktrees\<run>\<id>, never inside the repository.
  return (Join-Path (Split-Path $Repo -Parent) ("{0}-worktrees\{1}\{2}" -f (Split-Path $Repo -Leaf), $Run, $Id))
}

function Get-WorkerBranch([string]$Run, [string]$Id) { return "orch/$Run/$Id" }

function Get-WorkerCheckout([string]$OrchDir, [string]$Repo, [string]$Id) {
  # Where a subtask's last attempt ran: its worktree (results/<id>.json 'checkout') or plan.repo.
  $f = Join-Path $OrchDir "results\$Id.json"
  if (Test-Path $f) {
    try {
      $r = [IO.File]::ReadAllText($f, $script:Utf8NoBom) | ConvertFrom-Json
      $c = [string](Get-Prop $r 'checkout')
      if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path }
    } catch { }
  }
  return $Repo
}

function New-WorkerWorktree([string]$Repo, [string]$Path, [string]$Branch) {
  # Fresh worktree at the checkout's HEAD on its own branch. Returns '' on success, else the reason.
  # A leftover worktree with uncommitted changes is never thrown away here (commit.ps1 -Discard does that).
  $ErrorActionPreference = 'Continue'
  if (Test-Path $Path) {
    $c = Get-RepoChanges $Path
    if ($c.ok -and $c.paths.Count) { return "worktree $Path still has changes from an earlier attempt; run commit.ps1 -Discard first" }
    & git -C $Repo worktree remove --force $Path 2>&1 | Out-Null
  }
  & git -C $Repo worktree prune 2>&1 | Out-Null
  New-Item -ItemType Directory -Force (Split-Path $Path -Parent) | Out-Null
  $out = & git -C $Repo worktree add -f -B $Branch $Path HEAD 2>&1
  if ($LASTEXITCODE -ne 0) { return "git worktree add failed for ${Path}: $(($out | Out-String).Trim())" }
  return ''
}

function Remove-WorkerWorktree([string]$Repo, [string]$Path, [string]$Branch) {
  $ErrorActionPreference = 'Continue'
  if ($Path -and (Test-Path $Path)) { & git -C $Repo worktree remove --force $Path 2>&1 | Out-Null }
  & git -C $Repo worktree prune 2>&1 | Out-Null
  if ($Branch) { & git -C $Repo branch -D $Branch 2>&1 | Out-Null }
}

function Get-WorktreeAttribution {
  # After a batch in worktree mode: each worker's changes are in its own worktree, so a change outside its
  # files list (or a commit it made) fails only that worker. Returns byId and unownedById.
  param($Work, [string]$BaseHead)
  $byId = @{}; $unownedById = @{}
  foreach ($w in $Work) {
    $byId[$w.id] = @(); $unownedById[$w.id] = @()
    $c = Get-RepoChanges $w.checkout
    if (-not $c.ok) { $unownedById[$w.id] += "<git status failed in $($w.checkout)>"; continue }
    foreach ($p in $c.paths) { if (Test-PathOwned $p $w.files) { $byId[$w.id] += $p } else { $unownedById[$w.id] += $p } }
    $h = Get-RepoHead $w.checkout
    if ($h -ne $BaseHead) { $unownedById[$w.id] += "<HEAD moved from $BaseHead to $h; workers must not run git>" }
  }
  return [pscustomobject]@{ byId = $byId; unownedById = $unownedById }
}

# Retire finished orchestra worker sessions in Codex, agy and Copilot (scripts/retire-sessions.mjs), so
# their session lists stay clean. Never fails the caller. ORCH_RETIRE_SESSIONS=0 turns it off (tests do).
function Invoke-RetireSessions([int]$MinAgeMin = 10) {
  if ($env:ORCH_RETIRE_SESSIONS -eq '0') { return }
  try {
    $js = Join-Path (Split-Path -Parent $PSScriptRoot) 'retire-sessions.mjs'
    $last = & node $js --apply --only agy,copilot --min-age $MinAgeMin 2>&1 | Select-Object -Last 1
    if ($last) { Write-Host "sessions: $last" }
  } catch { }
}
