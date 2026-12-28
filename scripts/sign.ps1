param([Parameter(Mandatory)][string]$Package)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$expected = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
    (Resolve-Path 'catalog.cer').Path
)
$password = ConvertTo-SecureString $env:CATALOG_SIGNING_PASSWORD -AsPlainText -Force
$pfx = Join-Path $env:RUNNER_TEMP 'catalog.pfx'
[IO.File]::WriteAllBytes($pfx, [Convert]::FromBase64String($env:CATALOG_SIGNING_PFX))
try {
    $certificate = Import-PfxCertificate -FilePath $pfx -Password $password -CertStoreLocation Cert:\CurrentUser\My
    if ($certificate.Thumbprint -ne $expected.Thumbprint) { throw 'Unexpected signing certificate.' }

    $sdk = Join-Path (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots').KitsRoot10 'bin'
    $signTool = Get-ChildItem "$sdk\*\x64\signtool.exe" | Sort-Object FullName -Descending | Select-Object -First 1
    if (!$signTool) { throw 'Windows SDK SignTool is missing.' }
    & $signTool.FullName sign /fd SHA256 /sha1 $certificate.Thumbprint $Package
    $signature = Get-AuthenticodeSignature $Package
    if ($signature.SignerCertificate.Thumbprint -ne $expected.Thumbprint) { throw 'Unexpected package signature.' }
}
finally {
    Remove-Item -LiteralPath $pfx
    if ($certificate) { Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey }
}
