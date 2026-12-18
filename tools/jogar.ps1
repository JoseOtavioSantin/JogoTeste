# Abre o Expedicao: acha o Godot 4, prepara o jogo na primeira vez e abre.
# Chamado pelo "Jogar Expedicao.bat" (na pasta do jogo).
$ErrorActionPreference = "SilentlyContinue"
$game = Split-Path -Parent $PSScriptRoot
$saved = Join-Path $game "godot_caminho.txt"
$godot = $null

function Find-Godot([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return $null }
    Get-ChildItem -LiteralPath $dir -Filter "Godot_v4*_win64.exe" -File |
        Where-Object { $_.Name -notlike "*console*" } |
        Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}

if (Test-Path -LiteralPath $saved) {
    $godot = (Get-Content -LiteralPath $saved -Encoding UTF8 | Select-Object -First 1)
    if (-not $godot -or -not (Test-Path -LiteralPath $godot)) { $godot = $null }
}
if (-not $godot) {
    $places = @($game, (Split-Path -Parent $game),
        [Environment]::GetFolderPath("Desktop"),
        (Join-Path $env:USERPROFILE "Downloads"),
        (Join-Path $env:USERPROFILE "Desktop"), $env:OneDrive)
    foreach ($p in $places) { if (-not $godot) { $godot = Find-Godot $p } }
}
if (-not $godot) {
    Write-Host "Procurando o Godot no computador, aguarde..."
    $godot = Get-ChildItem -LiteralPath $env:USERPROFILE -Recurse -Filter "Godot_v4*_win64.exe" -File |
        Where-Object { $_.Name -notlike "*console*" } | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $godot) {
    Write-Host ""
    Write-Host " Nao achei o Godot 4.8."
    Write-Host " Baixe em https://godotengine.org/download/windows/ e coloque o arquivo"
    Write-Host " Godot_v4.8-stable_win64.exe nesta pasta ou na Area de Trabalho."
    Write-Host ""
    Read-Host "Aperte Enter para fechar"
    exit 1
}
Set-Content -LiteralPath $saved -Value $godot -Encoding UTF8

# Primeira vez (ou pasta nova): prepara as imagens do jogo.
if (-not (Test-Path -LiteralPath (Join-Path $game ".godot\imported"))) {
    Write-Host ""
    Write-Host " Preparando o jogo pela primeira vez. Isso pode levar alguns minutos..."
    Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", "`"$game`"", "--import") -Wait -WindowStyle Hidden
}
Start-Process -FilePath $godot -ArgumentList @("--path", "`"$game`"")
