import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

REPOSITORY = "https://github.com/soirihiroka/shrimply"
PACKAGE = "Soirihiroka.Shrimply.Dev"
ASSET = "shrimply-windows-x86_64.zip"

destination = Path(sys.argv[1])
manifests = destination / "manifests"
manifests.mkdir(parents=True)
builds = {}

for release in json.load(sys.stdin):
    tag = release["tag_name"]
    match = re.fullmatch(r"dev-(\d{8}T\d{6}Z)-\d+\.\d+\.\d+-[0-9a-f]{12}", tag)
    if release["draft"] or not release["prerelease"] or not match:
        continue
    for asset in release["assets"]:
        if asset["name"] != ASSET or asset["state"] != "uploaded":
            continue
        url = f"{REPOSITORY}/releases/download/{tag}/{ASSET}"
        digest = re.fullmatch(r"sha256:([0-9a-f]{64})", asset["digest"] or "")
        if not digest or asset["browser_download_url"] != url:
            raise SystemExit(f"Invalid asset metadata for {tag}")
        timestamp = datetime.strptime(match[1], "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc)
        version = timestamp.strftime("%Y%m%d.%H%M%S")
        if version in builds:
            raise SystemExit(f"Several Windows builds have version {version}")
        builds[version] = {"tag": tag, "url": url, "sha256": digest[1]}

versions = sorted(builds, reverse=True)[:10]
if not versions:
    raise SystemExit("No published Shrimply Dev Windows ZIP found")

for version in versions:
    build = builds[version]
    (manifests / f"{PACKAGE}.{version}.yaml").write_text(
        f"""PackageIdentifier: {PACKAGE}
PackageVersion: "{version}"
PackageLocale: en-US
Publisher: soirihiroka
PublisherUrl: {REPOSITORY}
PackageName: Shrimply Dev
PackageUrl: https://shrimply.pages.dev/
License: GPL-3.0-or-later
LicenseUrl: {REPOSITORY}/blob/main/LICENSE
ShortDescription: Development builds of the Shrimply video editor.
ReleaseNotesUrl: {REPOSITORY}/releases/tag/{build['tag']}
InstallerType: zip
NestedInstallerType: portable
NestedInstallerFiles:
  - RelativeFilePath: shrimply.exe
    PortableCommandAlias: shrimply
ArchiveBinariesDependOnPath: true
Installers:
  - Architecture: x64
    InstallerUrl: {build['url']}
    InstallerSha256: {build['sha256'].upper()}
ManifestType: singleton
ManifestVersion: 1.9.0
""",
        encoding="utf-8",
    )

(destination / "catalog.json").write_text(
    json.dumps({version: builds[version] for version in versions}, indent=2) + "\n",
    encoding="utf-8",
)
