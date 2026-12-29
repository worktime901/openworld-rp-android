#include "ORPPlayerController.h"
#include "ORPCharacter.h"
#include "ORPVehicle.h"
#include "ORPGameMode.h"
#include "ORPPlayerState.h"
#include "ORPHUD.h"
#include "ORPHUDWidget.h"
#include "Engine/World.h"
#include "GameFramework/Pawn.h"
#include "InputCoreTypes.h"

AORPPlayerController::AORPPlayerController()
{
	bReplicates = true;
}

void AORPPlayerController::BeginPlay()
{
	Super::BeginPlay();
	// Touch controls are provided by HUD buttons + character touch areas.
	SetShowMouseCursor(false);
	InputTouchMode = ETouchInputMode::Absolute;
}

void AORPPlayerController::SetupInputComponent()
{
	Super::SetupInputComponent();

	if (InputComponent)
	{
		InputComponent->BindAction("Chat", IE_Pressed, this, &AORPPlayerController::ToggleChatInput);
	}
}

void AORPPlayerController::PlayerTick(float DeltaTime)
{
	Super::PlayerTick(DeltaTime);
	if (!IsLocalController()) return;

	// Driving: forward the stick/keys to the server at a throttled rate.
	if (AORPVehicle* Vehicle = Cast<AORPVehicle>(GetPawn()))
	{
		VehicleInputSendTimer -= DeltaTime;
		if (VehicleInputSendTimer <= 0.0f)
		{
			VehicleInputSendTimer = 0.05f; // 20 Hz input, server integrates at its tick
			const float Throttle = Vehicle->GetLocalThrottleInput(); // cached by vehicle bindings
			const float Steering = Vehicle->GetLocalSteeringInput();
			const bool bHandbrake = Vehicle->IsLocalHandbrake();
			ServerSetVehicleInput(Throttle, Steering, bHandbrake);
		}
	}
}

AORPHUD* AORPPlayerController::GetORPHUD() const
{
	return Cast<AORPHUD>(GetHUD());
}

void AORPPlayerController::RefreshHUDStatics()
{
	if (!IsLocalController()) return;
	if (AORPHUD* HUD = GetORPHUD())
	{
		HUD->RefreshStats();
	}
}

void AORPPlayerController::AddLocalChatLine(const FString& Line)
{
	if (AORPHUD* HUD = GetORPHUD())
	{
		HUD->AddChatLine(Line);
	}
}

void AORPPlayerController::ToggleChatInput()
{
	// If the box is open, Enter/T submits it; otherwise it opens.
	if (AORPHUD* HUD = GetORPHUD())
	{
		if (HUD->GetORPWidget() && HUD->GetORPWidget()->IsChatInputOpen())
		{
			SubmitChatInput();
		}
		else
		{
			HUD->ToggleChatInput(); // open
		}
	}
}

void AORPPlayerController::SubmitChatInput()
{
	AORPHUD* HUD = GetORPHUD();
	if (!HUD || !HUD->GetORPWidget() || !HUD->GetORPWidget()->IsChatInputOpen()) return;
	SendChatInputIfOpen();
	HUD->ToggleChatInput(); // close
}

void AORPPlayerController::SendChatInputIfOpen()
{
	AORPHUD* HUD = GetORPHUD();
	if (!HUD || !HUD->GetORPWidget()) return;
	const FString Text = HUD->GetORPWidget()->ConsumeChatInputText();
	if (!Text.IsEmpty())
	{
		ServerSendChatMessage(Text);
	}
}

void AORPPlayerController::RequestInteractPressed()
{
	if (!IsLocalController()) return;
	ServerRequestInteract();
}

// ---------------- Server RPCs ----------------

bool AORPPlayerController::ServerSendChatMessage_Validate(FString Text)
{
	return Text.Len() <= 300;
}

void AORPPlayerController::ServerSendChatMessage_Implementation(FString Text)
{
	if (!HasAuthority()) return;
	Text = Text.TrimStartAndEnd();
	if (Text.IsEmpty()) return;
	Text.LeftChopInline(FMath::Max(0, Text.Len() - 250));

	if (AORPGameMode* GM = GetWorld() ? Cast<AORPGameMode>(GetWorld()->GetAuthGameMode()) : nullptr)
	{
		GM->HandleChatInput(this, Text);
	}
}

void AORPPlayerController::ServerRequestInteract_Implementation()
{
	if (!HasAuthority()) return;

	if (AORPCharacter* Character = Cast<AORPCharacter>(GetPawn()))
	{
		if (!Character->IsInVehicle())
		{
			if (AORPVehicle* Vehicle = Character->GetNearestVehicle(550.0f))
			{
				Character->ServerEnterVehicle(Vehicle);
			}
		}
		else
		{
			Character->ServerExitVehicle(this);
		}
	}
	else if (AORPVehicle* Vehicle = Cast<AORPVehicle>(GetPawn()))
	{
		if (AORPCharacter* Driver = Vehicle->GetDriverCharacter())
		{
			Driver->ServerExitVehicle(this);
		}
	}
}

void AORPPlayerController::ServerSetVehicleInput_Implementation(float Throttle, float Steering, bool bHandbrake)
{
	if (!HasAuthority()) return;
	if (AORPVehicle* Vehicle = Cast<AORPVehicle>(GetPawn()))
	{
		Vehicle->ServerSetDriverInput(Throttle, Steering, bHandbrake);
	}
}

// ---------------- Client RPC ----------------

void AORPPlayerController::ClientAddChatMessage_Implementation(FORPChatMessage Message)
{
	AddLocalChatLine(Message.ToDisplayString());
}
