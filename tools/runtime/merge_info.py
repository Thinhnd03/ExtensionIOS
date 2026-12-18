"""Adds to Extension.app's Info.plist what apps running inside it need from the host, taken from zContainer's own
Info.plist (iOS reads these from the real app, not from the guest app's Info.plist):

- a usage description for every permission (an app asking for the camera, location... without one would be killed),
  in Vietnamese, only where Extension has none of its own;
- networking (App Transport Security), game controllers, 120 Hz, background modes and Bonjour services, merged;
- ZeusCompanion: the marker Zeus looks for to put its signing certificate inside the app (LCZeusCertificate.h).

    python3 tools/runtime/merge_info.py <Extension.app/Info.plist> <LiveContainer.app/Info.plist>
"""
import plistlib
import sys

GUEST_TEXT = "Ứng dụng đang chạy trong Extension cần quyền này."

ours_path, theirs_path = sys.argv[1], sys.argv[2]
with open(ours_path, "rb") as f:
    ours = plistlib.load(f)
with open(theirs_path, "rb") as f:
    theirs = plistlib.load(f)

added = []
for key, value in theirs.items():
    if key.endswith("UsageDescription") and isinstance(value, str) and key not in ours:
        ours[key] = GUEST_TEXT
        added.append(key)

for key in ["NSAppTransportSecurity", "GCSupportedGameControllers", "GCSupportsControllerUserInteraction",
            "CADisableMinimumFrameDurationOnPhone", "NSLocationDefaultAccuracyReduced", "SBAppUsesLocalNotifications",
            "ZeusCompanion"]:
    if key in theirs and key not in ours:
        ours[key] = theirs[key]
        added.append(key)

for key in ["NSBonjourServices", "LSApplicationQueriesSchemes", "UIBackgroundModes"]:
    merged = list(ours.get(key, []))
    for item in theirs.get(key, []):
        if item not in merged and item != "zcontainer":
            merged.append(item)
    if merged != ours.get(key, []):
        ours[key] = merged
        added.append(key)

with open(ours_path, "wb") as f:
    plistlib.dump(ours, f, fmt=plistlib.FMT_BINARY)
print("Info.plist:", ", ".join(added) if added else "nothing added")
