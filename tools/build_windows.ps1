# The Midnight Show — сборка Windows-версии на вашей машине.
#
# Требуется: Godot 4.4 (не .NET) + Export Templates 4.4.
# Запуск из корня проекта:
#     powershell -ExecutionPolicy Bypass -File tools\build_windows.ps1
#
# Скрипт сам ищет Godot в PATH и в стандартных папках, импортирует проект,
# прогоняет автотесты и собирает TheMidnightShow.exe.

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $projectRoot

function Find-Godot {
    $candidates = @(
        "godot",
        "godot4",
        "C:\Program Files\Godot\godot.exe",
        "C:\Program Files\Godot\Godot_v4.4-stable_win64.exe",
        "$env:LOCALAPPDATA\Godot\godot.exe"
    )
    foreach ($c in $candidates) {
        try {
            $cmd = Get-Command $c -ErrorAction Stop
            return $cmd.Source
        } catch { }
        if (Test-Path $c) { return $c }
    }
    throw "Godot не найден. Положите godot.exe в PATH или укажите путь в переменной GODOT."
}

$godot = if ($env:GODOT) { $env:GODOT } else { Find-Godot }
Write-Host "Godot: $godot"

$buildDir = Join-Path $projectRoot "build\windows"
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null

Write-Host "1/4 Импорт ресурсов..."
& $godot --headless --path $projectRoot --import

Write-Host "2/4 Автотесты (мир, 12 камер, ИИ, сохранения, 5 ночей)..."
& $godot --headless --path $projectRoot -- --selftest
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Автотесты вернули код $LASTEXITCODE — смотрите вывод выше."
}

Write-Host "3/4 Экспорт Windows x86_64..."
$exe = Join-Path $buildDir "TheMidnightShow.exe"
& $godot --headless --path $projectRoot --export-release "Windows Desktop" $exe
if (-not (Test-Path $exe)) {
    throw "Экспорт не создал $exe. Проверьте, установлены ли Export Templates 4.4 (Editor → Manage Export Templates)."
}

Write-Host "4/4 Упаковка..."
$zip = Join-Path $projectRoot "TheMidnightShow-windows.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $buildDir "*") -DestinationPath $zip

Write-Host ""
Write-Host "Готово:"
Write-Host "  exe : $exe"
Write-Host "  zip : $zip"
