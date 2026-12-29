#include "OpenWorldRP.h"

#include "Misc/BuildVersion.h"

#define LOCTEXT_NAMESPACE "FOpenWorldRPModule"

void FOpenWorldRPModule::StartupModule()
{
	UE_LOG(LogTemp, Log, TEXT("OpenWorldRP module started (Engine branch %s)"), *GetEngineVersion().ToString());
}

void FOpenWorldRPModule::ShutdownModule()
{
}

#undef LOCTEXT_NAMESPACE

IMPLEMENT_PRIMARY_GAME_MODULE(FOpenWorldRPModule, OpenWorldRP, "OpenWorldRP");
