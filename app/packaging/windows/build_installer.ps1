# Builds the Windows app and its installer: build\SmolFlock-<version>-Setup.exe
#
# Needs Flutter, Visual Studio with the C++ workload, and Inno Setup 7.
param([string]$Iscc = "$env:ProgramFiles\Inno Setup 7\ISCC.exe")
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

Set-Location (Join-Path $PSScriptRoot '..\..')
$version = (Select-String -Path pubspec.yaml -Pattern '^version: ([0-9.]+)').Matches[0].Groups[1].Value
flutter build windows --release
$release = Resolve-Path 'build\windows\x64\runner\Release'

# The Microsoft C++ runtime, so that the app also starts on a fresh Windows.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
    Sort-Object FullName | Select-Object -Last 1
foreach ($dll in 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item (Join-Path $crt.FullName $dll) $release
}

& $Iscc "/DAppVersion=$version" "/DSourceDir=$release" (Join-Path $PSScriptRoot 'smolflock.iss')
Write-Output "build\SmolFlock-$version-Setup.exe"
