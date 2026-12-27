param([string]$Godot = $env:GODOT)

$ErrorActionPreference = 'Stop'
if (!$Godot) { $Godot = 'godot' }
$path = (Get-Command -Name $Godot -CommandType Application | Select-Object -First 1).Source
$version = & $path --version
if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.8(\.[0-9]+)?\.stable\.') {
    throw "Expected Godot 4.8 stable. Check -Godot or GODOT. Found '$version' at $path"
}
$path
