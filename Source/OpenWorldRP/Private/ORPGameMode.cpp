#include "ORPGameMode.h"
#include "ORPCharacter.h"
#include "ORPGameState.h"
#include "ORPHUD.h"
#include "ORPPlayerController.h"
#include "ORPPlayerState.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/Pawn.h"
#include "GameFramework/PlayerState.h"
#include "Kismet/GameplayStatics.h"

AORPGameMode::AORPGameMode()
{
	PlayerControllerClass = AORPPlayerController::StaticClass();
	PlayerStateClass = AORPPlayerState::StaticClass();
	GameStateClass = AORPGameState::StaticClass();
	DefaultPawnClass = AORPCharacter::StaticClass();
	HUDClass = AORPHUD::StaticClass();

	bUseSeamlessTravel = false;
}

void AORPGameMode::BeginPlay()
{
	Super::BeginPlay();
	if (AORPGameState* GS = Cast<AORPGameState>(GameState))
	{
		GS->SetServerInfo(ServerName, MaxPlayers);
	}
	UE_LOG(LogTemp, Log, TEXT("ORPGameMode: server '%s' started (max %d)"), *ServerName, MaxPlayers);
}

void AORPGameMode::PostLogin(APlayerController* NewPlayer)
{
	Super::PostLogin(NewPlayer);

	AORPPlayerController* PC = Cast<AORPPlayerController>(NewPlayer);
	if (!PC) return;

	if (AORPPlayerState* State = Cast<AORPPlayerState>(PC->PlayerState))
	{
		// Money is initialized in the PlayerState constructor default (25000);
		// here we only fix the display name until the account system assigns one.
		const FString DesiredName = PC->PlayerState ? PC->PlayerState->GetPlayerName() : FString();
		if (IsValidRPName(DesiredName) && !DesiredName.StartsWith(TEXT("Player_")))
		{
			State->ServerSetRPName(DesiredName);
		}
		// Apply configured starting balance (prototype: no accounts yet).
		State->ServerSetMoney(StartingMoney);
	}

	FORPChatMessage Welcome;
	Welcome.Kind = EORPChatKind::System;
	Welcome.Text = FString::Printf(TEXT("Добро пожаловать на %s! Команды: /help. Клавиша E — сесть в машину рядом."), *ServerName);
	PC->ClientAddChatMessage(Welcome);
}

AORPPlayerState* AORPGameMode::GetRPState(AORPPlayerController* PC) const
{
	return PC ? Cast<AORPPlayerState>(PC->PlayerState) : nullptr;
}

AORPPlayerState* AORPGameMode::FindStateByPlayerId(int32 PlayerId) const
{
	if (!GameState) return nullptr;
	for (APlayerState* PS : GameState->PlayerArray)
	{
		if (PS && PS->GetPlayerId() == PlayerId)
		{
			return Cast<AORPPlayerState>(PS);
		}
	}
	return nullptr;
}

void AORPGameMode::SendSystemLine(AORPPlayerController* Target, const FString& Text)
{
	if (!Target) return;
	FORPChatMessage Msg;
	Msg.Kind = EORPChatKind::System;
	Msg.Text = Text;
	Target->ClientAddChatMessage(Msg);
}

void AORPGameMode::BroadcastRPChat(const FORPChatMessage& Message, AORPPlayerController* SenderPC, float RadiusCm)
{
	if (!GameState) return;

	FVector SenderLocation = FVector::ZeroVector;
	bool bHaveSenderLocation = false;
	if (SenderPC && SenderPC->GetPawn())
	{
		SenderLocation = SenderPC->GetPawn()->GetActorLocation();
		bHaveSenderLocation = true;
	}

	for (APlayerState* PS : GameState->PlayerArray)
	{
		AORPPlayerController* TargetPC = Cast<AORPPlayerController>(PS ? PS->GetPlayerController() : nullptr);
		if (!TargetPC) continue;

		if (RadiusCm > 0.0f && bHaveSenderLocation && TargetPC != SenderPC)
		{
			APawn* TargetPawn = TargetPC->GetPawn();
			if (!TargetPawn) continue;
			if (FVector::Dist(SenderLocation, TargetPawn->GetActorLocation()) > RadiusCm) continue;
		}
		TargetPC->ClientAddChatMessage(Message);
	}
}

void AORPGameMode::HandleChatInput(AORPPlayerController* Sender, const FString& RawText)
{
	if (!Sender || RawText.IsEmpty()) return;

	if (RawText.StartsWith(TEXT("/")))
	{
		if (!HandleCommand(Sender, RawText))
		{
			SendSystemLine(Sender, TEXT("Неизвестная команда. Введите /help"));
		}
		return;
	}

	AORPPlayerState* State = GetRPState(Sender);
	FORPChatMessage Msg;
	Msg.Kind = EORPChatKind::Local;
	Msg.SenderName = State ? State->GetRPName() : TEXT("Player");
	Msg.SenderPlayerId = State ? State->GetPlayerId() : -1;
	Msg.Text = RawText;
	BroadcastRPChat(Msg, Sender, ChatRadiusCm);
}

bool AORPGameMode::HandleCommand(AORPPlayerController* Sender, const FString& CommandLine)
{
	FString Body = CommandLine.Mid(1).TrimStartAndEnd(); // drop '/'
	TArray<FString> Tokens;
	Body.ParseIntoArrayWS(Tokens);
	if (Tokens.Num() == 0) return false;

	const FString Verb = Tokens[0].ToLower();
	auto RemainderAfterVerb = [&]() -> FString
	{
		const int32 SlashPos = Body.Find(TEXT(" "), ESearchCase::IgnoreCase);
		return (SlashPos == INDEX_NONE) ? FString() : Body.Mid(SlashPos + 1).TrimStartAndEnd();
	};

	if (Verb == TEXT("help"))
	{
		SendSystemLine(Sender, TEXT("Команды: /me <действие>, /pay <id> <сумма>, /job <taxi|police|medic|trucker|none>, /nick <имя>, /stats"));
		return true;
	}

	if (Verb == TEXT("me") || Verb == TEXT("do"))
	{
		const FString Action = RemainderAfterVerb();
		if (Action.IsEmpty()) return true;
		AORPPlayerState* State = GetRPState(Sender);
		FORPChatMessage Msg;
		Msg.Kind = EORPChatKind::Action;
		Msg.SenderName = State ? State->GetRPName() : TEXT("Player");
		Msg.SenderPlayerId = State ? State->GetPlayerId() : -1;
		Msg.Text = Action.Left(200);
		BroadcastRPChat(Msg, Sender, ChatRadiusCm);
		return true;
	}

	if (Verb == TEXT("pay")) return HandlePayCommand(Sender, Tokens);
	if (Verb == TEXT("job")) return HandleJobCommand(Sender, Tokens);
	if (Verb == TEXT("nick")) return HandleNickCommand(Sender, Tokens);

	if (Verb == TEXT("stats"))
	{
		AORPPlayerState* State = GetRPState(Sender);
		if (State)
		{
			SendSystemLine(Sender, FString::Printf(TEXT("%s | LVL %d | $%d | %s (ID %d)"),
				*State->GetRPName(), State->GetLevel(), State->GetMoney(), *State->GetJobDisplayName(), State->GetPlayerId()));
		}
		return true;
	}

	return false;
}

bool AORPGameMode::HandlePayCommand(AORPPlayerController* Sender, const TArray<FString>& Args)
{
	AORPPlayerState* SenderState = GetRPState(Sender);
	if (!SenderState || Args.Num() < 3)
	{
		SendSystemLine(Sender, TEXT("Использование: /pay <id> <сумма>"));
		return true;
	}

	const int32 TargetId = FCString::Atoi(*Args[1]);
	const int32 Amount = FCString::Atoi(*Args[2]);
	if (Amount <= 0)
	{
		SendSystemLine(Sender, TEXT("Некорректная сумма перевода."));
		return true;
	}
	if (TargetId == SenderState->GetPlayerId())
	{
		SendSystemLine(Sender, TEXT("Нельзя перевести деньги самому себе."));
		return true;
	}
	if (!SenderState->ServerRemoveMoney(Amount))
	{
		SendSystemLine(Sender, TEXT("Недостаточно средств."));
		return true;
	}

	AORPPlayerState* TargetState = FindStateByPlayerId(TargetId);
	if (!TargetState || !TargetState->ServerAddMoney(Amount))
	{
		// Roll back if the target does not exist.
		SenderState->ServerAddMoney(Amount);
		SendSystemLine(Sender, FString::Printf(TEXT("Игрок с ID %d не найден."), TargetId));
		return true;
	}

	SenderState->ServerAddExperience(10);
	SendSystemLine(Sender, FString::Printf(TEXT("Вы перевели $%d игроку %s."), Amount, *TargetState->GetRPName()));

	if (AORPPlayerController* TargetPC = Cast<AORPPlayerController>(TargetState->GetPlayerController()))
	{
		SendSystemLine(TargetPC, FString::Printf(TEXT("Вам перевели $%d от %s."), Amount, *SenderState->GetRPName()));
	}
	return true;
}

bool AORPGameMode::HandleJobCommand(AORPPlayerController* Sender, const TArray<FString>& Args)
{
	AORPPlayerState* State = GetRPState(Sender);
	if (!State) return true;
	if (Args.Num() < 2)
	{
		SendSystemLine(Sender, TEXT("Использование: /job <taxi|police|medic|trucker|none>"));
		return true;
	}

	const FString JobText = Args[1].ToLower();
	EORPJob NewJob = EORPJob::None;
	if (JobText == TEXT("taxi")) NewJob = EORPJob::Taxi;
	else if (JobText == TEXT("police")) NewJob = EORPJob::Police;
	else if (JobText == TEXT("medic")) NewJob = EORPJob::Medic;
	else if (JobText == TEXT("trucker")) NewJob = EORPJob::Trucker;
	else if (JobText == TEXT("none")) NewJob = EORPJob::None;
	else
	{
		SendSystemLine(Sender, TEXT("Неизвестная работа. Доступно: taxi, police, medic, trucker, none"));
		return true;
	}

	State->ServerSetJob(NewJob);
	SendSystemLine(Sender, FString::Printf(TEXT("Работа изменена: %s"), *State->GetJobDisplayName()));
	return true;
}

static bool IsValidRPNameChar(TCHAR Ch)
{
	return FChar::IsLetterOrDigit(Ch) || Ch == TEXT('_') || Ch == TEXT('-');
}

bool AORPGameMode::IsValidRPName(const FString& Name)
{
	if (Name.Len() < 3 || Name.Len() > 24) return false;
	for (TCHAR Ch : Name)
	{
		if (!IsValidRPNameChar(Ch)) return false;
	}
	return true;
}

bool AORPGameMode::HandleNickCommand(AORPPlayerController* Sender, const TArray<FString>& Args)
{
	AORPPlayerState* State = GetRPState(Sender);
	if (!State) return true;
	if (Args.Num() < 2 || !IsValidRPName(Args[1]))
	{
		SendSystemLine(Sender, TEXT("Ник: 3–24 символа, латиница/цифры/_/-. Пример: /nick John_Smith"));
		return true;
	}
	State->ServerSetRPName(Args[1]);
	SendSystemLine(Sender, FString::Printf(TEXT("Ваш RP-ник: %s"), *Args[1]));
	return true;
}
