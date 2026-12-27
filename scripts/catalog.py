import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

REPOSITORY = "https://github.com/soirihiroka/shrimply"
# Dev ZIPs through 4bfd811ba shared the Tumbleweed launcher name.
LAST_SHARED_LAUNCHER_VERSION = "20261227.064406"
CHANNELS = (
    {
        "tag": re.compile(r"tumbleweed-\d+\.\d+\.\d+"),
        "package": "Soirihiroka.Shrimply.Tumbleweed",
        "name": "Shrimply Tumbleweed",
        "alias": "shrimply",
        "prerelease": False,
        "assets": ("shrimply-windows-x86_64.zip",),
        "description": "Rolling builds of the Shrimply video editor.",
    },
    {
        "tag": re.compile(r"dev-(\d{8}T\d{6}Z)-\d+\.\d+\.\d+-[0-9a-f]{12}"),
        "package": "Soirihiroka.Shrimply.Dev",
        "name": "Shrimply Dev",
        "alias": "shrimply-dev",
        "prerelease": True,
        "assets": ("shrimply-dev-windows-x86_64.zip", "shrimply-windows-x86_64.zip"),
        "description": "Development builds of the Shrimply video editor.",
    },
)

destination = Path(sys.argv[1])
manifests = destination / "manifests"
manifests.mkdir(parents=True)
releases = json.load(sys.stdin)
catalog = {}

for spec in CHANNELS:
    builds = {}
    for release in releases:
        tag = release["tag_name"]
        match = spec["tag"].fullmatch(tag)
        if release["draft"] or bool(release["prerelease"]) != spec["prerelease"] or not match:
            continue
        uploaded = {
            asset["name"]: asset
            for asset in release["assets"]
            if asset["state"] == "uploaded"
        }
        chosen = next((uploaded[name] for name in spec["assets"] if name in uploaded), None)
        if chosen is None:
            continue
        asset_name = chosen["name"]
        url = f"{REPOSITORY}/releases/download/{tag}/{asset_name}"
        digest = re.fullmatch(r"sha256:([0-9a-f]{64})", chosen["digest"] or "")
        if not digest or chosen["browser_download_url"] != url:
            raise SystemExit(f"Invalid asset metadata for {tag}")
        # Preserve existing Dev versions. Tumbleweed now uses plain version tags.
        if spec["prerelease"]:
            timestamp = datetime.strptime(match[1], "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc)
        else:
            timestamp = datetime.fromisoformat(release["published_at"]).astimezone(timezone.utc)
        commit = release["target_commitish"]
        if not re.fullmatch(r"[0-9a-f]{40}", commit):
            raise SystemExit(f"Expected a commit SHA for {tag}")
        version = timestamp.strftime("%Y%m%d.%H%M%S")
        if version in builds:
            raise SystemExit(f"Several {spec['name']} builds have version {version}")
        builds[version] = {"tag": tag, "commit": commit, "url": url, "sha256": digest[1]}

    versions = sorted(builds, reverse=True)[:10]
    if not versions:
        raise SystemExit(f"No published Windows ZIP found for {spec['name']}")

    package = spec["package"]
    catalog[package] = {version: builds[version] for version in versions}
    for version in versions:
        build = builds[version]
        launcher = "shrimply" if version <= LAST_SHARED_LAUNCHER_VERSION else spec["alias"]
        (manifests / f"{package}.{version}.yaml").write_text(
            f"""PackageIdentifier: {package}
PackageVersion: "{version}"
PackageLocale: en-US
Publisher: soirihiroka
PublisherUrl: {REPOSITORY}
PackageName: {spec['name']}
PackageUrl: https://shrimply.pages.dev/
License: GPL-3.0-or-later
LicenseUrl: {REPOSITORY}/blob/main/LICENSE
ShortDescription: {spec['description']}
ReleaseNotesUrl: {REPOSITORY}/releases/tag/{build['tag']}
InstallerType: zip
NestedInstallerType: portable
NestedInstallerFiles:
  - RelativeFilePath: {launcher}.exe
    PortableCommandAlias: {spec['alias']}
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
    json.dumps(catalog, indent=2) + "\n",
    encoding="utf-8",
)
