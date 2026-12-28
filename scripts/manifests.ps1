$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$published = Get-Content build/published.json -Raw | ConvertFrom-Json -AsHashtable
New-Item -ItemType Directory build/manifests | Out-Null
foreach ($build in (Get-Content build/packages.json -Raw | ConvertFrom-Json)) {
    $file = $build.file
    $digest = $published[$build.installer]
    if (!$digest) {
        $digest = (Get-FileHash "packages/$file").Hash
        if ($env:GITHUB_REF -eq 'refs/heads/main') {
            gh release create $build.tag "packages/$file" --target $env:GITHUB_SHA --latest=false `
                --title "$($build.name) $($build.version)" `
                --notes "MSIX for https://github.com/soirihiroka/shrimply/releases/tag/$($build.tag)"
        }
    }
    @"
PackageIdentifier: $($build.id)
PackageVersion: "$($build.version)"
PackageLocale: en-US
Publisher: soirihiroka
PublisherUrl: https://github.com/soirihiroka/shrimply
PackageName: $($build.name)
PackageUrl: https://shrimply.pages.dev/
License: GPL-3.0-or-later
LicenseUrl: https://github.com/soirihiroka/shrimply/blob/main/LICENSE
ShortDescription: $($build.description)
ReleaseNotesUrl: https://github.com/soirihiroka/shrimply/releases/tag/$($build.tag)
InstallerType: msix
Scope: user
PackageFamilyName: $($build.id)_deqaryqen20wg
Commands:
  - $($build.alias)
FileExtensions:
  - shrimplydb
  - shrimp
Installers:
  - Architecture: x64
    InstallerUrl: $($build.installer)
    InstallerSha256: $($digest.ToUpperInvariant())
ManifestType: singleton
ManifestVersion: 1.9.0
"@ | Set-Content "build/manifests/$($build.id).$($build.version).yaml"
}
