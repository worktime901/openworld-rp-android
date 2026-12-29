#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameStateBase.h"
#include "ORPGameState.generated.h"

/** Replicated server-wide info shown on the (future) server browser / HUD. */
UCLASS()
class AORPGameState : public AGameStateBase
{
	GENERATED_BODY()

public:
	AORPGameState();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	UFUNCTION(BlueprintPure, Category = "ORP|Server")
	FString GetServerName() const { return ServerName; }

	UFUNCTION(BlueprintPure, Category = "ORP|Server")
	int32 GetMaxPlayers() const { return MaxPlayers; }

	void SetServerInfo(const FString& InServerName, int32 InMaxPlayers);

protected:
	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Server")
	FString ServerName = TEXT("OpenWorld RP #1");

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Server")
	int32 MaxPlayers = 64;
};
