#pragma once

#include "CoreMinimal.h"
#include "Modules/ModuleManager.h"

class FOpenWorldRPModule : public IModuleInterface
{
public:
	virtual void StartupModule() override;
	virtual void ShutdownModule() override;
};

inline FString ORP_GetProjectVersionString()
{
	return TEXT("OpenWorldRP 0.1.0 (UE5 / Android)");
}
