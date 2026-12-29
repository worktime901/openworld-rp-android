#include "ORPPlayerState.h"
#include "ORPPlayerController.h"
#include "Net/UnrealNetwork.h"

AORPPlayerState::AORPPlayerState()
{
	// APlayerState already replicates by default; make it explicit.
	bReplicates = true;
	SetNetUpdateFrequency(10.0f);
}

void AORPPlayerState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);

	DOREPLIFETIME(AORPPlayerState, RPName);
	DOREPLIFETIME(AORPPlayerState, Money);
	DOREPLIFETIME(AORPPlayerState, Level);
	DOREPLIFETIME(AORPPlayerState, Experience);
	DOREPLIFETIME(AORPPlayerState, Job);
}

void AORPPlayerState::BeginPlay()
{
	Super::BeginPlay();

	if (HasAuthority() && RPName.IsEmpty())
	{
		// Fallback until account/login system assigns a real RP name.
		RPName = FString::Printf(TEXT("Player_%d"), GetPlayerId());
	}
}

FString AORPPlayerState::GetJobDisplayName() const
{
	switch (Job)
	{
	case EORPJob::Taxi:    return TEXT("Taxi Driver");
	case EORPJob::Police:  return TEXT("Police");
	case EORPJob::Medic:   return TEXT("Medic");
	case EORPJob::Trucker: return TEXT("Trucker");
	default:               return TEXT("Unemployed");
	}
}

void AORPPlayerState::ServerSetRPName(const FString& NewName)
{
	if (!HasAuthority()) return;
	RPName = NewName;
	ForceNetUpdate();
	NotifyOwnerHUD();
}

bool AORPPlayerState::ServerAddMoney(int32 Amount)
{
	if (!HasAuthority() || Amount <= 0) return false;
	Money = FMath::Max(0, Money + Amount);
	ForceNetUpdate();
	NotifyOwnerHUD();
	return true;
}

void AORPPlayerState::ServerSetMoney(int32 Amount)
{
	if (!HasAuthority()) return;
	Money = FMath::Max(0, Amount);
	ForceNetUpdate();
	NotifyOwnerHUD();
}

bool AORPPlayerState::ServerRemoveMoney(int32 Amount)
{
	if (!HasAuthority() || Amount <= 0 || Money < Amount) return false;
	Money -= Amount;
	ForceNetUpdate();
	NotifyOwnerHUD();
	return true;
}

void AORPPlayerState::ServerAddExperience(int32 Amount)
{
	if (!HasAuthority() || Amount <= 0) return;
	Experience += Amount;
	// Simple curve: level N needs N*1000 XP cumulative step.
	while (Experience >= Level * 1000)
	{
		Experience -= Level * 1000;
		Level++;
	}
	ForceNetUpdate();
	NotifyOwnerHUD();
}

void AORPPlayerState::ServerSetJob(EORPJob NewJob)
{
	if (!HasAuthority()) return;
	Job = NewJob;
	ForceNetUpdate();
	NotifyOwnerHUD();
}

void AORPPlayerState::OnRep_RPStats()
{
	NotifyOwnerHUD();
}

void AORPPlayerState::NotifyOwnerHUD()
{
	if (AORPPlayerController* PC = Cast<AORPPlayerController>(PlayerController))
	{
		PC->RefreshHUDStatics();
	}
}
