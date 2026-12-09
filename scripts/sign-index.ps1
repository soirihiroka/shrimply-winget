$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$expected = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
    (Resolve-Path 'catalog.cer').Path
)
if ((Get-FileHash 'catalog.cer').Hash -ne (Get-FileHash 'site/catalog.cer').Hash) {
    throw 'The catalog certificate differs from the checked-in public certificate.'
}

$password = ConvertTo-SecureString $env:CATALOG_SIGNING_PASSWORD -AsPlainText -Force
$pfx = Join-Path $env:RUNNER_TEMP 'catalog.pfx'
[IO.File]::WriteAllBytes($pfx, [Convert]::FromBase64String($env:CATALOG_SIGNING_PFX))
try {
    $certificate = Import-PfxCertificate -FilePath $pfx -Password $password -CertStoreLocation Cert:\CurrentUser\My
    if ($certificate.Thumbprint -ne $expected.Thumbprint) { throw 'Unexpected signing certificate.' }

    $sdk = Join-Path (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots').KitsRoot10 'bin'
    $signTool = Get-ChildItem "$sdk\*\x64\signtool.exe" | Sort-Object FullName -Descending | Select-Object -First 1
    if (!$signTool) { throw 'Windows SDK SignTool is missing.' }
    & $signTool.FullName sign /fd SHA256 /sha1 $certificate.Thumbprint 'site/source.msix'
    $signature = Get-AuthenticodeSignature 'site/source.msix'
    if ($signature.SignerCertificate.Thumbprint -ne $expected.Thumbprint) { throw 'Unexpected source package signature.' }
}
finally {
    Remove-Item -LiteralPath $pfx
    if ($certificate) { Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey }
}
