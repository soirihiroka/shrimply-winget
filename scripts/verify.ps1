$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$source = 'shrimply'
$catalog = Get-Content 'build/catalog.json' -Raw | ConvertFrom-Json -AsHashtable
$channels = @(
    @{ Id = 'Soirihiroka.Shrimply.Tumbleweed'; Alias = 'shrimply'; Channel = 'tumbleweed' },
    @{ Id = 'Soirihiroka.Shrimply.Dev'; Alias = 'shrimply-dev'; Channel = 'dev' }
)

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
$installed = @()
try {
    winget source add --name $source --arg $env:SOURCE_URL --type Microsoft.PreIndexed.Package --disable-interactivity
    $sourceAdded = $true

    foreach ($entry in $channels) {
        $id = $entry.Id
        if (!$catalog.ContainsKey($id)) { continue }
        $builds = $catalog[$id]
        $versions = @($builds.Keys | Sort-Object -Descending)
        winget show --source $source --id $id --exact --version $versions[0] --disable-interactivity

        $initialVersion = $versions[[Math]::Min(1, $versions.Count - 1)]
        winget install --source $source --id $id --exact --version $initialVersion --scope user --disable-interactivity
        $installed += $id
        if ($initialVersion -ne $versions[0]) {
            winget upgrade --source $source --id $id --exact --version $versions[0] --disable-interactivity
        }
    }

    if ($installed.Count -eq 0) { throw 'No Shrimply WinGet packages were verified.' }

    $env:Path += ";" + [Environment]::GetEnvironmentVariable("Path", "User")
    foreach ($entry in $channels) {
        $id = $entry.Id
        if (!$catalog.ContainsKey($id)) { continue }
        $builds = $catalog[$id]
        $versions = @($builds.Keys | Sort-Object -Descending)
        $versionOutput = & "$($entry.Alias).exe" --version
        $commit = $builds[$versions[0]].tag.Split('-')[-1].Substring(0, 7)
        if ($versionOutput -notmatch "^shrimply $($entry.Channel)-.+-\($commit\)$") {
            throw "Unexpected installed Shrimply version for ${id}: $versionOutput"
        }
    }
}
finally {
    foreach ($id in $installed) {
        winget uninstall --source $source --id $id --exact --disable-interactivity
    }
    if ($sourceAdded) { winget source remove --name $source --disable-interactivity }
    Remove-Item -LiteralPath "Cert:\LocalMachine\TrustedPeople\$($publicCertificate.Thumbprint)"
}
