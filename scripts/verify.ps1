param([switch]$Local)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$source = 'shrimply'
$catalog = Get-Content 'build/catalog.json' -Raw | ConvertFrom-Json -AsHashtable
$channels = @(
    @{ Id = 'Soirihiroka.Shrimply.Tumbleweed'; Alias = 'shrimply'; Channel = 'tumbleweed' },
    @{ Id = 'Soirihiroka.Shrimply.Dev'; Alias = 'shrimply-dev'; Channel = 'dev' }
)

$env:Path += ";$env:LOCALAPPDATA\Microsoft\WindowsApps"
if (!$Local) {
    if (!(Get-Command winget -ErrorAction SilentlyContinue)) {
        Install-Module Microsoft.WinGet.Client -Repository PSGallery -Scope CurrentUser -Force
        Repair-WinGetPackageManager -Force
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
}

$publicCertificate = Import-Certificate -FilePath (Resolve-Path 'catalog.cer').Path -CertStoreLocation Cert:\LocalMachine\TrustedPeople
$sourceAdded = $false
$installed = @()
try {
    if (!$Local) {
        winget source add --name $source --arg $env:SOURCE_URL --type Microsoft.PreIndexed.Package --disable-interactivity
        $sourceAdded = $true
    }

    foreach ($entry in $channels) {
        $id = $entry.Id
        $builds = $catalog[$id]
        $versions = @($builds.Keys | Sort-Object { [version]$_ } -Descending)
        $entry.Commit = $builds[$versions[0]].commit.Substring(0, 7)
        if ($Local -and $entry.Channel -eq 'dev') {
            "dev_package=packages/$id.$($versions[0]).msix" >> $env:GITHUB_OUTPUT
        }
        $initialVersion = $versions[[Math]::Min(1, $versions.Count - 1)]
        if ($Local) {
            Add-AppxPackage -Path "packages/$id.$initialVersion.msix"
        } else {
            winget install --source $source --id $id --exact --version $initialVersion --scope user --disable-interactivity
        }
        $installed += $id
        if ($initialVersion -ne $versions[0]) {
            if ($Local) {
                Add-AppxPackage -Path "packages/$id.$($versions[0]).msix"
            } else {
                winget upgrade --source $source --id $id --exact --version $versions[0] --disable-interactivity
            }
        }
    }

    foreach ($entry in $channels) {
        $id = $entry.Id
        $app = Get-AppxPackage -Name $id -ErrorAction Stop
        if ($app.PackageFamilyName -ne "${id}_deqaryqen20wg") { throw "Unexpected package identity for $id" }
        $manifest = Get-AppxPackageManifest -Package $app.PackageFullName
        $editor = $manifest.Package.Applications.Application
        $types = $editor.Extensions.Extension.FileTypeAssociation.SupportedFileTypes.FileType
        if ($types -notcontains '.shrimplydb' -or $types -notcontains '.shrimp' -or
            $editor.Executable -ne "$($entry.Alias).exe") {
            throw "Missing project file associations for $id"
        }
        $appId = "$($app.PackageFamilyName)!Editor"
        if (!(Get-StartApps | Where-Object AppID -eq $appId)) { throw "Missing Start menu entry for $id" }
        $launcher = "$($entry.Alias).exe"
        $versionOutput = & $launcher --version
        if ($versionOutput -notmatch "^shrimply $($entry.Channel)-.+-\($($entry.Commit)\)$") {
            throw "Unexpected installed Shrimply version for $($entry.Id): $versionOutput"
        }

        # A normal desktop process must see files created by the packaged CLI.
        $path = Join-Path $env:LOCALAPPDATA "$id project.shrimplydb"
        & $launcher --project $path project create --name "File access"
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Redirected project write for $id" }
        Remove-Item -LiteralPath $path
    }
}
finally {
    foreach ($id in $installed) {
        if ($Local) {
            Get-AppxPackage -Name $id | Remove-AppxPackage
        } else {
            winget uninstall --source $source --id $id --exact --disable-interactivity
        }
    }
    if ($sourceAdded) { winget source remove --name $source --disable-interactivity }
    Remove-Item -LiteralPath "Cert:\LocalMachine\TrustedPeople\$($publicCertificate.Thumbprint)"
}
