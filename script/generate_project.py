#!/usr/bin/env python3
"""Generate the checked-in Xcode project using only the Python standard library."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
objects = {}

def uid(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()

def add(identity, isa, **fields):
    key = uid(identity)
    objects[key] = dict(isa=isa, **fields)
    return key

def ref(path, file_type=None):
    kind = file_type or ("sourcecode.swift" if path.endswith(".swift") else "text.xcconfig" if path.endswith(".xcconfig") else "text.plist.xml")
    return add("file:" + path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree="<group>")

def build_file(name, **fields):
    return add("build:" + name, "PBXBuildFile", **fields)

project_id = uid("project")
app_id, widget_id, tests_id = (uid("target:" + n) for n in ("ScreenPilot", "ScreenPilotWidget", "ScreenPilotTests"))
all_files = {}
for folder in ("ScreenPilot", "ScreenPilotWidget", "Shared", "ScreenPilotTests", "Config"):
    for path in sorted((ROOT / folder).rglob("*")):
        if path.is_file():
            value = str(path.relative_to(ROOT))
            if ".xcassets/" in value:
                continue
            all_files[value] = ref(value)
if (ROOT / "ScreenPilot/Assets.xcassets").exists():
    all_files["ScreenPilot/Assets.xcassets"] = ref("ScreenPilot/Assets.xcassets", "folder.assetcatalog")
products = {}
for name, ext, kind in (("ScreenPilot", ".app", "wrapper.application"), ("ScreenPilotWidget", ".appex", "wrapper.app-extension"), ("ScreenPilotTests", ".xctest", "wrapper.cfbundle")):
    products[name] = add("product:" + name, "PBXFileReference", explicitFileType=kind, path=name + ext, sourceTree="BUILT_PRODUCTS_DIR")
product_group = add("products", "PBXGroup", children=list(products.values()), name="Products", sourceTree="<group>")
groups = []
for folder in ("ScreenPilot", "Shared", "ScreenPilotWidget", "ScreenPilotTests", "Config"):
    groups.append(add("group:" + folder, "PBXGroup", children=[v for p, v in all_files.items() if p.startswith(folder + "/")], name=folder, sourceTree="<group>"))
main_group = add("main", "PBXGroup", children=groups + [product_group], sourceTree="<group>")
package = add("package", "XCLocalSwiftPackageReference", relativePath=".")

def dependency(target_name, target_id):
    proxy = add("proxy:" + target_name, "PBXContainerItemProxy", containerPortal=project_id, proxyType="1", remoteGlobalIDString=target_id, remoteInfo=target_name)
    return add("dependency:" + target_name, "PBXTargetDependency", target=target_id, targetProxy=proxy)

def configurations(name, config_file=None, project=False):
    values = []
    for mode in ("Debug", "Release"):
        fields = dict(name=mode, buildSettings={})
        if config_file:
            fields["baseConfigurationReference"] = all_files[config_file]
        fields["buildSettings"] = {"SDKROOT": "iphoneos", "SWIFT_OPTIMIZATION_LEVEL": "-Onone" if mode == "Debug" else "-O", "DEBUG_INFORMATION_FORMAT": "dwarf" if mode == "Debug" else "dwarf-with-dsym"}
        if mode == "Debug":
            fields["buildSettings"].update(ENABLE_TESTABILITY="YES", SWIFT_ACTIVE_COMPILATION_CONDITIONS="$(inherited) DEBUG")
        values.append(add("config:" + name + mode, "XCBuildConfiguration", **fields))
    return add("configlist:" + name, "XCConfigurationList", buildConfigurations=values, defaultConfigurationIsVisible="0", defaultConfigurationName="Release")

for name, target, config, product_type in (("ScreenPilot", app_id, "App", "application"), ("ScreenPilotWidget", widget_id, "Widget", "app-extension"), ("ScreenPilotTests", tests_id, "Tests", "bundle.unit-test")):
    paths = [p for p in all_files if p.endswith(".swift") and (p.startswith(name + "/") or (name != "ScreenPilotTests" and p.startswith("Shared/")))]
    sources = add("sources:" + name, "PBXSourcesBuildPhase", buildActionMask="2147483647", files=[build_file(name + p, fileRef=all_files[p]) for p in paths], runOnlyForDeploymentPostprocessing="0")
    resources = []
    if name == "ScreenPilot":
        resources.append(build_file("privacy", fileRef=all_files["ScreenPilot/PrivacyInfo.xcprivacy"]))
        if "ScreenPilot/Assets.xcassets" in all_files:
            resources.append(build_file("assets", fileRef=all_files["ScreenPilot/Assets.xcassets"]))
    resource_phase = add("resources:" + name, "PBXResourcesBuildPhase", buildActionMask="2147483647", files=resources, runOnlyForDeploymentPostprocessing="0")
    packages = []
    framework_files = []
    if name != "ScreenPilotWidget":
        prod = add("core:" + name, "XCSwiftPackageProductDependency", package=package, productName="ScreenPilotCore")
        packages.append(prod)
        framework_files.append(build_file("core:" + name, productRef=prod))
    frameworks = add("frameworks:" + name, "PBXFrameworksBuildPhase", buildActionMask="2147483647", files=framework_files, runOnlyForDeploymentPostprocessing="0")
    phases = [sources, frameworks, resource_phase]
    dependencies = []
    if name == "ScreenPilot":
        embed_file = build_file("embedwidget", fileRef=products["ScreenPilotWidget"], settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]})
        phases.append(add("embed", "PBXCopyFilesBuildPhase", buildActionMask="2147483647", dstPath="", dstSubfolderSpec="13", files=[embed_file], name="Embed App Extensions", runOnlyForDeploymentPostprocessing="0"))
        dependencies.append(dependency("ScreenPilotWidget", widget_id))
    if name == "ScreenPilotTests":
        dependencies.append(dependency("ScreenPilot", app_id))
    add("target:" + name, "PBXNativeTarget", buildConfigurationList=configurations(name, "Config/" + config + ".xcconfig"), buildPhases=phases, buildRules=[], dependencies=dependencies, name=name, packageProductDependencies=packages, productName=name, productReference=products[name], productType="com.apple.product-type." + product_type)

add("project", "PBXProject", attributes={"BuildIndependentTargetsInParallel": "YES", "LastSwiftUpdateCheck": "2710", "LastUpgradeCheck": "2710", "TargetAttributes": {app_id: {"CreatedOnToolsVersion": "27.1", "SystemCapabilities": {"com.apple.BackgroundModes": {"enabled": "1"}}}, widget_id: {"CreatedOnToolsVersion": "27.1"}, tests_id: {"CreatedOnToolsVersion": "27.1", "TestTargetID": app_id}}}, buildConfigurationList=configurations("Project"), compatibilityVersion="Xcode 14.0", developmentRegion="zh-Hans", hasScannedForEncodings="0", knownRegions=["zh-Hans", "en", "Base"], mainGroup=main_group, packageReferences=[package], productRefGroup=product_group, projectDirPath="", projectRoot="", targets=[app_id, widget_id, tests_id])

def encode(value, indent=0):
    if isinstance(value, dict):
        return "{\n" + "".join("\t" * (indent + 1) + json.dumps(str(k)) + " = " + encode(v, indent + 1) + ";\n" for k, v in value.items()) + "\t" * indent + "}"
    if isinstance(value, list):
        return "(" + ", ".join(encode(v, indent) for v in value) + ")"
    return json.dumps(str(value), ensure_ascii=False)

project = ROOT / "ScreenPilot.xcodeproj"
project.mkdir(exist_ok=True)
(project / "project.pbxproj").write_text("// !$*UTF8*$!\n" + encode({"archiveVersion": "1", "classes": {}, "objectVersion": "56", "objects": objects, "rootObject": project_id}) + "\n")
scheme_dir = project / "xcshareddata" / "xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
app_ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_id}" BuildableName="ScreenPilot.app" BlueprintName="ScreenPilot" ReferencedContainer="container:ScreenPilot.xcodeproj"/>'
test_ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{tests_id}" BuildableName="ScreenPilotTests.xctest" BlueprintName="ScreenPilotTests" ReferencedContainer="container:ScreenPilot.xcodeproj"/>'
(scheme_dir / "ScreenPilot.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2710" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{test_ref}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print("Generated ScreenPilot.xcodeproj (app, Live Activity extension, native tests).")
