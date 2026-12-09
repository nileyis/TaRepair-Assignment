$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK not found' }
$originalMain = Get-Content lib/main.dart -Raw
$originalPubspec = Get-Content pubspec.yaml -Raw
flutter create --platforms=android --project-name tarepair --org my.edu.tarepair --no-pub .
if ($LASTEXITCODE -ne 0) { throw 'Flutter create failed' }
Set-Content lib/main.dart $originalMain -Encoding utf8
Set-Content pubspec.yaml $originalPubspec -Encoding utf8
$manifest = 'android/app/src/main/AndroidManifest.xml'
$content = Get-Content $manifest -Raw
if ($content -notmatch 'android.permission.INTERNET') {
  $replacement = '<uses-permission android:name="android.permission.INTERNET" />' + [Environment]::NewLine + '    <application'
  $content = $content -replace '<application', $replacement
}
$content = $content -replace 'android:label="tarepair"', 'android:label="TARepair"'
Set-Content $manifest $content -Encoding utf8
if (Test-Path test/widget_test.dart) { Remove-Item test/widget_test.dart }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed' }
