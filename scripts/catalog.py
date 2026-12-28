import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

REPOSITORY = "https://github.com/soirihiroka/shrimply"
CHANNELS = (
    {
        "tag": re.compile(r"tumbleweed-\d+\.\d+\.\d+"),
        "package": "Soirihiroka.Shrimply.Tumbleweed",
        "name": "Shrimply Tumbleweed",
        "alias": "shrimply",
        "prerelease": False,
        "description": "Rolling builds of the Shrimply video editor.",
    },
    {
        "tag": re.compile(r"dev-(\d{8}T\d{6}Z)-\d+\.\d+\.\d+-[0-9a-f]{12}"),
        "package": "Soirihiroka.Shrimply.Dev",
        "name": "Shrimply Dev",
        "alias": "shrimply-dev",
        "prerelease": True,
        "description": "Development builds of the Shrimply video editor.",
    },
)

destination = Path(sys.argv[1])
destination.mkdir(parents=True)
releases = json.load(sys.stdin)
previous = json.loads(Path("catalog.json").read_text(encoding="utf-8"))
catalog = {}
packages = []

for spec in CHANNELS:
    builds = {}
    asset_name = f"{spec['alias']}-windows-x86_64.zip"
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
        chosen = uploaded.get(asset_name)
        if chosen is None:
            continue
        url = f"{REPOSITORY}/releases/download/{tag}/{asset_name}"
        digest = re.fullmatch(r"sha256:([0-9a-f]{64})", chosen["digest"] or "")
        if not digest or chosen["browser_download_url"] != url:
            raise SystemExit(f"Invalid asset metadata for {tag}")
        if spec["prerelease"]:
            timestamp = datetime.strptime(match[1], "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc)
        else:
            timestamp = datetime.fromisoformat(release["published_at"]).astimezone(timezone.utc)
        commit = release["target_commitish"]
        if not re.fullmatch(r"[0-9a-f]{40}", commit):
            raise SystemExit(f"Expected a commit SHA for {tag}")
        # MSIX versions contain four unsigned 16-bit components.
        minute = timestamp.hour * 60 + timestamp.minute
        version = f"{timestamp.year}.{timestamp.timetuple().tm_yday}.{minute}.{timestamp.second}"
        if version in builds:
            raise SystemExit(f"Several {spec['name']} builds have version {version}")
        builds[version] = {"tag": tag, "commit": commit, "url": url, "sha256": digest[1]}

    versions = sorted(builds, key=lambda v: tuple(map(int, v.split("."))), reverse=True)[:10]
    if not versions:
        raise SystemExit(f"No published Windows ZIP found for {spec['name']}")

    package = spec["package"]
    recorded = previous.get(package, {})
    # Start MSIX history with the upgrade pair and retain up to ten versions.
    catalog[package] = {
        version: builds[version] for version in versions
        if version in versions[:2] or version in recorded
    }

    for version, build in catalog[package].items():
        if version in recorded and recorded[version] != build:
            raise SystemExit(f"Published source changed for {package} {version}")
        file = f"{package}.{version}.msix"
        packages.append({
            **build,
            "id": package,
            "version": version,
            "name": spec["name"],
            "alias": spec["alias"],
            "description": spec["description"],
            "file": file,
            "installer": f"{REPOSITORY}-winget/releases/download/{build['tag']}/{file}",
        })

for name, value in (("catalog", catalog), ("packages", packages)):
    (destination / f"{name}.json").write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")
