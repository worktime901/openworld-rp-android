#include "ORPHUD.h"
#include "ORPHUDWidget.h"
#include "Blueprint/UserWidget.h"

void AORPHUD::BeginPlay()
{
	Super::BeginPlay();

	if (!ORPWidget && PlayerOwner)
	{
		ORPWidget = CreateWidget<UORPHUDWidget>(PlayerOwner, UORPHUDWidget::StaticClass());
		if (ORPWidget)
		{
			ORPWidget->AddToViewport(10);
		}
	}
}

void AORPHUD::AddChatLine(const FString& Line)
{
	if (ORPWidget) ORPWidget->AddChatLine(Line);
}

void AORPHUD::RefreshStats()
{
	if (ORPWidget) ORPWidget->RefreshStatsText();
}

void AORPHUD::ToggleChatInput()
{
	if (ORPWidget) ORPWidget->ToggleChatInput();
}
