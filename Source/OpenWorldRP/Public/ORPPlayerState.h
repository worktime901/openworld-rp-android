#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerState.h"
#include "ORPTypes.h"
#include "ORPPlayerState.generated.h"

class AORPPlayerController;

/**
 * Server-owned RP profile: name, money, level, job.
 * All setters below are server-only by design (anti-cheat: SA-MP style,
 * the client can request via RPC, the server decides).
 */
UCLASS()
class AORPPlayerState : public APlayerState
{
	GENERATED_BODY()

public:
	AORPPlayerState();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
	virtual void BeginPlay() override;

	UFUNCTION(BlueprintPure, Category = "ORP|Player")
	FString GetRPName() const { return RPName; }

	UFUNCTION(BlueprintPure, Category = "ORP|Player")
	int32 GetMoney() const { return Money; }

	UFUNCTION(BlueprintPure, Category = "ORP|Player")
	int32 GetLevel() const { return Level; }

	UFUNCTION(BlueprintPure, Category = "ORP|Player")
	EORPJob GetJob() const { return Job; }

	UFUNCTION(BlueprintPure, Category = "ORP|Player")
	FString GetJobDisplayName() const;

	// ---- Server-only mutators (checked with HasAuthority) ----
	void ServerSetRPName(const FString& NewName);
	bool ServerAddMoney(int32 Amount);
	void ServerSetMoney(int32 Amount);
	bool ServerRemoveMoney(int32 Amount);
	void ServerAddExperience(int32 Amount);
	void ServerSetJob(EORPJob NewJob);

protected:
	UPROPERTY(ReplicatedUsing=OnRep_RPStats, BlueprintReadOnly, Category = "ORP|Player")
	FString RPName;

	UPROPERTY(ReplicatedUsing=OnRep_RPStats, BlueprintReadOnly, Category = "ORP|Player")
	int32 Money = 25000;

	UPROPERTY(ReplicatedUsing=OnRep_RPStats, BlueprintReadOnly, Category = "ORP|Player")
	int32 Level = 1;

	UPROPERTY(ReplicatedUsing=OnRep_RPStats, BlueprintReadOnly, Category = "ORP|Player")
	int32 Experience = 0;

	UPROPERTY(ReplicatedUsing=OnRep_RPStats, BlueprintReadOnly, Category = "ORP|Player")
	EORPJob Job = EORPJob::None;

	UFUNCTION()
	void OnRep_RPStats();

	void NotifyOwnerHUD();
};
