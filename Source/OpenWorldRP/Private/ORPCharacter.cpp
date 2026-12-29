#include "ORPCharacter.h"
#include "ORPVehicle.h"
#include "ORPPlayerController.h"
#include "Camera/CameraComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Net/UnrealNetwork.h"
#include "UObject/ConstructorHelpers.h"

AORPCharacter::AORPCharacter()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;

	GetCapsuleComponent()->InitCapsuleSize(42.0f, 96.0f);
	GetCapsuleComponent()->SetCollisionProfileName(TEXT("Pawn"));

	// Third-person camera.
	CameraBoom = CreateDefaultSubobject<USpringArmComponent>(TEXT("CameraBoom"));
	CameraBoom->SetupAttachment(RootComponent);
	CameraBoom->TargetArmLength = 450.0f;
	CameraBoom->bUsePawnControlRotation = true;
	CameraBoom->SocketOffset = FVector(0.0f, 0.0f, 160.0f);
	CameraBoom->bEnableCameraLag = true;
	CameraBoom->CameraLagSpeed = 8.0f;

	FollowCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("FollowCamera"));
	FollowCamera->SetupAttachment(CameraBoom, USpringArmComponent::SocketName);
	FollowCamera->bUsePawnControlRotation = false;

	// Character faces movement direction (classic action-RP camera setup).
	bUseControllerRotationPitch = false;
	bUseControllerRotationYaw = false;
	bUseControllerRotationRoll = false;
	GetCharacterMovement()->bOrientRotationToMovement = true;
	GetCharacterMovement()->RotationRate = FRotator(0.0f, 540.0f, 0.0f);
	GetCharacterMovement()->JumpZVelocity = 520.0f;
	GetCharacterMovement()->AirControl = 0.35f;
	GetCharacterMovement()->MaxWalkSpeed = WalkSpeed;
	GetCharacterMovement()->GravityScale = 1.6f;

	// Placeholder mesh is replaced in BeginPlay if the UE5 template mannequin exists.
	GetMesh()->SetRelativeLocation(FVector(0.0f, 0.0f, -88.0f));
}

void AORPCharacter::BeginPlay()
{
	Super::BeginPlay();
	TryLoadTemplateMesh();
	if (GetCharacterMovement())
	{
		GetCharacterMovement()->MaxWalkSpeed = bIsSprinting ? SprintSpeed : WalkSpeed;
	}
}

void AORPCharacter::TryLoadTemplateMesh()
{
	// Lyra/blank template mannequin shipped with most UE5 projects.
	static ConstructorHelpers::FObjectFinder<USkeletalMesh> MannyMesh(
		TEXT("/Game/Characters/Mannequins/Meshes/SKM_Manny.SKM_Manny"));
	if (MannyMesh.Succeeded())
	{
		GetMesh()->SetSkeletalMesh(MannyMesh.Object);
		GetMesh()->SetRelativeLocation(FVector(0.0f, 0.0f, -88.0f));
		GetMesh()->SetVisibility(true);
	}
	// If absent, the capsule remains - import a character in the editor and
	// set it on a Blueprint subclass of AORPCharacter (see Docs/ASSETS_RU.md).
}

void AORPCharacter::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AORPCharacter, CurrentVehicle);
}

void AORPCharacter::SetupPlayerInputComponent(UInputComponent* PlayerInputComponent)
{
	Super::SetupPlayerInputComponent(PlayerInputComponent);

	PlayerInputComponent->BindAxis("MoveForward", this, &AORPCharacter::MoveForwardInput);
	PlayerInputComponent->BindAxis("MoveRight", this, &AORPCharacter::MoveRightInput);
	PlayerInputComponent->BindAxis("Turn", this, &APlayerController::AddYawInput);
	PlayerInputComponent->BindAxis("LookUp", this, &APlayerController::AddPitchInput);
	PlayerInputComponent->BindAxis("LookUpRate", this, &APlayerController::AddPitchInput);

	PlayerInputComponent->BindAction("Jump", IE_Pressed, this, &AORPCharacter::JumpPressed);
	PlayerInputComponent->BindAction("Jump", IE_Released, this, &AORPCharacter::JumpReleased);

	PlayerInputComponent->BindAction("Sprint", IE_Pressed, this,
		[this]() { SetSprinting(true); });
	PlayerInputComponent->BindAction("Sprint", IE_Released, this,
		[this]() { SetSprinting(false); });

	PlayerInputComponent->BindAction("Interact", IE_Pressed, this,
		[this]()
		{
			if (AORPPlayerController* PC = Cast<AORPPlayerController>(GetController()))
			{
				PC->RequestInteractPressed();
			}
		});

	// Touch: left half = virtual stick movement, right half = camera drag.
	PlayerInputComponent->BindTouch(EInputEvent::IE_Pressed, this, &AORPCharacter::TouchPressed);
	PlayerInputComponent->BindTouch(EInputEvent::IE_Released, this, &AORPCharacter::TouchReleased);
	PlayerInputComponent->BindTouch(EInputEvent::IE_Repeat, this, &AORPCharacter::TouchMoved);
}

void AORPCharacter::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);

	// Apply touch stick continuously.
	if (IsLocallyControlled() && MoveTouchHandle != INDEX_NONE && !IsInVehicle())
	{
		// Values are recalculated in TouchMoved; nothing extra per-frame needed
		// beyond spring-arm smoothing which UE handles itself.
	}
}

void AORPCharacter::MoveForwardInput(float Value)
{
	if (!Controller || FMath::IsNearlyZero(Value) || IsInVehicle()) return;
	const FRotator ControlRot = Controller->GetControlRotation();
	const FRotator YawRot(0.0f, ControlRot.Yaw, 0.0f);
	const FVector Forward = YawRot.RotateVector(FVector::ForwardVector);
	AddMovementInput(Forward, Value);
}

void AORPCharacter::MoveRightInput(float Value)
{
	if (!Controller || FMath::IsNearlyZero(Value) || IsInVehicle()) return;
	const FRotator ControlRot = Controller->GetControlRotation();
	const FRotator YawRot(0.0f, ControlRot.Yaw, 0.0f);
	const FVector Right = YawRot.RotateVector(FVector::RightVector);
	AddMovementInput(Right, Value);
}

void AORPCharacter::JumpPressed()
{
	if (IsInVehicle()) return;
	Jump();
}

void AORPCharacter::JumpReleased()
{
	if (IsInVehicle()) return;
	StopJumping();
}

void AORPCharacter::SprintPressed()
{
	SetSprinting(true);
}

void AORPCharacter::SprintReleased()
{
	SetSprinting(false);
}

void AORPCharacter::InteractPressed()
{
	if (AORPPlayerController* PC = Cast<AORPPlayerController>(GetController()))
	{
		PC->RequestInteractPressed();
	}
}

void AORPCharacter::SetSprinting(bool bNewSprinting)
{
	bIsSprinting = bNewSprinting;
	if (GetCharacterMovement())
	{
		GetCharacterMovement()->MaxWalkSpeed = bIsSprinting ? SprintSpeed : WalkSpeed;
	}
}

AORPVehicle* AORPCharacter::GetNearestVehicle(float MaxDistanceCm) const
{
	UWorld* World = GetWorld();
	if (!World || IsInVehicle()) return nullptr;

	AORPVehicle* Best = nullptr;
	float BestDistSq = FMath::Square(MaxDistanceCm);
	const FVector Origin = GetActorLocation();

	for (TActorIterator<AORPVehicle> It(World); It; ++It)
	{
		AORPVehicle* Vehicle = *It;
		if (!Vehicle || Vehicle->IsOccupied()) continue;
		const float DistSq = FVector::DistSquared(Origin, Vehicle->GetActorLocation());
		if (DistSq < BestDistSq)
		{
			BestDistSq = DistSq;
			Best = Vehicle;
		}
	}
	return Best;
}

void AORPCharacter::ServerEnterVehicle(AORPVehicle* Vehicle)
{
	if (!HasAuthority() || !Vehicle || Vehicle->IsOccupied() || IsInVehicle()) return;
	if (FVector::Dist(GetActorLocation(), Vehicle->GetActorLocation()) > InteractDistanceCm + 150.0f) return;

	APlayerController* PC = Cast<APlayerController>(GetController());
	if (!PC) return;

	CurrentVehicle = Vehicle;
	Vehicle->ServerSetDriver(PC, this);

	// Seat the character "inside": hidden + attached so it follows the car on clients.
	GetCapsuleComponent()->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	GetCharacterMovement()->DisableMovement();
	SetActorHiddenInGame(true);
	AttachToActor(Vehicle, FAttachmentTransformRules::SnapToTargetNotIncludingScale);
	SetActorRelativeLocation(FVector(0.0f, 0.0f, 20.0f));

	PC->Possess(Vehicle);
	ForceNetUpdate();
}

void AORPCharacter::OnRep_CurrentVehicle()
{
	// Remote clients do not reliably get bHidden/collision changes of a pawn
	// that is no longer possessed, so visibility follows the replicated seat.
	const bool bSeated = CurrentVehicle.IsValid();
	SetActorHiddenInGame(bSeated);
	if (GetCapsuleComponent())
	{
		GetCapsuleComponent()->SetCollisionEnabled(bSeated ? ECollisionEnabled::NoCollision : ECollisionEnabled::QueryAndPhysics);
	}
}

void AORPCharacter::ServerExitVehicle(APlayerController* RequestingController)
{
	if (!HasAuthority() || !IsInVehicle()) return;

	AORPVehicle* Vehicle = CurrentVehicle.Get();
	// While seated the vehicle is possessed, so this character's Controller
	// pointer is cleared. Resolve the controller from the explicit argument
	// first, then from the vehicle's driver controller.
	APlayerController* PC = RequestingController ? RequestingController : nullptr;
	if (!PC && Vehicle) PC = Vehicle->GetDriverController();
	if (!PC) PC = Cast<APlayerController>(GetController());
	if (!Vehicle || !PC) return;

	const FVector ExitLocation = Vehicle->GetActorLocation() + Vehicle->GetActorRightVector() * 220.0f + FVector(0.0f, 0.0f, 40.0f);
	const FRotator ExitRotation = Vehicle->GetActorRotation();

	DetachFromActor(FAttachmentTransformRules::KeepWorldTransform);
	CurrentVehicle = nullptr;
	Vehicle->ServerSetDriver(nullptr, nullptr);

	SetActorLocation(ExitLocation, false, nullptr, ETeleportType::TeleportPhysics);
	SetActorRotation(ExitRotation);
	SetActorHiddenInGame(false);
	GetCapsuleComponent()->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
	GetCharacterMovement()->SetMovementMode(MOVE_Walking);

	PC->Possess(this);
	ForceNetUpdate();
}

// ---------------- Touch (Android) ----------------
void AORPCharacter::TouchPressed(ETouchIndex::Type FingerIndex, FVector Location, bool bIsPressed, int32 DeviceIndex)
{
	// Implemented via overloads below declared through BindTouch template in UE5:
	// BindTouch resolves to TouchPressed(const ETouchIndex::Type, const FVector, UInputComponent*)
	// Real handling is in the UFUNCTION-style overloads; see notes in header compile guard.
	(void)FingerIndex; (void)Location; (void)bIsPressed; (void)DeviceIndex;
}
