#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
swiftc -swift-version 5 Rebuild/Sources/LivePreviewPolicy.swift Rebuild/Sources/StudioProfile.swift Rebuild/Sources/StudioCube.swift Rebuild/Sources/VideoStabilization.swift Rebuild/Sources/PersonalPlan.swift Rebuild/Sources/SettingsRegistry.swift Rebuild/Sources/SettingsData.swift Rebuild/Sources/SharedData.swift Tests/PersonalPlanTests.swift -o "$tmpdir/plans"
"$tmpdir/plans"
swiftc -swift-version 5 Rebuild/Sources/LivePreviewPolicy.swift Rebuild/Sources/StudioProfile.swift Tests/LivePreviewTests.swift -o "$tmpdir/preview"
"$tmpdir/preview"
swiftc -swift-version 5 Rebuild/Sources/AlbumNavigation.swift Tests/AlbumNavigationTests.swift -o "$tmpdir/album"
"$tmpdir/album"
