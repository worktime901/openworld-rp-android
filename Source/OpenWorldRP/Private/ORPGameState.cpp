#include "ORPGameState.h"
#include "Net/UnrealNetwork.h"

AORPGameState::AORPGameState()
{
	bReplicates = true;
}

void AORPGameState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AORPGameState, ServerName);
	DOREPLIFETIME(AORPGameState, MaxPlayers);
}

void AORPGameState::SetServerInfo(const FString& InServerName, int32 InMaxPlayers)
{
	if (!HasAuthority()) return;
	ServerName = InServerName;
	MaxPlayers = InMaxPlayers;
	ForceNetUpdate();
}
