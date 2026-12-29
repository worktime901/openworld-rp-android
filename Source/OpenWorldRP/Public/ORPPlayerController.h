#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "ORPTypes.h"
#include "ORPPlayerController.generated.h"

class AORPCharacter;
class AORPVehicle;
class AORPHUD;

/**
 * Owns the client<->server RPC surface for RP actions.
 * Rule of the whole project: the client requests, the server decides.
 */
UCLASS(BlueprintType, Blueprintable)
class AORPPlayerController : public APlayerController
{
	GENERATED_BODY()

public:
	AORPPlayerController();

	virtual void SetupInputComponent() override;
	virtual void PlayerTick(float DeltaTime) override;

	/** Called from HUD buttons / E key on the owning client. */
	void RequestInteractPressed();

	/** Sends the HUD chat box text (if open) and closes it. */
	void SubmitChatInput();

	/** Called by PlayerState OnRep and GameMode. */
	void RefreshHUDStatics();

	/** Local-only system line (also used after receiving a Client RPC). */
	void AddLocalChatLine(const FString& Line);

	UFUNCTION(BlueprintPure, Category = "ORP|Chat")
	AORPHUD* GetORPHUD() const;

	// ---- Server RPCs (reliable, validated on the server) ----
	UFUNCTION(Server, Reliable, WithValidation, Category = "ORP|Chat")
	void ServerSendChatMessage(FString Text);
	bool ServerSendChatMessage_Validate(FString Text);
	void ServerSendChatMessage_Implementation(FString Text);

	UFUNCTION(Server, Reliable, Category = "ORP|Vehicle")
	void ServerRequestInteract();

	UFUNCTION(Server, Unreliable, Category = "ORP|Vehicle")
	void ServerSetVehicleInput(float Throttle, float Steering, bool bHandbrake);

	// ---- Client RPC: server pushes one chat line to this player only / via multicast helper in GameMode ----
	UFUNCTION(Client, Reliable, Category = "ORP|Chat")
	void ClientAddChatMessage(FORPChatMessage Message);

protected:
	virtual void BeginPlay() override;
	void ToggleChatInput();
	void SendChatInputIfOpen();

	float VehicleInputSendTimer = 0.0f;
};
