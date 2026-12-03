# Run this YOURSELF from PowerShell after installing Flutter.
# Generates only the platform scaffold. Never builds or analyzes.
[CmdletBinding()]
param([string]$Platforms = 'android,ios')
$ErrorActionPreference = 'Stop'
$appRoot = Split-Path -Parent $PSScriptRoot
$backupPath = Join-Path $appRoot ('.bootstrap-' + [guid]::NewGuid().ToString('N'))
$pathsToPreserve = @(
    'lib', 'pubspec.yaml', 'analysis_options.yaml', 'README.md',
    'android/settings.gradle.kts',
    'android/build.gradle.kts',
    'android/gradle.properties',
    'android/gradle/wrapper/gradle-wrapper.properties',
    'android/app/build.gradle.kts',
    'android/app/src/main/AndroidManifest.xml', 'ios/Runner/Info.plist',
    'android/app/src/main/kotlin/com/smartsocket/smart_socket/MainActivity.kt',
    'assets/branding',
    'android/app/src/main/res/mipmap-mdpi',
    'android/app/src/main/res/mipmap-hdpi',
    'android/app/src/main/res/mipmap-xhdpi',
    'android/app/src/main/res/mipmap-xxhdpi',
    'android/app/src/main/res/mipmap-xxxhdpi',
    'android/app/src/main/res/mipmap-anydpi-v26',
    'android/app/src/main/res/drawable/ic_launcher_foreground.xml',
    'android/app/src/main/res/values/launcher_colors.xml',
    'android/app/src/main/res/values/launcher_strings.xml',
    'ios/Runner/Assets.xcassets/AppIcon.appiconset'
)
$flutterCommand = Get-Command flutter -ErrorAction Stop
New-Item -ItemType Directory -Path $backupPath | Out-Null
foreach ($relativePath in $pathsToPreserve) {
    $sourcePath = Join-Path $appRoot $relativePath
    if (Test-Path -LiteralPath $sourcePath) {
        $savedPath = Join-Path $backupPath $relativePath
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $savedPath) | Out-Null
        Copy-Item -LiteralPath $sourcePath -Destination $savedPath -Recurse -Force
    }
}
Push-Location -LiteralPath $appRoot
try {
    & $flutterCommand.Source create --empty --no-pub --project-name smart_socket --org com.smartsocket --platforms $Platforms .
    if ($LASTEXITCODE -ne 0) { throw 'flutter create failed. Original sources will be restored.' }
}
finally {
    foreach ($relativePath in $pathsToPreserve) {
        $savedPath = Join-Path $backupPath $relativePath
        if (Test-Path -LiteralPath $savedPath) {
            $destinationPath = Join-Path $appRoot $relativePath
            if (Test-Path -LiteralPath $savedPath -PathType Container) {
                New-Item -ItemType Directory -Force -Path $destinationPath | Out-Null
                Get-ChildItem -LiteralPath $savedPath -Force | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination $destinationPath -Recurse -Force
                }
            } else {
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destinationPath) | Out-Null
                Copy-Item -LiteralPath $savedPath -Destination $destinationPath -Force
            }
        }
    }
    Pop-Location
}
# The current shared_preferences Android backend requires Android API 24+.
$gradleKts = Join-Path $appRoot 'android/app/build.gradle.kts'
$gradleGroovy = Join-Path $appRoot 'android/app/build.gradle'
if (Test-Path -LiteralPath $gradleKts) {
    $gradleText = Get-Content -LiteralPath $gradleKts -Raw
    $gradleText = $gradleText -replace 'minSdk\s*=\s*flutter.minSdkVersion', 'minSdk = 24'
    Set-Content -LiteralPath $gradleKts -Value $gradleText -Encoding utf8
} elseif (Test-Path -LiteralPath $gradleGroovy) {
    $gradleText = Get-Content -LiteralPath $gradleGroovy -Raw
    $gradleText = $gradleText -replace 'minSdkVersion\s+flutter.minSdkVersion', 'minSdkVersion 24'
    Set-Content -LiteralPath $gradleGroovy -Value $gradleText -Encoding utf8
}
Write-Host 'Platform scaffold ready. Sources restored. No build or analysis was run.'
Write-Host 'Next command (run yourself): flutter pub get'
Write-Host "Source backup kept at: $backupPath"



