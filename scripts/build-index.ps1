$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$toolUrl = 'https://github.com/pl4nty/winget-pkgs-selfhost/releases/download/v1.29.240/AppInstallerCLIE2ETests.zip'
$toolHash = '839f48771e92b2ba48798ddc92b2c4ea443806760062f3f413043cb2040945d4'
$archive = Join-Path $env:RUNNER_TEMP 'index-tool.zip'
$toolDirectory = Join-Path $env:RUNNER_TEMP 'index-tool'
Invoke-WebRequest $toolUrl -OutFile $archive
if ((Get-FileHash $archive).Hash -ne $toolHash) {
    throw 'WinGet index tool checksum mismatch.'
}
Expand-Archive $archive $toolDirectory
$tool = Get-ChildItem $toolDirectory -Filter IndexCreationTool.exe -File -Recurse | Select-Object -First 1
if (!$tool) { throw 'WinGet index tool is missing.' }

$now = [DateTime]::UtcNow
$version = '{0}.{1}.{2}.{3}' -f $now.Year, $now.DayOfYear, ($now.Hour * 60 + $now.Minute), $now.Second
$manifestPath = Join-Path $env:RUNNER_TEMP 'AppxManifest.xml'
(Get-Content "$PSScriptRoot/AppxManifest.xml" -Raw).Replace('Version="1.0.0.0"', "Version=""$version""") |
    Set-Content $manifestPath

$output = Join-Path $PWD 'site'
$settings = Join-Path $env:RUNNER_TEMP 'source.json'
@{
    AppxManifest = $manifestPath
    WorkingDirectory = $output
    LocalManifests = @((Resolve-Path 'build/manifests').Path)
} | ConvertTo-Json | Set-Content $settings
& $tool.FullName -f $settings
if (!(Test-Path "$output/source.msix")) { throw 'WinGet source package is missing.' }
Copy-Item 'build/catalog.json', 'catalog.cer' $output
