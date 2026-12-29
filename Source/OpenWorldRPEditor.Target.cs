using UnrealBuildTool;
using System.Collections.Generic;

public class OpenWorldRPEditorTarget : TargetRules
{
	public OpenWorldRPEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.V5;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.AddRange(new string[] { "OpenWorldRP" });
	}
}
