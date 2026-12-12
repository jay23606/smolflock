# Installs the app like a user would, checks that it starts, and removes it.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..')
$setup = Get-ChildItem build\SmolFlock-*-Setup.exe | Select-Object -First 1
function Save-Screen($name) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $size = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $image = New-Object System.Drawing.Bitmap $size.Width, $size.Height
    [System.Drawing.Graphics]::FromImage($image).CopyFromScreen(0, 0, 0, 0, $image.Size)
    $image.Save((Join-Path (Get-Location) "build\windows-$name.png"))
}

$wizard = Start-Process $setup.FullName -ArgumentList '/CURRENTUSER' -PassThru
Start-Sleep 6
Save-Screen 'setup'
Get-Process | Where-Object { $_.ProcessName -like 'SmolFlock-*' } | Stop-Process -Force

$install = Start-Process $setup.FullName -PassThru -Wait `
    -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/CURRENTUSER'
if ($install.ExitCode -ne 0) { throw "The installer ended with $($install.ExitCode)" }
$folder = Join-Path $env:LOCALAPPDATA 'Programs\SmolFlock'
Get-ChildItem $folder | Format-Table Name, Length

$app = Start-Process (Join-Path $folder 'SmolFlock.exe') -PassThru
Start-Sleep 15
Save-Screen 'app'
if ($app.HasExited) { throw "The app stopped with $($app.ExitCode)" }
Stop-Process $app
Start-Sleep 2

$remove = Start-Process (Join-Path $folder 'unins000.exe') -PassThru -Wait -ArgumentList '/VERYSILENT'
Start-Sleep 3
if (Test-Path (Join-Path $folder 'SmolFlock.exe')) { throw 'The app was not removed' }
Write-Output 'Installed, started and removed.'
