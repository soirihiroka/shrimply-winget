# Shrimply for WinGet

This source publishes Windows x64 Tumbleweed (`Soirihiroka.Shrimply.Tumbleweed`) and Dev (`Soirihiroka.Shrimply.Dev`) builds of [Shrimply](https://github.com/soirihiroka/shrimply). Both packages can be installed side by side (`shrimply` and `shrimply-dev`). GitHub Actions checks for new ZIPs at 13 and 43 minutes past each hour, UTC. WinGet downloads each ZIP from its tagged GitHub Release and checks its SHA-256.

## Install

Run this one-time setup in an administrator PowerShell window. It trusts the public certificate used to sign this catalog and registers the GitHub Pages source.

```powershell
$catalogCertificate = Join-Path $env:TEMP 'shrimply-winget-catalog.cer'
Invoke-WebRequest https://soirihiroka.github.io/shrimply-winget/catalog.cer -OutFile $catalogCertificate
if ((Get-FileHash $catalogCertificate -Algorithm SHA256).Hash -ne '125eb197b73a3c87c3d6fb0b9525f0c1da6736fe8cd248cd452dbe8a86ad7160') {
    throw 'Shrimply WinGet catalog certificate checksum mismatch.'
}
Import-Certificate -FilePath $catalogCertificate -CertStoreLocation Cert:\LocalMachine\TrustedPeople
winget source add --name shrimply --arg https://soirihiroka.github.io/shrimply-winget/ --type Microsoft.PreIndexed.Package
```

Install or upgrade from a regular terminal. To run the editor with `shrimply` (Tumbleweed) or `shrimply-dev` (Dev), open a new terminal after installing.

```powershell
winget install --source shrimply --id Soirihiroka.Shrimply.Tumbleweed --exact
winget install --source shrimply --id Soirihiroka.Shrimply.Dev --exact
winget upgrade --source shrimply --id Soirihiroka.Shrimply.Tumbleweed --exact
winget upgrade --source shrimply --id Soirihiroka.Shrimply.Dev --exact
```

See the [Windows requirements](https://shrimply.pages.dev/docs/editor/windows) for GPU and driver support.

## Remove the source

Run the following in an administrator PowerShell window after uninstalling Shrimply. This removes the source and revokes local trust for its certificate.

```powershell
winget source remove --name shrimply
Remove-Item 'Cert:\LocalMachine\TrustedPeople\824313E51B64C69D1AB2063877510AA2C20D5CA0'
```
