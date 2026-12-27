#!/usr/bin/env python3
"""Generate a clean KODE.xcodeproj that opens in Xcode without XcodeGen."""
from __future__ import annotations

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROJ = ROOT / "KODE.xcodeproj"
SRC = ROOT / "KODE"
TESTS = ROOT / "KODETests"


def uid(name: str) -> str:
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def collect(folder: Path, suffixes: tuple[str, ...]) -> list[Path]:
    files: list[Path] = []
    for path in sorted(folder.rglob("*")):
        if path.is_file() and path.suffix in suffixes:
            files.append(path)
    return files


def main() -> None:
    swift_files = collect(SRC, (".swift",))
    resource_files = [
        SRC / "Assets.xcassets",
        SRC / "PrivacyInfo.xcprivacy",
        *collect(SRC, (".wav",)),
    ]
    test_files = collect(TESTS, (".swift",))

    objects: list[str] = []

    def add(oid: str, body: str) -> None:
        objects.append(f"\t\t{oid} = {body};")

    project_id = uid("project")
    target_id = uid("target.KODE")
    test_target_id = uid("target.KODETests")
    sources_phase = uid("phase.sources")
    resources_phase = uid("phase.resources")
    frameworks_phase = uid("phase.frameworks")
    test_sources = uid("phase.test.sources")
    test_frameworks = uid("phase.test.frameworks")
    product_app = uid("product.app")
    product_test = uid("product.test")
    main_group = uid("group.main")
    kode_group = uid("group.kode")
    tests_group = uid("group.tests")
    products_group = uid("group.products")
    package_ref = uid("pkg.KODECore")
    webrtc_ref = uid("pkg.WebRTC")
    package_product = uid("pkg.product.KODECore")
    webrtc_product = uid("pkg.product.WebRTC")
    package_product_test = uid("pkg.product.KODECore.tests")
    config_list_proj = uid("cfglist.proj")
    config_list_tgt = uid("cfglist.tgt")
    config_list_test = uid("cfglist.test")
    debug_proj = uid("cfg.proj.debug")
    release_proj = uid("cfg.proj.release")
    debug_tgt = uid("cfg.tgt.debug")
    release_tgt = uid("cfg.tgt.release")
    debug_test = uid("cfg.test.debug")
    release_test = uid("cfg.test.release")
    dep_test = uid("dep.test")
    proxy_test = uid("proxy.test")

    file_refs: dict[Path, str] = {}
    build_files: dict[Path, str] = {}

    for path in swift_files + resource_files + [SRC / "Info.plist", SRC / "KODE.entitlements"]:
        file_refs[path] = uid(f"ref.{path.relative_to(ROOT)}")
    for path in test_files:
        file_refs[path] = uid(f"ref.{path.relative_to(ROOT)}")
    for path in swift_files + resource_files:
        build_files[path] = uid(f"build.{path.relative_to(ROOT)}")
    for path in test_files:
        build_files[path] = uid(f"build.{path.relative_to(ROOT)}")

    add(product_app, "{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = KODE.app; sourceTree = BUILT_PRODUCTS_DIR; }")
    add(product_test, "{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = KODETests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }")

    for path, oid in file_refs.items():
        rel = path.name
        if path.suffix == ".swift":
            ftype = "sourcecode.swift"
        elif path.suffix == ".plist":
            ftype = "text.plist.xml"
        elif path.suffix == ".entitlements":
            ftype = "text.plist.entitlements"
        elif path.suffix == ".xcprivacy":
            ftype = "text.xml"
        elif path.name.endswith(".xcassets"):
            ftype = "folder.assetcatalog"
        elif path.suffix == ".wav":
            ftype = "audio.wav"
        else:
            ftype = "text"
        add(oid, f"{{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {rel}; sourceTree = \"<group>\"; }}")

    for path, oid in build_files.items():
        add(oid, f"{{isa = PBXBuildFile; fileRef = {file_refs[path]}; }}")

    kode_children = ", ".join(file_refs[p] for p in swift_files + resource_files + [SRC / "Info.plist", SRC / "KODE.entitlements"])
    test_children = ", ".join(file_refs[p] for p in test_files)
    add(kode_group, f"{{isa = PBXGroup; children = ({kode_children}); path = KODE; sourceTree = \"<group>\"; }}")
    add(tests_group, f"{{isa = PBXGroup; children = ({test_children}); path = KODETests; sourceTree = \"<group>\"; }}")
    add(products_group, f"{{isa = PBXGroup; children = ({product_app}, {product_test}); name = Products; sourceTree = \"<group>\"; }}")
    add(main_group, f"{{isa = PBXGroup; children = ({kode_group}, {tests_group}, {products_group}); sourceTree = \"<group>\"; }}")

    src_list = ", ".join(build_files[p] for p in swift_files)
    res_list = ", ".join(build_files[p] for p in resource_files)
    test_list = ", ".join(build_files[p] for p in test_files)
    add(sources_phase, f"{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({src_list}); runOnlyForDeploymentPostprocessing = 0; }}")
    add(resources_phase, f"{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({res_list}); runOnlyForDeploymentPostprocessing = 0; }}")
    add(frameworks_phase, f"{{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({package_product}, {webrtc_product}); runOnlyForDeploymentPostprocessing = 0; }}")
    add(test_sources, f"{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({test_list}); runOnlyForDeploymentPostprocessing = 0; }}")
    add(test_frameworks, f"{{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({package_product_test},); runOnlyForDeploymentPostprocessing = 0; }}")

    add(package_ref, "{isa = XCLocalSwiftPackageReference; relativePath = Packages/KODECore; }")
    add(webrtc_ref, "{isa = XCRemoteSwiftPackageReference; repositoryURL = \"https://github.com/webrtc-sdk/Specs.git\"; requirement = {kind = exactVersion; version = 150.7871.10; }; }")
    add(package_product, "{isa = PBXBuildFile; productRef = " + uid("pkgref.KODECore") + "; }")
    add(webrtc_product, "{isa = PBXBuildFile; productRef = " + uid("pkgref.WebRTC") + "; }")
    add(package_product_test, "{isa = PBXBuildFile; productRef = " + uid("pkgref.KODECore.tests") + "; }")
    add(uid("pkgref.KODECore"), "{isa = XCSwiftPackageProductDependency; package = " + package_ref + "; productName = KODECore; }")
    add(uid("pkgref.WebRTC"), "{isa = XCSwiftPackageProductDependency; package = " + webrtc_ref + "; productName = WebRTC; }")
    add(uid("pkgref.KODECore.tests"), "{isa = XCSwiftPackageProductDependency; package = " + package_ref + "; productName = KODECore; }")

    add(proxy_test, f"{{isa = PBXContainerItemProxy; containerPortal = {project_id}; proxyType = 1; remoteGlobalIDString = {target_id}; remoteInfo = KODE; }}")
    add(dep_test, f"{{isa = PBXTargetDependency; target = {target_id}; targetProxy = {proxy_test}; }}")

    add(target_id, f"""{{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_tgt};
			buildPhases = ({sources_phase}, {frameworks_phase}, {resources_phase});
			buildRules = ();
			dependencies = ();
			name = KODE;
			packageProductDependencies = ({uid("pkgref.KODECore")}, {uid("pkgref.WebRTC")});
			productName = KODE;
			productReference = {product_app};
			productType = "com.apple.product-type.application";
		}}""")
    add(test_target_id, f"""{{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_test};
			buildPhases = ({test_sources}, {test_frameworks});
			buildRules = ();
			dependencies = ({dep_test});
			name = KODETests;
			packageProductDependencies = ({uid("pkgref.KODECore.tests")});
			productName = KODETests;
			productReference = {product_test};
			productType = "com.apple.product-type.bundle.unit-test";
		}}""")

    common_proj = """
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_NO_COMMON_BLOCKS = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				SDKROOT = iphoneos;
				SWIFT_VERSION = 5.0;
    """
    add(debug_proj, f"{{isa = XCBuildConfiguration; buildSettings = {{{common_proj} ONLY_ACTIVE_ARCH = YES; SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG; SWIFT_OPTIMIZATION_LEVEL = \"-Onone\"; }}; name = Debug; }}")
    add(release_proj, f"{{isa = XCBuildConfiguration; buildSettings = {{{common_proj} ARCHS = \"$(ARCHS_STANDARD)\"; ONLY_ACTIVE_ARCH = NO; SWIFT_COMPILATION_MODE = wholemodule; }}; name = Release; }}")
    add(config_list_proj, f"{{isa = XCConfigurationList; buildConfigurations = ({debug_proj}, {release_proj}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")

    tgt_settings = """
				ARCHS = "$(ARCHS_STANDARD)";
				ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "AppIconGraphite AppIconPaper AppIconSlate";
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES;
				CODE_SIGN_ENTITLEMENTS = KODE/KODE.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = "";
				ENABLE_TESTABILITY = YES;
				GENERATE_INFOPLIST_FILE = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				INFOPLIST_FILE = KODE/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = app.kode.messenger;
				PRODUCT_NAME = KODE;
				SDKROOT = iphoneos;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SUPPORTS_MACCATALYST = NO;
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
    """
    add(debug_tgt, f"{{isa = XCBuildConfiguration; buildSettings = {{{tgt_settings} ONLY_ACTIVE_ARCH = YES; }}; name = Debug; }}")
    add(release_tgt, f"{{isa = XCBuildConfiguration; buildSettings = {{{tgt_settings} ONLY_ACTIVE_ARCH = NO; }}; name = Release; }}")
    add(config_list_tgt, f"{{isa = XCConfigurationList; buildConfigurations = ({debug_tgt}, {release_tgt}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")

    test_settings = """
				ARCHS = "$(ARCHS_STANDARD)";
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = app.kode.messenger.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SDKROOT = iphoneos;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/KODE.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/KODE";
    """
    add(debug_test, f"{{isa = XCBuildConfiguration; buildSettings = {{{test_settings} ONLY_ACTIVE_ARCH = YES; }}; name = Debug; }}")
    add(release_test, f"{{isa = XCBuildConfiguration; buildSettings = {{{test_settings} ONLY_ACTIVE_ARCH = NO; }}; name = Release; }}")
    add(config_list_test, f"{{isa = XCConfigurationList; buildConfigurations = ({debug_test}, {release_test}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")

    add(project_id, f"""{{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1500;
				LastUpgradeCheck = 1500;
			}};
			buildConfigurationList = {config_list_proj};
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = tr;
			hasScannedForEncodings = 0;
			knownRegions = (tr, en, de, es, fr, ru, ar, "zh-Hans", ja, pt, Base);
			mainGroup = {main_group};
			packageReferences = ({package_ref}, {webrtc_ref});
			productRefGroup = {products_group};
			projectDirPath = "";
			projectRoot = "";
			targets = ({target_id}, {test_target_id});
		}}""")

    pbx = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 56;\n\tobjects = {\n"
    pbx += "\n".join(objects)
    pbx += f"\n\t}};\n\trootObject = {project_id};\n}}\n"

    PROJ.mkdir(exist_ok=True)
    (PROJ / "project.pbxproj").write_text(pbx)

    scheme_dir = PROJ / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / "KODE.xcscheme").write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target_id}" BuildableName = "KODE.app" BlueprintName = "KODE" ReferencedContainer = "container:KODE.xcodeproj"/>
         </BuildActionEntry>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "NO" buildForProfiling = "NO" buildForArchiving = "NO" buildForAnalyzing = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{test_target_id}" BuildableName = "KODETests.xctest" BlueprintName = "KODETests" ReferencedContainer = "container:KODE.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{test_target_id}" BuildableName = "KODETests.xctest" BlueprintName = "KODETests" ReferencedContainer = "container:KODE.xcodeproj"/>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target_id}" BuildableName = "KODE.app" BlueprintName = "KODE" ReferencedContainer = "container:KODE.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target_id}" BuildableName = "KODE.app" BlueprintName = "KODE" ReferencedContainer = "container:KODE.xcodeproj"/>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug"/>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"/>
</Scheme>
""")
    print(f"Wrote {PROJ}")


if __name__ == "__main__":
    main()
