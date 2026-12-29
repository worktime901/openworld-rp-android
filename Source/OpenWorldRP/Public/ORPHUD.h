#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "ORPHUD.generated.h"

class UORPHUDWidget;

/** Creates the C++ UMG HUD widget at runtime; keeps GameMode->HUDClass wiring trivial. */
UCLASS()
class AORPHUD : public AHUD
{
	GENERATED_BODY()

public:
	virtual void BeginPlay() override;

	void AddChatLine(const FString& Line);
	void RefreshStats();
	void ToggleChatInput();
	UORPHUDWidget* GetORPWidget() const { return ORPWidget.Get(); }

private:
	TObjectPtr<UORPHUDWidget> ORPWidget;
};
