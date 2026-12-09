$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK not found' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed' }
