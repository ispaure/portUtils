#!/usr/bin/env python3
"""Sign a Mac Catalyst app for iCloud saves on the developer's own Macs.

    mac_signing.py sign APP WORK VALUES.json

VALUES holds what the port's build system knows: ``team``, ``bundle_id``, ``icloud_container`` and, optionally,
``authentication`` (xcodebuild's App Store Connect key arguments; without them Xcode uses its signed-in account).

iCloud needs a Mac provisioning profile, which only Xcode's automatic signing creates. ``sign`` builds an empty app with
the same identifier in WORK, which makes Xcode register this Mac and create or renew the profile, then signs APP with that
profile, identity and entitlements and names the container in its Info.plist. The profile is a development one: the app
opens only on Macs registered with the team, and shares the CloudKit development environment with development builds for
phones. Prints a JSON receipt.
"""
import argparse, json, plistlib, shutil, subprocess, sys
from pathlib import Path

PROJECT = """// !$*UTF8*$!
{ archiveVersion = 1; classes = {}; objectVersion = 56; rootObject = P; objects = {
F1 = {isa = PBXFileReference; lastKnownFileType = sourcecode.c.objc; path = main.m; sourceTree = "<group>"; };
F2 = {isa = PBXFileReference; explicitFileType = wrapper.application; path = Probe.app; sourceTree = BUILT_PRODUCTS_DIR; };
B1 = {isa = PBXBuildFile; fileRef = F1; };
G = {isa = PBXGroup; children = (F1, F2); sourceTree = "<group>"; };
S = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (B1); runOnlyForDeploymentPostprocessing = 0; };
T = {isa = PBXNativeTarget; buildConfigurationList = L2; buildPhases = (S); buildRules = (); dependencies = (); name = Probe;
  productName = Probe; productReference = F2; productType = "com.apple.product-type.application"; };
C1 = {isa = XCBuildConfiguration; name = Release; buildSettings = { SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; }; };
C2 = {isa = XCBuildConfiguration; name = Release; buildSettings = { PRODUCT_NAME = Probe; GENERATE_INFOPLIST_FILE = YES;
  SUPPORTS_MACCATALYST = YES; DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER = NO; TARGETED_DEVICE_FAMILY = "1,2,6";
  CODE_SIGN_ENTITLEMENTS = Probe.entitlements; ONLY_ACTIVE_ARCH = YES; }; };
L1 = {isa = XCConfigurationList; buildConfigurations = (C1); defaultConfigurationName = Release; };
L2 = {isa = XCConfigurationList; buildConfigurations = (C2); defaultConfigurationName = Release; };
P = {isa = PBXProject; buildConfigurationList = L1; compatibilityVersion = "Xcode 14.0"; mainGroup = G; productRefGroup = G;
  targets = (T); };
}; }
"""
CONTAINERS = "com.apple.developer.icloud-container-identifiers"


def entitlements(container):
    return {CONTAINERS: [container], "com.apple.developer.icloud-services": ["CloudKit"],
            "com.apple.developer.icloud-container-environment": "Development"}


def probe(work, values):
    """An empty signed app: its profile, entitlements and signing identity are the ones Xcode chose."""
    shutil.rmtree(work / "probe", ignore_errors=True)
    folder = work / "probe"
    (folder / "Probe.xcodeproj").mkdir(parents=True)
    (folder / "Probe.xcodeproj/project.pbxproj").write_text(PROJECT)
    (folder / "main.m").write_text("int main(void) { return 0; }\n")
    (folder / "Probe.entitlements").write_bytes(plistlib.dumps(entitlements(values["icloud_container"])))
    result = subprocess.run(["xcodebuild", "-project", folder / "Probe.xcodeproj", "-scheme", "Probe", "-configuration", "Release",
        "-destination", "platform=macOS,arch=arm64,variant=Mac Catalyst", "-derivedDataPath", folder / "build",
        "-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration", *values.get("authentication", []),
        "CODE_SIGN_STYLE=Automatic", "CODE_SIGN_IDENTITY=Apple Development", "DEVELOPMENT_TEAM=" + values["team"],
        "PRODUCT_BUNDLE_IDENTIFIER=" + values["bundle_id"], "build"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (folder / "xcodebuild.log").write_text(result.stdout)
    if result.returncode:
        reasons = [line for line in result.stdout.splitlines() if "error:" in line]
        raise SystemExit("Xcode could not create the Mac profile:\n" + "\n".join(dict.fromkeys(reasons)) + f"\nLog: {folder}/xcodebuild.log")
    app = next((folder / "build").rglob("Probe.app"))
    if not (app / "Contents/embedded.provisionprofile").is_file():
        raise SystemExit(f"Xcode signed without a profile. Log: {folder}/xcodebuild.log")
    return app


def decoded(profile):
    return plistlib.loads(subprocess.run(["security", "cms", "-D", "-i", profile], check=True, capture_output=True).stdout)


def rights(app):
    return plistlib.loads(subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", app], check=True, capture_output=True).stdout)


def identity(app, folder):
    """The SHA-1 of the certificate that signed ``app``."""
    subprocess.run(["codesign", "-d", f"--extract-certificates={folder}/certificate", app], check=True, capture_output=True)
    digest = subprocess.run(["shasum", folder / "certificate0"], check=True, capture_output=True, text=True).stdout
    return digest.split()[0].upper()


def sign(app, work, values):
    for name in ("team", "bundle_id", "icloud_container"):
        if not values.get(name):
            raise SystemExit(f"The signing values lack {name}")
    info = app / "Contents/Info.plist"
    details = plistlib.loads(info.read_bytes())
    if details["CFBundleIdentifier"] != values["bundle_id"]:
        raise SystemExit(f"The app is {details['CFBundleIdentifier']}, not {values['bundle_id']}")
    work.mkdir(parents=True, exist_ok=True)
    model = probe(work, values)
    details["CUCloudSavesContainer"] = values["icloud_container"]
    info.write_bytes(plistlib.dumps(details, fmt=plistlib.FMT_BINARY))
    profile = app / "Contents/embedded.provisionprofile"
    shutil.copyfile(model / "Contents/embedded.provisionprofile", profile)
    wanted = work / "probe/signed.entitlements"
    wanted.write_bytes(plistlib.dumps(rights(model)))
    subprocess.run(["codesign", "--force", "--options", "runtime", "--timestamp=none", "--sign", identity(model, work / "probe"),
                    "--entitlements", wanted, app], check=True)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    granted = decoded(profile)
    if values["icloud_container"] not in rights(app).get(CONTAINERS, []) or \
       values["icloud_container"] not in granted["Entitlements"].get(CONTAINERS, []):
        raise SystemExit("The signed app lacks the iCloud container")
    return {"signature": "development", "icloud": True, "macs": len(granted.get("ProvisionedDevices", [])),
            "profile_expires": granted["ExpirationDate"].date().isoformat()}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=("sign",))
    parser.add_argument("app", type=Path)
    parser.add_argument("work", type=Path)
    parser.add_argument("values", type=Path)
    options = parser.parse_args()
    print(json.dumps(sign(options.app.resolve(), options.work.resolve(), json.loads(options.values.read_text())), indent=2))


if __name__ == "__main__":
    sys.exit(main())
