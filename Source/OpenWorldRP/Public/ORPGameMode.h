#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "ORPTypes.h"
#include "ORPGameMode.generated.h"

class AORPPlayerController;
class AORPPlayerState;

/**
 * Server-authoritative RP game mode (SA-MP style logic lives here, on the server):
 *  - login defaults (starting money, RP name)
 *  - local/global chat routing by distance
 *  - RP commands: /help /me /pay /job /nick /stats
 * The client only sends raw text; every command is parsed and validated here.
 */
UCLASS(config=Game, BlueprintType, Blueprintable)
class AORPGameMode : public AGameModeBase
{
	GENERATED_BODY()

public:
	AORPGameMode();

	virtual void BeginPlay() override;
	virtual void PostLogin(APlayerController* NewPlayer) override;

	/** Entry point from AORPPlayerController::ServerSendChatMessage (server only). */
	void HandleChatInput(AORPPlayerController* Sender, const FString& RawText);

	/** Server helper: send a system line to one player. */
	void SendSystemLine(AORPPlayerController* Target, const FString& Text);

	/** Server helper: broadcast a chat message; RadiusCm <= 0 means global. */
	void BroadcastRPChat(const FORPChatMessage& Message, AORPPlayerController* SenderPawnSource, float RadiusCm);

	UPROPERTY(config, EditAnywhere, BlueprintReadWrite, Category = "ORP|Server")
	FString ServerName = TEXT("OpenWorld RP #1");

	UPROPERTY(config, EditAnywhere, BlueprintReadWrite, Category = "ORP|Server", meta = (ClampMin = "1"))
	int32 MaxPlayers = 64;

	UPROPERTY(config, EditAnywhere, BlueprintReadWrite, Category = "ORP|Server")
	int32 StartingMoney = 25000;

	UPROPERTY(config, EditAnywhere, BlueprintReadWrite, Category = "ORP|Chat", meta = (ClampMin = "0.0"))
	float ChatRadiusCm = 3000.0f;

protected:
	bool HandleCommand(AORPPlayerController* Sender, const FString& CommandLine);
	bool HandlePayCommand(AORPPlayerController* Sender, const TArray<FString>& Args);
	bool HandleJobCommand(AORPPlayerController* Sender, const TArray<FString>& Args);
	bool HandleNickCommand(AORPPlayerController* Sender, const TArray<FString>& Args);
	AORPPlayerState* GetRPState(AORPPlayerController* PC) const;
	AORPPlayerState* FindStateByPlayerId(int32 PlayerId) const;
	static bool IsValidRPName(const FString& Name);
};
