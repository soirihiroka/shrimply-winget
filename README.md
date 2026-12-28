# Shrimply for WinGet

This source publishes Windows x64 Tumbleweed (`Soirihiroka.Shrimply.Tumbleweed`) and Dev (`Soirihiroka.Shrimply.Dev`) builds of [Shrimply](https://github.com/soirihiroka/shrimply). Both packages can be installed side by side (`shrimply` and `shrimply-dev`). GitHub Actions checks for new Windows ZIPs at 13 and 43 minutes past each hour, UTC. It verifies each release archive's SHA-256, packages the editor as a signed MSIX and publishes it to this repository's releases. WinGet verifies the MSIX checksum before installation.

On the `dev` branch, CI checks both channels side by side and uploads only the newest signed Dev MSIX as a workflow artifact. It leaves the public catalog unchanged. After trusting `catalog.cer` as described below, open the downloaded MSIX in App Installer.

## Install

Run this one-time setup in an administrator PowerShell window. It trusts the public certificate used to sign the catalog and editor packages and registers the GitHub Pages source.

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

The editor runs as a full-trust desktop app with the current user's file permissions. On Windows 10 version 1903 and later, the package also disables AppData file redirection so other programs see the files Shrimply writes there.

Each channel appears in Start and registers for `.shrimplydb` projects and `.shrimp` snapshots. To choose a default, right-click a file in Explorer and select **Open with → Choose another app**. Windows manages the terminal commands under **App execution aliases**. The MSIX packages omit the standalone `ebi` command.

See the [Windows requirements](https://shrimply.pages.dev/docs/editor/windows) for GPU and driver support.

## Remove the source

Run the following in an administrator PowerShell window after uninstalling Shrimply. This removes the source and revokes local trust for its certificate.

```powershell
winget source remove --name shrimply
Remove-Item 'Cert:\LocalMachine\TrustedPeople\824313E51B64C69D1AB2063877510AA2C20D5CA0'
```
