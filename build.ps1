# Builds Car Radio and its release zip.
#   .\build.ps1            build CarRadioToast.exe and carradio-toast.dll into files\, then make
#                          dist\CarRadio-<version>.zip (the version is read from README-Car-Radio.txt)
#   .\build.ps1 -NoZip     build only (files\ is then ready to install from: Install Car Radio.cmd)
# Needs the .NET 8 SDK and Rust (rustup, with the x86_64-pc-windows-msvc target).
param([switch]$NoZip)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$mods = Join-Path $root 'files\mods'

# The readme travels in the package too.
Copy-Item (Join-Path $root 'README-Car-Radio.txt') (Join-Path $mods 'README-Car-Radio.txt') -Force

# 1. The toast app: song cards, radio stations, keeping Spotify going (C#, WPF).
Write-Host '== CarRadioToast.exe'
$toastOut = Join-Path $mods 'car-radio-toast'
dotnet publish (Join-Path $root 'src\toast\CarRadioToast.csproj') -c Release -o $toastOut --nologo -v quiet
if ($LASTEXITCODE) { throw 'dotnet publish failed' }
Get-ChildItem $toastOut -File | Where-Object Name -ne 'CarRadioToast.exe' | Remove-Item -Force

# 2. The loader the game loads from its mods folder: it only starts the toast app (Rust).
Write-Host '== carradio-toast.dll'
# Rust's msvc toolchain links with Visual Studio's link.exe and the Windows SDK; without the SDK,
# its gnu toolchain (rustup toolchain install stable-x86_64-pc-windows-gnu) links by itself.
# Git Bash's own "link" must never stand in for link.exe.
$env:Path = ($env:Path -split ';' | Where-Object { $_ -notmatch '\\Git\\(usr|mingw64)\\bin' }) -join ';'
$sdk = Test-Path (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Lib\*\um\x64\kernel32.lib')
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = if (Test-Path $vswhere) { & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
$target = if ($sdk -and $vs) { 'x86_64-pc-windows-msvc' } else { 'x86_64-pc-windows-gnu' }
if ($target -like '*msvc' -and -not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
    cmd /c "`"$(Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat')`" >nul && set" | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { Set-Item "env:$($Matches[1])" $Matches[2] } }
}
Write-Host "   ($target)"
Push-Location (Join-Path $root 'src\toast-loader')
try {
    if ($target -like '*gnu') { cargo +stable-x86_64-pc-windows-gnu build --release --quiet --target $target }
    else { cargo build --release --quiet --target $target }
    if ($LASTEXITCODE) { throw 'cargo build failed' }
} finally { Pop-Location }
Copy-Item (Join-Path $root "src\toast-loader\target\$target\release\carradio_toast.dll") (Join-Path $mods 'carradio-toast.dll') -Force

if ($NoZip) { Write-Host 'Built into files\.'; return }

# 3. The release: what a player unzips.
$readme = Get-Content (Join-Path $root 'README-Car-Radio.txt') -TotalCount 1
$version = if ($readme -match 'version\s+([\d.]+)') { $Matches[1] } else { 'dev' }
$name = "CarRadio-$version"
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist $name
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
foreach ($p in 'Install Car Radio.cmd', 'install.ps1', 'README-Car-Radio.txt', 'files') { Copy-Item (Join-Path $root $p) $stage -Recurse }
# The sources ride along, as before (no build output).
New-Item -ItemType Directory -Force (Join-Path $stage 'src\toast'), (Join-Path $stage 'src\toast-loader') | Out-Null
Copy-Item (Join-Path $root 'src\toast\*') (Join-Path $stage 'src\toast') -Include *.cs, *.csproj, app.manifest
foreach ($p in 'Cargo.toml', 'Cargo.lock', '.cargo', 'src') { Copy-Item (Join-Path $root "src\toast-loader\$p") (Join-Path $stage 'src\toast-loader') -Recurse }
$zip = "$stage.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $stage -DestinationPath $zip
Write-Host ("{0}  {1:N1} MB  SHA-256 {2}" -f $zip, ((Get-Item $zip).Length / 1MB), (Get-FileHash $zip).Hash)
