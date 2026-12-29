#include "ORPHUDWidget.h"
#include "ORPPlayerController.h"
#include "ORPPlayerState.h"
#include "ORPCharacter.h"
#include "ORPVehicle.h"
#include "Blueprint/WidgetTree.h"
#include "Components/Button.h"
#include "Components/CanvasPanel.h"
#include "Components/CanvasPanelSlot.h"
#include "Components/EditableTextBox.h"
#include "Components/HorizontalBox.h"
#include "Components/HorizontalBoxSlot.h"
#include "Components/TextBlock.h"
#include "Engine/Font.h"
#include "Engine/World.h"
#include "Kismet/GameplayStatics.h"

namespace
{
	FSlateFontInfo MakeFont(int32 Size)
	{
		FSlateFontInfo Font;
		Font.FontObject = LoadObject<UFont>(nullptr, TEXT("/Engine/EngineFonts/Roboto.Roboto"));
		Font.Size = Size;
		return Font;
	}

	UCanvasPanelSlot* AddToCanvas(UWidget* Child, UCanvasPanel* Canvas, FVector2D AnchorMin, FVector2D AnchorMax,
		FVector2D OffsetMin, FVector2D OffsetMax, FVector2D Alignment = FVector2D(0.0f, 0.0f))
	{
		UCanvasPanelSlot* Slot = Cast<UCanvasPanelSlot>(Canvas->AddChildToCanvas(Child));
		if (Slot)
		{
			Slot->SetAnchors(FAnchors(AnchorMin, AnchorMax));
			Slot->SetAlignment(Alignment);
			// Callers pass desired left/top and right/bottom edge positions
			// relative to the anchor; CanvasPanelSlot margins for the right/bottom
			// edges are distances *inwards* from the anchor, hence the negation.
			Slot->SetOffsets(FMargin(OffsetMin.X, OffsetMin.Y, -OffsetMax.X, -OffsetMax.Y));
			Slot->SetAutoSize(false);
		}
		return Slot;
	}

	UTextBlock* MakeLabel(UWidgetTree* Tree, const FString& Name, const FString& Text, int32 FontSize, FLinearColor Color)
	{
		UTextBlock* Label = Tree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass(), FName(*Name));
		Label->SetText(FText::FromString(Text));
		Label->SetFont(MakeFont(FontSize));
		Label->SetColorAndOpacity(FSlateColor(Color));
		Label->SetShadowOffset(FVector2D(1.5f, 1.5f));
		Label->SetShadowColorAndOpacity(FLinearColor::Black);
		return Label;
	}

	UButton* MakeButton(UWidgetTree* Tree, const FString& Name, const FString& Text)
	{
		UButton* Button = Tree->ConstructWidget<UButton>(UButton::StaticClass(), FName(*Name));
		UTextBlock* Label = MakeLabel(Tree, Name + TEXT("_Label"), Text, 16, FLinearColor::White);
		Label->SetJustification(ETextJustify::Center);
		Button->AddChild(Label);
		Button->SetPadding(FMargin(18.0f, 12.0f));
		return Button;
	}
}

void UORPHUDWidget::NativeConstruct()
{
	Super::NativeConstruct();
	BuildUI();
	RefreshStatsText();
}

void UORPHUDWidget::BuildUI()
{
	if (!WidgetTree) return;

	UCanvasPanel* Root = WidgetTree->ConstructWidget<UCanvasPanel>(UCanvasPanel::StaticClass(), TEXT("RootCanvas"));
	WidgetTree->RootWidget = Root;

	// Top-left player stats.
	StatsText = MakeLabel(WidgetTree, TEXT("StatsText"), TEXT("Player"), 18, FLinearColor::White);
	AddToCanvas(StatsText, Root, FVector2D(0, 0), FVector2D(0, 0), FVector2D(16, 12), FVector2D(420, 90));

	// Centre crosshair dot.
	UTextBlock* Crosshair = MakeLabel(WidgetTree, TEXT("Crosshair"), TEXT("•"), 20, FLinearColor(1, 1, 1, 0.7f));
	AddToCanvas(Crosshair, Root, FVector2D(0.5f, 0.5f), FVector2D(0.5f, 0.5f), FVector2D(-6, -14), FVector2D(12, 20));

	// Bottom-left chat log.
	ChatText = MakeLabel(WidgetTree, TEXT("ChatText"), TEXT(""), 15, FLinearColor::White);
	ChatText->SetAutoWrapText(true);
	AddToCanvas(ChatText, Root, FVector2D(0, 1), FVector2D(0, 1), FVector2D(16, -300), FVector2D(640, -56));

	// Chat input row (hidden until Enter/T).
	ChatInputBox = WidgetTree->ConstructWidget<UEditableTextBox>(UEditableTextBox::StaticClass(), TEXT("ChatInput"));
	ChatInputBox->SetHintText(FText::FromString(TEXT("Сообщение / команда (/help)...")));
	ChatInputBox->OnTextCommitted.AddLambda([this](const FText& Text, ETextCommit::Type CommitType) { (void)Text; if (CommitType == ETextCommit::OnEnter) { if (AORPPlayerController* PC = GetORPController()) PC->SubmitChatInput(); } });
	ChatInputBox->SetVisibility(ESlateVisibility::Collapsed);
	AddToCanvas(ChatInputBox, Root, FVector2D(0, 1), FVector2D(0, 1), FVector2D(16, -54), FVector2D(480, -12));

	ChatSendButton = MakeButton(WidgetTree, TEXT("ChatSend"), TEXT("Send"));
	ChatSendButton->SetVisibility(ESlateVisibility::Collapsed);
	AddToCanvas(ChatSendButton, Root, FVector2D(0, 1), FVector2D(0, 1), FVector2D(488, -54), FVector2D(574, -12));
	ChatSendButton->OnClicked.AddLambda([this]() { if (AORPPlayerController* PC = GetORPController()) PC->SubmitChatInput(); });

	// Context prompt above the buttons (enter vehicle etc).
	PromptText = MakeLabel(WidgetTree, TEXT("Prompt"), TEXT(""), 17, FLinearColor(1.0f, 0.9f, 0.35f));
	PromptText->SetJustification(ETextJustify::Center);
	AddToCanvas(PromptText, Root, FVector2D(0.5f, 1), FVector2D(0.5f, 1), FVector2D(-320, -170), FVector2D(320, -130));

	// Bottom-right: speed + touch buttons.
	SpeedText = MakeLabel(WidgetTree, TEXT("Speed"), TEXT(""), 26, FLinearColor::White);
	SpeedText->SetJustification(ETextJustify::Right);
	AddToCanvas(SpeedText, Root, FVector2D(1, 1), FVector2D(1, 1), FVector2D(-260, -150), FVector2D(-16, -104));

	UHorizontalBox* ButtonRow = WidgetTree->ConstructWidget<UHorizontalBox>(UHorizontalBox::StaticClass(), TEXT("TouchButtons"));
	AddToCanvas(ButtonRow, Root, FVector2D(1, 1), FVector2D(1, 1), FVector2D(-340, -96), FVector2D(-16, -16));

	auto AddButton = [this, ButtonRow](const FString& Name, const FString& Caption, TFunction<void()> Action)
	{
		UButton* Button = MakeButton(WidgetTree, Name, Caption);
		UHorizontalBoxSlot* Slot = Cast<UHorizontalBoxSlot>(ButtonRow->AddChildToHorizontalBox(Button));
		if (Slot)
		{
			Slot->SetPadding(FMargin(6.0f));
		}
		Button->OnClicked.AddLambda([Action]() { Action(); });
		return Button;
	};

	AddButton(TEXT("BtnInteract"), TEXT("E / Действие"), [this]()
	{
		if (AORPPlayerController* PC = GetORPController()) PC->RequestInteractPressed();
	});
	AddButton(TEXT("BtnJump"), TEXT("Прыжок"), [this]()
	{
		if (AORPCharacter* Character = GetORPCharacter()) Character->JumpPressed();
	});
	AddButton(TEXT("BtnSprint"), TEXT("Бег"), [this]()
	{
		bSprintToggle = !bSprintToggle;
		if (AORPCharacter* Character = GetORPCharacter()) Character->SetSprinting(bSprintToggle);
	});
}

void UORPHUDWidget::NativeTick(const FGeometry& MyGeometry, float InDeltaTime)
{
	Super::NativeTick(MyGeometry, InDeltaTime);

	StatsUpdateTimer -= InDeltaTime;
	if (StatsUpdateTimer <= 0.0f)
	{
		StatsUpdateTimer = 0.25f;
		UpdateStatsAndSpeed();
	}
}

AORPPlayerController* UORPHUDWidget::GetORPController() const
{
	return Cast<AORPPlayerController>(GetOwningPlayerPawn() ? GetOwningPlayer() : GetOwningPlayer());
}

AORPCharacter* UORPHUDWidget::GetORPCharacter() const
{
	APawn* Pawn = GetOwningPlayerPawn();
	return Cast<AORPCharacter>(Pawn);
}

void UORPHUDWidget::UpdateStatsAndSpeed()
{
	if (!StatsText) return;

	AORPPlayerController* PC = GetORPController();
	AORPCharacter* Character = GetORPCharacter();
	APawn* Pawn = GetOwningPlayerPawn();

	// Prompt + speed.
	if (PromptText)
	{
		FString Prompt;
		if (Character && !Character->IsInVehicle())
		{
			if (AORPVehicle* Near = Character->GetNearestVehicle(400.0f))
			{
				Prompt = UGameplayStatics::IsRunningOnDedicatedServer() ? TEXT("") :
					FString::Printf(TEXT("[E] Сесть в %s"), *Near->GetDisplayName());
			}
		}
		else if (Pawn && Pawn->IsA(AORPVehicle::StaticClass()))
		{
			Prompt = TEXT("[E] Выйти из машины");
		}
		PromptText->SetText(FText::FromString(Prompt));
	}

	if (SpeedText)
	{
		if (AORPVehicle* Vehicle = Cast<AORPVehicle>(Pawn))
		{
			SpeedText->SetText(FText::FromString(FString::Printf(TEXT("%.0f км/ч"), Vehicle->GetSpeedKmh())));
		}
		else
		{
			SpeedText->SetText(FText::FromString(TEXT("")));
		}
	}
	(void)PC;
	RefreshStatsText();
}

void UORPHUDWidget::RefreshStatsText()
{
	if (!StatsText) return;
	AORPPlayerController* PC = Cast<AORPPlayerController>(GetOwningPlayer());
	AORPPlayerState* State = PC ? Cast<AORPPlayerState>(PC->PlayerState) : nullptr;
	if (!State)
	{
		StatsText->SetText(FText::FromString(TEXT("OpenWorld RP")));
		return;
	}
	const FString Line1 = FString::Printf(TEXT("%s  |  LVL %d"), *State->GetRPName(), State->GetLevel());
	const FString Line2 = FString::Printf(TEXT("$%d   •   %s"), State->GetMoney(), *State->GetJobDisplayName());
	StatsText->SetText(FText::FromString(Line1 + TEXT("\n") + Line2));
}

void UORPHUDWidget::AddChatLine(const FString& Line)
{
	const int32 MaxLines = 12;
	TArray<FString> Lines;
	ChatBuffer.ParseIntoArrayLines(Lines);
	Lines.Add(Line);
	while (Lines.Num() > MaxLines) Lines.RemoveAt(0);
	ChatBuffer = FString::Join(Lines, TEXT("\n"));
	if (ChatText) ChatText->SetText(FText::FromString(ChatBuffer));
}

void UORPHUDWidget::ToggleChatInput()
{
	bChatInputOpen = !bChatInputOpen;
	const ESlateVisibility Vis = bChatInputOpen ? ESlateVisibility::Visible : ESlateVisibility::Collapsed;
	if (ChatInputBox)
	{
		ChatInputBox->SetVisibility(Vis);
		if (bChatInputOpen)
		{
			ChatInputBox->SetKeyboardFocus();
		}
	}
	if (ChatSendButton) ChatSendButton->SetVisibility(Vis);
}

FString UORPHUDWidget::ConsumeChatInputText()
{
	FString Text;
	if (ChatInputBox)
	{
		Text = ChatInputBox->GetText().ToString();
		ChatInputBox->SetText(FText::GetEmpty());
	}
	return Text;
}
mpty());
	}
	return Text;
}
