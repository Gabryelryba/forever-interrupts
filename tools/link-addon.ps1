<#
.SYNOPSIS
    Liga a pasta do addon deste repositório à pasta de AddOns do WoW Forever (junction),
    para testar mudanças no jogo só com /reload.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1
    powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1 -AddOnsPath "D:\WoW\_forever_\Interface\AddOns"
    powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1 -Remove
#>
param(
    [string]$AddOnsPath = "C:\Games\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$Remove
)

$ErrorActionPreference = "Stop"
$source = Join-Path (Split-Path -Parent $PSScriptRoot) "ForeverInterrupts"
$target = Join-Path $AddOnsPath "ForeverInterrupts"

if (-not (Test-Path $AddOnsPath)) {
    throw "Pasta de AddOns não encontrada: $AddOnsPath (use -AddOnsPath)."
}

$existing = Get-Item $target -ErrorAction SilentlyContinue
$isLink = $existing -and ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)

if ($Remove) {
    if (-not $existing) { Write-Host "Nada a remover em $target."; exit 0 }
    if (-not $isLink) { throw "$target é uma pasta real, não um link. Remova manualmente se for o caso." }
    # Remove só o link; o conteúdo do repositório não é tocado.
    [IO.Directory]::Delete($target)
    Write-Host "Link removido: $target"
    exit 0
}

if ($existing) {
    if (-not $isLink) {
        throw "$target já existe e é uma pasta real. Mova ou apague essa cópia antes de criar o link."
    }
    if ($existing.Target -and ((Resolve-Path $existing.Target).Path -eq (Resolve-Path $source).Path)) {
        Write-Host "Link já aponta para o repositório: $target -> $source"
        exit 0
    }
    throw "$target já é um link para outro lugar ($($existing.Target)). Use -Remove antes."
}

New-Item -ItemType Junction -Path $target -Target $source | Out-Null
Write-Host "Link criado: $target -> $source"
Write-Host "No jogo, use /reload para carregar as mudanças."
