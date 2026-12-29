#pragma once

#include "CoreMinimal.h"
#include "Blueprint/UserWidget.h"
#include "ORPHUDWidget.generated.h"

class UTextBlock;
class UEditableTextBox;
class UButton;
class AORPPlayerController;
class AORPCharacter;

/**
 * All-UMG HUD built in C++ so the game works without any pre-made Widget Blueprint assets:
 *  - top-left: RP name / level / money / job
 *  - bottom-left: chat log + chat input (Enter/T)
 *  - bottom-right: speedometer + big touch buttons (Interact / Jump / Sprint)
 *  - centre-bottom: contextual prompt ("Press E to enter vehicle")
 */
UCLASS()
class UORPHUDWidget : public UUserWidget
{
	GENERATED_BODY()

public:
	void AddChatLine(const FString& Line);
	void RefreshStatsText();
	void ToggleChatInput();
	bool IsChatInputOpen() const { return bChatInputOpen; }
	FString ConsumeChatInputText();

protected:
	virtual void NativeConstruct() override;
	virtual void NativeTick(const FGeometry& MyGeometry, float InDeltaTime) override;

private:
	void BuildUI();
	void UpdateStatsAndSpeed();
	AORPPlayerController* GetORPController() const;
	AORPCharacter* GetORPCharacter() const;

	TObjectPtr<UTextBlock> StatsText;
	TObjectPtr<UTextBlock> ChatText;
	TObjectPtr<UTextBlock> SpeedText;
	TObjectPtr<UTextBlock> PromptText;
	TObjectPtr<UEditableTextBox> ChatInputBox;
	TObjectPtr<UButton> ChatSendButton;

	FString ChatBuffer;
	bool bChatInputOpen = false;
	bool bSprintToggle = false;
	float StatsUpdateTimer = 0.0f;
};
