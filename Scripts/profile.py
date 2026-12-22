"""Build a portable, two-dial Stream Deck + profile, without user or device IDs."""
from pathlib import Path
import json
import platform
import plistlib
from zipfile import ZipFile, ZIP_DEFLATED

root = Path(__file__).resolve().parents[1]
plugin = json.loads((root / "StreamDeck/family.lachmish.gimbal.sdPlugin/manifest.json").read_text())
model = "20GBD9901"
app_info = Path("/Applications/Elgato Stream Deck.app/Contents/Info.plist")
version = "7.1.0.0"
if app_info.exists():
    info = plistlib.loads(app_info.read_bytes())
    version = info["CFBundleShortVersionString"] + "." + info["CFBundleVersion"].split(".")[-1]
profile = "af1e226b-8ad2-4cd7-8a32-820889f4b750"
page = "9a35ceab-426a-4081-bf92-a0e9b005ea40"
pinned = "aa869ed5-c85d-426d-92fc-b238b36177f5"
action = {
    "ActionID": "9a4c578f-a6d0-4ec4-a946-d4234476c600",
    "LinkedTitle": True,
    "Name": plugin["Actions"][0]["Name"],
    "Plugin": {key: plugin[key] for key in ["Name", "UUID", "Version"]},
    "Resources": None, "Settings": {}, "State": 0, "States": [{}],
    "UUID": plugin["Actions"][0]["UUID"]
}
display_action = {**action, "ActionID": "cf03eb66-7490-442d-92d4-308bc9e274c0",
                  "Name": plugin["Actions"][1]["Name"], "UUID": plugin["Actions"][1]["UUID"]}
package = {
    "AppVersion": version, "DeviceModel": model, "DeviceSettings": None, "FormatVersion": 1,
    "OSType": "macOS", "OSVersion": platform.mac_ver()[0], "RequiredPlugins": [plugin["UUID"]]
}
name = "Gimbal Two Dials"
out = root / "outputs/Gimbal.streamDeckProfile"
with ZipFile(out, "w", compression=ZIP_DEFLATED) as z:
    prefix = "Profiles/" + profile.upper() + ".sdProfile/"
    def manifest(folder, data):
        z.writestr(folder + "manifest.json", json.dumps(data))
    z.writestr("package.json", json.dumps(package))
    manifest("Resources/", {"resources": {}})
    z.writestr(prefix + "Images/", "")
    manifest(prefix, {"Device": {"Model": model, "UUID": ""}, "Name": name, "Version": "3.0",
                      "Pages": {"Current": page, "Default": pinned, "Pages": [page]}})
    for uid in [pinned, page]:
        folder = prefix + "Profiles/" + uid.upper() + "/"
        z.writestr(folder + "Images/", "")
        manifest(folder, {"Controllers": [{"Type": "Keypad", "Actions": None},
                                          {"Type": "Encoder", "Actions": {"0,0": action, "1,0": display_action} if uid == page else None}],
                          "Icon": "", "Name": ""})
with ZipFile(out) as z:
    assert z.testzip() is None
    for item in (action, display_action):
        assert sum(z.read(k).count(item["UUID"].encode()) for k in z.namelist()) == 1
print("Verified", out.name, version)
