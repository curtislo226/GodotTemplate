# build_kit: build this project locally (same code path as CI).
#   ./build.ps1                  build every target in build.cfg (runs the tests first)
#   ./build.ps1 -Target web      only the web build (also: windows, macos, android; ios only on a Mac: build.sh)
#   ./build.ps1 -SkipTests       skip the tests
#   ./build.ps1 -Check           only check build.cfg and export_presets.cfg
#   ./build.ps1 -TestsOnly       only run the tests
#   ./build.ps1 -DebugBuild      debug export (Windows build keeps a console; Android uses the debug keystore)
#   ./build.ps1 -Target android -DebugBuild -DeviceTest
#                                build, adb install to the running emulator/phone, run the build.cfg [device_test] steps,
#                                judge the logcat test count (exit 0 pass, 1 fail). -Device <serial> picks one device.
# Godot is found by: -Godot, else $env:GODOT_BIN, else the build.cfg godot_version
# under $env:GODOT_HOME (default: the folder that holds this project), else "godot" on PATH.
# Keep this file ASCII only (Windows PowerShell 5.1 reads it in the system code page).
param(
    [string]$Godot = "",
    [ValidateSet("all", "web", "windows", "macos", "android", "ios")]
    [string]$Target = "all",
    [switch]$SkipTests,
    [switch]$TestsOnly,
    [switch]$Check,
    [switch]$DebugBuild,
    [switch]$DeviceTest,
    [string]$Device = ""
)

function Find-Godot {
    if ($Godot) { return $Godot }
    if ($env:GODOT_BIN -and (Test-Path -LiteralPath $env:GODOT_BIN -PathType Leaf)) { return $env:GODOT_BIN }
    $cfg = Join-Path $PSScriptRoot "build.cfg"
    $version = ""
    if (Test-Path -LiteralPath $cfg) {
        $match = Select-String -LiteralPath $cfg -Pattern '^\s*godot_version\s*=\s*"([^"]*)"' | Select-Object -First 1
        if ($match) { $version = $match.Matches[0].Groups[1].Value }
    }
    if ($version) {
        $root = if ($env:GODOT_HOME) { $env:GODOT_HOME } else { Split-Path -Parent $PSScriptRoot }
        $candidates = Get-ChildItem -LiteralPath $root -Filter ("Godot_v{0}_win64*" -f $version) -ErrorAction SilentlyContinue
        foreach ($item in $candidates) {
            if ($item.PSIsContainer) {
                $console = Get-ChildItem -LiteralPath $item.FullName -Recurse -Depth 2 -Filter "*_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($console) { return $console.FullName }
            } elseif ($item.Name -like "*_console.exe") {
                return $item.FullName
            }
        }
        Write-Host ("Godot {0} (build.cfg godot_version) not found under {1}: unzip Godot_v{0}_win64 there, or set GODOT_BIN / GODOT_HOME." -f $version, $root)
        return $null
    }
    $found = Get-Command "godot" -ErrorAction SilentlyContinue
    if ($found) { return $found.Source }
    return $null
}

$exe = Find-Godot
if (-not $exe) {
    Write-Host "Godot executable not found. Set GODOT_BIN, set GODOT_HOME, or pass -Godot <path>."
    exit 2
}
Write-Host "Using $exe"

function Test-BuildKitImported {
    $cache = Join-Path $PSScriptRoot ".godot/global_script_class_cache.cfg"
    return (Test-Path -LiteralPath $cache) -and (Select-String -LiteralPath $cache -Pattern "BuildPipeline" -Quiet)
}

# Every build imports first: -s scripts only see class_name and assets the last import registered (ADR-0006).
Write-Host "Importing the project..."
& $exe --headless --path $PSScriptRoot --import *> $null
if (-not (Test-BuildKitImported)) {
    & $exe --headless --path $PSScriptRoot --import *> $null
}

$buildArgs = @()
if ($Target -ne "all") { $buildArgs += "--target=$Target" }
if ($SkipTests) { $buildArgs += "--skip-tests" }
if ($TestsOnly) { $buildArgs += "--tests-only" }
if ($Check) { $buildArgs += "--check" }
if ($DebugBuild) { $buildArgs += "--debug" }
if ($DeviceTest) { $buildArgs += "--device-test" }
if ($Device) { $buildArgs += "--device=$Device" }

& $exe --headless --path $PSScriptRoot -s res://addons/build_kit/tools/build.gd -- @buildArgs
exit $LASTEXITCODE
