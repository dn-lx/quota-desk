$bundledNode = Join-Path $PSScriptRoot '../runtime/node.exe'
$bundledReader = Join-Path $PSScriptRoot '../runtime/node_modules/quota-axi/dist/bin/quota-axi.js'
function Get-QuotaDeskTools {
    . "$PSScriptRoot/../scripts/lib/orchestra.ps1"
    Set-OrchestraPath
    [pscustomobject]@{
        Reader = [bool]((Test-Path -LiteralPath $bundledNode) -and (Test-Path -LiteralPath $bundledReader)) -or
            [bool](Get-Command quota-axi -ErrorAction SilentlyContinue)
        Antigravity = [bool](Get-Command agy -ErrorAction SilentlyContinue)
    }
}
