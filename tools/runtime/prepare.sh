#!/bin/bash
# Gets zContainer (Vendor/zContainer, pinned) ready to build as Extension's IPA runtime:
# applies ExtensionIOS's changes (zContainer.patch) and adds the bridge (Vendor/zContainerBridge) to its
# LiveContainerSwiftUI module. Run from the repository's root, on the Mac runner (build.yml), after
# `git submodule update --init --recursive`. Safe to run twice.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ZC="$ROOT/Vendor/zContainer"
test -d "$ZC/LiveContainer" || { echo "Vendor/zContainer is empty: git submodule update --init --recursive"; exit 1; }

cd "$ZC"
echo "zContainer at $(git rev-parse --short HEAD)"
if git apply --reverse --check "$ROOT/tools/runtime/zContainer.patch" 2>/dev/null; then
    echo "zContainer.patch already applied"
else
    git apply --verbose "$ROOT/tools/runtime/zContainer.patch"
fi

# the bridge: LiveContainerSwiftUI's folder is a synchronized group, so any Swift file in it is built
mkdir -p LiveContainerSwiftUI/ExtensionBridge
cp "$ROOT/Vendor/zContainerBridge/"*.swift LiveContainerSwiftUI/ExtensionBridge/
ls -l LiveContainerSwiftUI/ExtensionBridge
