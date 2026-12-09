$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$source = 'shrimply'
$id = 'Soirihiroka.Shrimply.Dev'
$catalog = Get-Content 'build/catalog.json' -Raw | ConvertFrom-Json -AsHashtable
$versions = @($catalog.Keys)

if (!(Get-Command winget -ErrorAction SilentlyContinue)) {
    Install-Module Microsoft.WinGet.Client -Repository PSGallery -Scope CurrentUser -Force
    Repair-WinGetPackageManager -Force
    $env:Path += ";$env:LOCALAPPDATA\Microsoft\WindowsApps"
}

$served = Join-Path $env:RUNNER_TEMP 'source.msix'
$expected = (Get-FileHash 'build/source.msix').Hash
for ($attempt = 0; $attempt -lt 12; $attempt++) {
    try {
        Invoke-WebRequest "$($env:SOURCE_URL)source.msix" -OutFile $served
        if ((Get-FileHash $served).Hash -eq $expected) { break }
    } catch {
        if ($attempt -eq 11) { throw }
    }
    Start-Sleep -Seconds 5
}
if ((Get-FileHash $served).Hash -ne $expected) { throw 'The deployed catalog does not match this build.' }

$publicCertificate = Import-Certificate -FilePath (Resolve-Path 'catalog.cer').Path -CertStoreLocation Cert:\LocalMachine\TrustedPeople
$sourceAdded = $false
try {
    winget source add --name $source --arg $env:SOURCE_URL --type Microsoft.PreIndexed.Package --disable-interactivity
    $sourceAdded = $true
    winget show --source $source --id $id --exact --version $versions[0] --disable-interactivity

    $initialVersion = $versions[[Math]::Min(1, $versions.Count - 1)]
    winget install --source $source --id $id --exact --version $initialVersion --scope user --disable-interactivity
    if ($initialVersion -ne $versions[0]) {
        winget upgrade --source $source --id $id --exact --version $versions[0] --disable-interactivity
    }

    $env:Path += ";" + [Environment]::GetEnvironmentVariable("Path", "User")
    $versionOutput = & shrimply.exe --version
    $commit = $catalog[$versions[0]].tag.Split('-')[-1].Substring(0, 7)
    if ($versionOutput -notmatch "^shrimply dev-.+-\($commit\)$") {
        throw "Unexpected installed Shrimply version: $versionOutput"
    }
    winget uninstall --source $source --id $id --exact --disable-interactivity
}
finally {
    if ($sourceAdded) { winget source remove --name $source --disable-interactivity }
    Remove-Item -LiteralPath "Cert:\LocalMachine\TrustedPeople\$($publicCertificate.Thumbprint)"
}
