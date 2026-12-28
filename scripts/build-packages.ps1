$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$template = Get-Content "$PSScriptRoot/Editor.xml" -Raw
$sdk = Join-Path (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots').KitsRoot10 'bin'
$makeAppx = Get-ChildItem "$sdk\*\x64\makeappx.exe" | Sort-Object FullName -Descending | Select-Object -First 1
$packages = New-Item -ItemType Directory packages
$published = @{}
if ($env:GITHUB_REF -eq 'refs/heads/main') {
    $assets = gh api --paginate "repos/$env:GITHUB_REPOSITORY/releases?per_page=100" --jq '.[] | select(.draft == false) | .assets[] | [.browser_download_url,.digest] | @tsv'
    foreach ($asset in $assets) {
        $url, $digest = $asset -split "`t"
        if ($digest -match '^sha256:([0-9a-f]{64})$') { $published[$url] = $Matches[1] }
    }
}

$builds = Get-Content build/packages.json -Raw | ConvertFrom-Json
foreach ($build in $builds) {
    if ($published.ContainsKey($build.installer)) { continue }
    $file = $build.file
    $alias = $build.alias
    $zip = Join-Path $env:RUNNER_TEMP 'editor.zip'
    Invoke-WebRequest $build.url -OutFile $zip
    if ((Get-FileHash $zip).Hash -ne $build.sha256) { throw "ZIP checksum mismatch for $file" }
    $stage = Join-Path $env:RUNNER_TEMP "$file.stage"
    Expand-Archive $zip $stage
    if (!(Test-Path "$stage/$alias.exe" -PathType Leaf)) { throw "Missing $alias.exe in $file" }
    ($template -f $build.id, $build.version, $build.name, $alias, $build.description) |
        Set-Content "$stage/AppxManifest.xml"

    $ico = Join-Path $env:RUNNER_TEMP 'editor.ico'
    Invoke-WebRequest "https://raw.githubusercontent.com/soirihiroka/shrimply/$($build.commit)/packaging/windows/$alias.ico" -OutFile $ico
    $images = New-Item -ItemType Directory "$stage/Assets"
    $icon = [Drawing.Icon]::new($ico, 256, 256).ToBitmap()
    foreach ($size in @{ Store = 50; Large = 150; Small = 44 }.GetEnumerator()) {
        $bitmap = [Drawing.Bitmap]::new($icon, $size.Value, $size.Value)
        $bitmap.Save("$images/$($size.Key).png", [Drawing.Imaging.ImageFormat]::Png)
        $bitmap.Dispose()
    }
    $icon.Dispose()
    & $makeAppx.FullName pack /d $stage /p "$packages/$file" /o
    Remove-Item -Recurse -Force $stage
}
$published | ConvertTo-Json | Set-Content build/published.json
