using UnrealBuildTool;

public class OpenWorldRP : ModuleRules
{
	public OpenWorldRP(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core",
			"CoreUObject",
			"Engine",
			"InputCore",
			"UMG",
			"Slate",
			"SlateCore",
			"OnlineSubsystem",
			"Json",
			"JsonUtilities"
		});

		PrivateDependencyModuleNames.AddRange(new string[]
		{
			"ApplicationCore"
		});

		// Android: keep symbols lean for the first downloadable build.
		if (Target.Platform == UnrealTargetPlatform.Android)
		{
			bEnableExceptions = false;
			bUseUnity = true;
		}
	}
}
