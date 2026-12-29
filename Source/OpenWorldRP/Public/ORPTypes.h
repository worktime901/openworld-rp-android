#pragma once

#include "CoreMinimal.h"
#include "ORPTypes.generated.h"

/**
 * Shared RP enums / structs.
 * Money, level and job live in ORPPlayerState and are replicated from the server.
 * The client never owns these values - it only displays them.
 */
UENUM(BlueprintType)
enum class EORPJob : uint8
{
	None   UMETA(DisplayName = "Unemployed"),
	Taxi   UMETA(DisplayName = "Taxi Driver"),
	Police UMETA(DisplayName = "Police"),
	Medic  UMETA(DisplayName = "Medic"),
	Trucker UMETA(DisplayName = "Trucker")
};

UENUM(BlueprintType)
enum class EORPChatKind : uint8
{
	Global  UMETA(DisplayName = "Chat"),
	Local   UMETA(DisplayName = "Local"),
	Action  UMETA(DisplayName = "Me (/me)"),
	System  UMETA(DisplayName = "System"),
	Admin   UMETA(DisplayName = "Admin")
};

/** One line in the chat log. Sent server -> clients by multicast RPC. */
USTRUCT(BlueprintType)
struct FORPChatMessage
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "ORP|Chat")
	EORPChatKind Kind = EORPChatKind::Local;

	UPROPERTY(BlueprintReadOnly, Category = "ORP|Chat")
	FString SenderName;

	UPROPERTY(BlueprintReadOnly, Category = "ORP|Chat")
	FString Text;

	UPROPERTY(BlueprintReadOnly, Category = "ORP|Chat")
	int32 SenderPlayerId = -1;

	FString ToDisplayString() const
	{
		switch (Kind)
		{
		case EORPChatKind::Action:  return FString::Printf(TEXT("* %s %s"), *SenderName, *Text);
		case EORPChatKind::System:  return FString::Printf(TEXT("[SERVER] %s"), *Text);
		case EORPChatKind::Admin:   return FString::Printf(TEXT("[ADMIN] %s: %s"), *SenderName, *Text);
		default: return FString::Printf(TEXT("%s [%d]: %s"), *SenderName, SenderPlayerId, *Text);
		}
	}
};
