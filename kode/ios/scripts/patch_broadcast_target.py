#!/usr/bin/env python3
"""Add Shared sources and the KODEBroadcast extension to the existing Xcode project."""
from __future__ import annotations

from pathlib import Path

PBX = Path(__file__).resolve().parents[1] / "KODE.xcodeproj" / "project.pbxproj"

IDS = {
    "ipc_ref": "A11CE0015C8EE0015A8E0001",
    "ipc_build_app": "A11CE0025C8EE0015A8E0002",
    "ipc_build_ext": "A11CE0035C8EE0015A8E0003",
    "bcast_swift_ref": "A11CE0045C8EE0015A8E0004",
    "bcast_swift_build": "A11CE0055C8EE0015A8E0005",
    "viewer_ref": "A11CE0065C8EE0015A8E0006",
    "viewer_build": "A11CE0075C8EE0015A8E0007",
    "recv_ref": "A11CE0085C8EE0015A8E0008",
    "recv_build": "A11CE0095C8EE0015A8E0009",
    "ext_info_ref": "A11CE00A5C8EE0015A8E000A",
    "ext_ent_ref": "A11CE00B5C8EE0015A8E000B",
    "ext_product": "A11CE00C5C8EE0015A8E000C",
    "ext_target": "A11CE00D5C8EE0015A8E000D",
    "ext_sources": "A11CE00E5C8EE0015A8E000E",
    "ext_frameworks": "A11CE00F5C8EE0015A8E000F",
    "ext_cfg_list": "A11CE0105C8EE0015A8E0010",
    "ext_debug": "A11CE0115C8EE0015A8E0011",
    "ext_release": "A11CE0125C8EE0015A8E0012",
    "embed_phase": "A11CE0135C8EE0015A8E0013",
    "embed_build": "A11CE0145C8EE0015A8E0014",
    "dep_ext": "A11CE0155C8EE0015A8E0015",
    "proxy_ext": "A11CE0165C8EE0015A8E0016",
    "shared_group": "A11CE0175C8EE0015A8E0017",
    "bcast_group": "A11CE0185C8EE0015A8E0018",
    "xcconfig_ref": "A11CE0195C8EE0015A8E0019",
}


def main() -> None:
    text = PBX.read_text()
    if IDS["ext_target"] in text:
        print("Broadcast target already present")
        return

    file_refs = f"""
		{IDS["ipc_ref"]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ScreenShareIPC.swift; sourceTree = "<group>"; }};
		{IDS["bcast_swift_ref"]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SampleHandler.swift; sourceTree = "<group>"; }};
		{IDS["viewer_ref"]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ScreenShareViewer.swift; sourceTree = "<group>"; }};
		{IDS["recv_ref"]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = BroadcastScreenShare.swift; sourceTree = "<group>"; }};
		{IDS["ext_info_ref"]} = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};
		{IDS["ext_ent_ref"]} = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = KODEBroadcast.entitlements; sourceTree = "<group>"; }};
		{IDS["ext_product"]} = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = KODEBroadcast.appex; sourceTree = BUILT_PRODUCTS_DIR; }};
		{IDS["xcconfig_ref"]} = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; name = TestFlight.xcconfig; path = Config/TestFlight.xcconfig; sourceTree = "<group>"; }};
"""
    build_files = f"""
		{IDS["ipc_build_app"]} = {{isa = PBXBuildFile; fileRef = {IDS["ipc_ref"]}; }};
		{IDS["ipc_build_ext"]} = {{isa = PBXBuildFile; fileRef = {IDS["ipc_ref"]}; }};
		{IDS["bcast_swift_build"]} = {{isa = PBXBuildFile; fileRef = {IDS["bcast_swift_ref"]}; }};
		{IDS["viewer_build"]} = {{isa = PBXBuildFile; fileRef = {IDS["viewer_ref"]}; }};
		{IDS["recv_build"]} = {{isa = PBXBuildFile; fileRef = {IDS["recv_ref"]}; }};
		{IDS["embed_build"]} = {{isa = PBXBuildFile; fileRef = {IDS["ext_product"]}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};
"""
    groups = f"""
		{IDS["shared_group"]} = {{isa = PBXGroup; children = ({IDS["ipc_ref"]}); name = Shared; path = Shared; sourceTree = "<group>"; }};
		{IDS["bcast_group"]} = {{isa = PBXGroup; children = ({IDS["bcast_swift_ref"]}, {IDS["ext_info_ref"]}, {IDS["ext_ent_ref"]}); path = KODEBroadcast; sourceTree = "<group>"; }};
"""
    phases = f"""
		{IDS["ext_sources"]} = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({IDS["bcast_swift_build"]}, {IDS["ipc_build_ext"]}); runOnlyForDeploymentPostprocessing = 0; }};
		{IDS["ext_frameworks"]} = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};
		{IDS["embed_phase"]} = {{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({IDS["embed_build"]}); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0; }};
		{IDS["proxy_ext"]} = {{isa = PBXContainerItemProxy; containerPortal = 98F54143AB4E86B28C3AFEE0; proxyType = 1; remoteGlobalIDString = {IDS["ext_target"]}; remoteInfo = KODEBroadcast; }};
		{IDS["dep_ext"]} = {{isa = PBXTargetDependency; target = {IDS["ext_target"]}; targetProxy = {IDS["proxy_ext"]}; }};
"""
    ext_settings = """
				APPLICATION_EXTENSION_API_ONLY = YES;
				CODE_SIGN_ENTITLEMENTS = KODEBroadcast/KODEBroadcast.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = R2LHCCP78B;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = KODEBroadcast/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks";
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = app.kode.messenger.R2LHCCP78B.broadcast;
				PRODUCT_NAME = KODEBroadcast;
				SDKROOT = iphoneos;
				SKIP_INSTALL = YES;
				TARGETED_DEVICE_FAMILY = 1;
    """
    configs = f"""
		{IDS["ext_debug"]} = {{isa = XCBuildConfiguration; buildSettings = {{{ext_settings} ONLY_ACTIVE_ARCH = YES; }}; name = Debug; }};
		{IDS["ext_release"]} = {{isa = XCBuildConfiguration; buildSettings = {{{ext_settings} ONLY_ACTIVE_ARCH = NO; }}; name = Release; }};
		{IDS["ext_cfg_list"]} = {{isa = XCConfigurationList; buildConfigurations = ({IDS["ext_debug"]}, {IDS["ext_release"]}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};
		{IDS["ext_target"]} = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {IDS["ext_cfg_list"]};
			buildPhases = ({IDS["ext_sources"]}, {IDS["ext_frameworks"]});
			buildRules = ();
			dependencies = ();
			name = KODEBroadcast;
			productName = KODEBroadcast;
			productReference = {IDS["ext_product"]};
			productType = "com.apple.product-type.app-extension";
		}};
"""

    text = text.replace(
        "/* Begin PBXBuildFile section */",
        "/* Begin PBXBuildFile section */" + build_files,
    ) if "/* Begin PBXBuildFile section */" in text else text.replace(
        "\t\t704C29584A646391515CCD22 = {isa = PBXBuildFile; fileRef = FE0AB1DFE9F4BF00282D0633; };",
        build_files + "\t\t704C29584A646391515CCD22 = {isa = PBXBuildFile; fileRef = FE0AB1DFE9F4BF00282D0633; };",
    )

    text = text.replace(
        "\t\t2A114082214086F837C11DE8 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = KODEAppTests.swift; sourceTree = \"<group>\"; };",
        "\t\t2A114082214086F837C11DE8 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = KODEAppTests.swift; sourceTree = \"<group>\"; };" + file_refs,
    )

    text = text.replace(
        "83AEFCA79E5287A0DB030B83 = {isa = PBXGroup; children = (",
        "83AEFCA79E5287A0DB030B83 = {isa = PBXGroup; children = (" + IDS["recv_ref"] + ", " + IDS["viewer_ref"] + ", ",
    )
    text = text.replace(
        "AB48CFA305015276AB5620D4 = {isa = PBXGroup; children = (83AEFCA79E5287A0DB030B83, 8C35799A97AD3FA99FA2EDFE, 692092DE1C1C8624E142B71D); sourceTree = \"<group>\"; };",
        "AB48CFA305015276AB5620D4 = {isa = PBXGroup; children = (83AEFCA79E5287A0DB030B83, " + IDS["shared_group"] + ", " + IDS["bcast_group"] + ", 8C35799A97AD3FA99FA2EDFE, " + IDS["xcconfig_ref"] + ", 692092DE1C1C8624E142B71D); sourceTree = \"<group>\"; };",
    )
    text = text.replace(
        "\t\t692092DE1C1C8624E142B71D = {isa = PBXGroup; children = (845F65209D19F1E91A3C573D, 05B4B09660ED39C148591D26); name = Products; sourceTree = \"<group>\"; };",
        "\t\t692092DE1C1C8624E142B71D = {isa = PBXGroup; children = (845F65209D19F1E91A3C573D, 05B4B09660ED39C148591D26, " + IDS["ext_product"] + "); name = Products; sourceTree = \"<group>\"; };",
    )
    text = text.replace(
        "\t\t8C35799A97AD3FA99FA2EDFE = {isa = PBXGroup; children = (2A114082214086F837C11DE8); path = KODETests; sourceTree = \"<group>\"; };",
        "\t\t8C35799A97AD3FA99FA2EDFE = {isa = PBXGroup; children = (2A114082214086F837C11DE8); path = KODETests; sourceTree = \"<group>\"; };" + groups,
    )

    text = text.replace(
        "9E199EDCB17B4C967EDEA5CE = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (",
        "9E199EDCB17B4C967EDEA5CE = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ("
        + IDS["ipc_build_app"] + ", " + IDS["viewer_build"] + ", " + IDS["recv_build"] + ", ",
    )
    text = text.replace(
        "\t\t788015C253EC9F9C5132A6AA = {\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = 3CC201F9AC800BDE2716E489;\n\t\t\tbuildPhases = (9E199EDCB17B4C967EDEA5CE, FE7006A0F8A8753331FC7CCD, AB2660E5E1235C14F8623B10);\n\t\t\tbuildRules = ();\n\t\t\tdependencies = ();",
        "\t\t788015C253EC9F9C5132A6AA = {\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = 3CC201F9AC800BDE2716E489;\n\t\t\tbuildPhases = (9E199EDCB17B4C967EDEA5CE, FE7006A0F8A8753331FC7CCD, AB2660E5E1235C14F8623B10, " + IDS["embed_phase"] + ");\n\t\t\tbuildRules = ();\n\t\t\tdependencies = (" + IDS["dep_ext"] + ");",
    )
    text = text.replace(
        "\t\t\ttargets = (788015C253EC9F9C5132A6AA, A7609FE35ECC3B7B0EC3C967);",
        "\t\t\ttargets = (788015C253EC9F9C5132A6AA, " + IDS["ext_target"] + ", A7609FE35ECC3B7B0EC3C967);",
    )
    text = text.replace(
        "PRODUCT_BUNDLE_IDENTIFIER = app.kode.messenger;",
        "PRODUCT_BUNDLE_IDENTIFIER = app.kode.messenger.R2LHCCP78B;\n\t\t\t\tDEVELOPMENT_TEAM = R2LHCCP78B;",
    )
    text = text.replace(
        "\t\tA7609FE35ECC3B7B0EC3C967 = {",
        phases + configs + "\t\tA7609FE35ECC3B7B0EC3C967 = {",
    )

    PBX.write_text(text)
    print(f"Patched {PBX}")


if __name__ == "__main__":
    main()
