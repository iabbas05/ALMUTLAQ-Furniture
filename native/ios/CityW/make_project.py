"""Generate the standalone CityW Xcode project without third-party packages."""
import hashlib
import json
import plistlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT / "CityW.xcodeproj"
OBJECTS = {}


def object_id(kind, label):
    return hashlib.sha1(f"{kind}:{label}".encode()).hexdigest()[:24].upper()


def obj(kind, label, **fields):
    key = object_id(kind, label)
    OBJECTS[key] = {"isa": kind, **fields}
    return key


def config_list(name, settings):
    configs = [
        obj("XCBuildConfiguration", f"{name}:{mode}", name=mode, buildSettings=settings | extra)
        for mode, extra in [("Debug", {"SWIFT_OPTIMIZATION_LEVEL": "-Onone"}), ("Release", {})]
    ]
    return obj("XCConfigurationList", name, buildConfigurations=configs,
               defaultConfigurationIsVisible=0, defaultConfigurationName="Release")


def reference(path, file_type):
    return obj("PBXFileReference", path, lastKnownFileType=file_type, path=path, sourceTree="<group>")


def phase(kind, references):
    files = [obj("PBXBuildFile", kind + ref, fileRef=ref) for ref in references]
    return obj(kind, "CityW", buildActionMask=2147483647, files=files,
               runOnlyForDeploymentPostprocessing=0)


def fmt(value, depth=0):
    spacing = "\t" * depth
    if isinstance(value, dict):
        return "{\n" + "".join(
            f"{spacing}\t{fmt(key)} = {fmt(item, depth + 1)};\n" for key, item in value.items()
        ) + spacing + "}"
    if isinstance(value, list):
        return "(\n" + "".join(f"{spacing}\t{fmt(item, depth + 1)},\n" for item in value) + spacing + ")"
    return json.dumps(value, ensure_ascii=False)


def main():
    sources = [reference(path.name, "sourcecode.swift") for path in sorted(ROOT.glob("*.swift"))]
    resources = [
        reference(path.relative_to(ROOT).as_posix(), "image.jpeg" if path.suffix == ".jpg" else "text.json")
        for path in sorted((ROOT / "Assets").iterdir()) if path.name in {"cityw-sofa.jpg", "cityw-oak.jpg", "cityw-milo.jpg", "cityw-models.json"}
    ]
    info = reference("Info.plist", "text.plist.xml")
    product = obj("PBXFileReference", "CityW.app", explicitFileType="wrapper.application",
                  path="CityW.app", sourceTree="BUILT_PRODUCTS_DIR")
    products = obj("PBXGroup", "Products", children=[product], name="Products", sourceTree="<group>")
    group = obj("PBXGroup", "root", children=[*sources, *resources, info, products], sourceTree="<group>")
    project_config = config_list("Project", {"SDKROOT": "iphoneos", "IPHONEOS_DEPLOYMENT_TARGET": "17.0"})
    target_config = config_list("Target", {
        "PRODUCT_NAME": "CityW", "PRODUCT_BUNDLE_IDENTIFIER": "sa.cityw.app.preview",
        "SWIFT_VERSION": "5.0", "INFOPLIST_FILE": "Info.plist", "TARGETED_DEVICE_FAMILY": "1,2",
        "CURRENT_PROJECT_VERSION": "13", "MARKETING_VERSION": "0.13", "CODE_SIGN_STYLE": "Automatic",
    })
    target = obj("PBXNativeTarget", "CityW", name="CityW", productName="CityW",
                 productType="com.apple.product-type.application", productReference=product,
                 buildConfigurationList=target_config, buildRules=[], dependencies=[],
                 buildPhases=[phase("PBXSourcesBuildPhase", sources), phase("PBXFrameworksBuildPhase", []),
                              phase("PBXResourcesBuildPhase", resources)])
    project = obj("PBXProject", "CityW", mainGroup=group, productRefGroup=products,
                  buildConfigurationList=project_config, compatibilityVersion="Xcode 14.0",
                  developmentRegion="ar", knownRegions=["ar", "en", "Base"], targets=[target],
                  projectDirPath="", projectRoot="", attributes={"LastUpgradeCheck": "1600"})
    PROJECT.mkdir(exist_ok=True)
    (PROJECT / "project.pbxproj").write_text("// !$*UTF8*$!\n" + fmt({
        "archiveVersion": 1, "classes": {}, "objectVersion": 56,
        "objects": OBJECTS, "rootObject": project,
    }) + "\n", encoding="utf-8")
    with (ROOT / "Info.plist").open("wb") as handle:
        plistlib.dump({
            "CFBundleDevelopmentRegion": "$(DEVELOPMENT_LANGUAGE)",
            "CFBundleDisplayName": "CityW", "CFBundleExecutable": "$(EXECUTABLE_NAME)",
            "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)", "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": "$(PRODUCT_NAME)", "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "$(MARKETING_VERSION)", "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
            "LSRequiresIPhoneOS": True, "UILaunchScreen": {},
            "NSCameraUsageDescription": "تستخدم CityW الكاميرا لتجربة الأثاث ومسح الغرفة.",
            "CFBundleURLTypes": [{"CFBundleURLName": "CityW Preview", "CFBundleURLSchemes": ["cityw-demo"]}],
            "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
        }, handle, sort_keys=False)


if __name__ == "__main__":
    main()
