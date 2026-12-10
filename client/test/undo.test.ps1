$ErrorActionPreference = 'Stop'
$file = Join-Path $PSScriptRoot '../premium/premium.ps1'
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$errors)
if ($errors.Count) { throw ($errors -join "`n") }
$functions = 'Write-State', 'Set-Network', 'Restore-DnsUndo', 'Invoke-Undo'
foreach ($name in $functions) {
    $def = $ast.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true)
    if (-not $def) { throw "Missing function $name" }
    . ([scriptblock]::Create($def.Extent.Text))
}

$script:StateFile = [IO.Path]::Combine([IO.Path]::GetTempPath(), "d01i-undo-$([guid]::NewGuid()).json")
try {
    $script:State = @{ Version=1 }
    Write-State
    $script:State.Version = 2
    Write-State
    $saved = Get-Content -LiteralPath $script:StateFile -Raw | ConvertFrom-Json
    if ($saved.Version -ne 2) { throw 'Expected the new state to replace the previous state.' }
} finally {
    Remove-Item -LiteralPath $script:StateFile -Force -ErrorAction SilentlyContinue
}

function Assert-Backup {}
function Write-Step($message) {}
function Write-Ok($message) {}
function Write-Warn($message) {}
function Add-Applied($name) {}
function Set-Reg($Path,$Name,$Value,$Type) {}
function Get-ChildItem($Path,$LiteralPath,$Filter,$ErrorAction) {}
function Write-State {
    $script:SavedAdapters = @($script:State.NetUndo | ForEach-Object Name)
}
function Get-NetAdapter([switch]$Physical,$ErrorAction) {
    [pscustomobject]@{ Name='LAN'; Status='Up' }
    [pscustomobject]@{ Name='WiFi'; Status='Up' }
}
function Get-NetAdapterRsc($Name,$ErrorAction) {
    [pscustomobject]@{ IPv4Enabled=$true; IPv6Enabled=($Name -eq 'WiFi') }
}
function Disable-NetAdapterRsc($Name,[switch]$IPv4,[switch]$IPv6,$ErrorAction) {
    if ($script:SavedAdapters -notcontains $Name) { throw "Adapter changed without a snapshot: $Name" }
    $script:TouchedAdapters += $Name
}

$script:State = @{ NetUndo=@(); DnsUndo=@() }
$script:TouchedAdapters = @()
Set-Network
Set-Network
if (($script:State.NetUndo.Name -join ',') -ne 'LAN,WiFi' -or ($script:TouchedAdapters -join ',') -ne 'LAN,WiFi,LAN,WiFi') {
    throw 'Expected one snapshot per adapter and both adapters changed on each run.'
}
if ($script:State.NetUndo[0].RscIPv6 -or -not $script:State.NetUndo[1].RscIPv6) {
    throw 'Expected independent IPv6 snapshots.'
}

function Set-DnsClientServerAddress($InterfaceIndex,$ServerAddresses,$ErrorAction) {
    if ($InterfaceIndex -eq 1) { throw 'Mock DNS write failed' }
    $script:RestoredDns += $InterfaceIndex
}
function Read-YesNo($message) { $message -like 'NA PEWNO*' }
function Get-ScheduledTask($ErrorAction) {}
function Join-Path($Path,$ChildPath) { [IO.Path]::Combine($PSScriptRoot, $ChildPath) }
function Restore-RegistryUndo {}
function Restore-CreatedRegistryKeys {}
function Restore-ServiceUndo {}
function Restore-TaskUndo {}
function Restore-NetUndo {}
function Restore-FileUndo {}
function Restore-Bcd {}
function Restore-PowerUndo {}
$script:RestoredDns = @()
$script:State.DnsUndo = @(
    [pscustomobject]@{ IfIndex=1; InterfaceAlias='LAN'; ServerAddresses=@('192.0.2.1'); Dhcp=$false },
    [pscustomobject]@{ IfIndex=2; InterfaceAlias='WiFi'; ServerAddresses=@('192.0.2.2'); Dhcp=$false }
)
$dnsErrors = @(Restore-DnsUndo 2>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
if ($dnsErrors.Count -ne 1 -or $script:RestoredDns -notcontains 2) {
    throw 'Expected one reported error and the second adapter to be restored.'
}
$script:State.LastBackupDir = $PSScriptRoot
$script:RestoredDns = @()
Invoke-Undo
if ($script:State.DnsUndo.Count -ne 2 -or $script:RestoredDns -notcontains 2) {
    throw 'Expected undo to retain state after a partial DNS restore.'
}
Write-Host 'Network snapshot and partial undo tests passed.'
