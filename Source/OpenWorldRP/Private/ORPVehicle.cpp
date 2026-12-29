#include "ORPVehicle.h"
#include "ORPCharacter.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Net/UnrealNetwork.h"
#include "UObject/ConstructorHelpers.h"

AORPVehicle::AORPVehicle()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = true;
	SetReplicateMovement(true);
	SetNetUpdateFrequency(25.0f);

	BodyMesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("BodyMesh"));
	BodyMesh->SetMobility(EComponentMobility::Movable);
	RootComponent = BodyMesh;
	BodyMesh->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
	BodyMesh->SetCollisionProfileName(TEXT("BlockAll"));
	BodyMesh->SetRelativeScale3D(FVector(4.4f, 1.8f, 0.65f));
	BodyMesh->SetRelativeLocation(FVector(0.0f, 0.0f, 55.0f));

	CabinMesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("CabinMesh"));
	CabinMesh->SetupAttachment(BodyMesh);
	CabinMesh->SetMobility(EComponentMobility::Movable);
	CabinMesh->SetRelativeScale3D(FVector(2.2f, 1.6f, 0.55f));
	CabinMesh->SetRelativeLocation(FVector(-20.0f, 0.0f, 55.0f));

	static const TCHAR* WheelNames[4] = { TEXT("WheelFL"), TEXT("WheelFR"), TEXT("WheelRL"), TEXT("WheelRR") };
	for (int32 i = 0; i < 4; ++i)
	{
		UStaticMeshComponent* Wheel = CreateDefaultSubobject<UStaticMeshComponent>(WheelNames[i]);
		Wheel->SetupAttachment(VehicleRoot);
		Wheel->SetMobility(EComponentMobility::Movable);
		Wheel->SetCollisionEnabled(ECollisionEnabled::NoCollision);
		// Cylinder axis is Z; rotate so the axle points along Y (car width).
		Wheel->SetRelativeRotation(FRotator(90.0f, 0.0f, 0.0f));
		Wheel->SetRelativeScale3D(FVector(0.7f, 0.35f, 0.7f));
		const float X = (i < 2) ? 140.0f : -140.0f;
		const float Y = (i % 2 == 0) ? 85.0f : -85.0f;
		Wheel->SetRelativeLocation(FVector(X, Y, 35.0f));
		WheelMeshes.Add(Wheel);
		if (i < 2) FrontWheelMeshes.Add(Wheel);
	}
}

void AORPVehicle::BeginPlay()
{
	Super::BeginPlay();

	static ConstructorHelpers::FObjectFinder<UStaticMesh> CubeMesh(TEXT("/Engine/BasicShapes/Cube.Cube"));
	static ConstructorHelpers::FObjectFinder<UStaticMesh> CylinderMesh(TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
	if (CubeMesh.Succeeded())
	{
		BodyMesh->SetStaticMesh(CubeMesh.Object);
		CabinMesh->SetStaticMesh(CubeMesh.Object);
	}
	if (CylinderMesh.Succeeded())
	{
		for (UStaticMeshComponent* Wheel : WheelMeshes)
		{
			if (Wheel) Wheel->SetStaticMesh(CylinderMesh.Object);
		}
	}
}

void AORPVehicle::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);

	DOREPLIFETIME(AORPVehicle, CurrentSpeed);
	DOREPLIFETIME(AORPVehicle, SteeringAngle);
	DOREPLIFETIME(AORPVehicle, Fuel);
	DOREPLIFETIME(AORPVehicle, DriverController);
	DOREPLIFETIME(AORPVehicle, DriverCharacter);
}

void AORPVehicle::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);

	if (HasAuthority())
	{
		IntegrateMovement(DeltaSeconds);
	}
	UpdateWheelVisuals(DeltaSeconds);
}

void AORPVehicle::ServerSetDriverInput(float Throttle, float Steering, bool bInHandbrake)
{
	if (!HasAuthority() || !IsOccupied()) return;
	LastThrottle = FMath::Clamp(Throttle, -1.0f, 1.0f);
	LastSteering = FMath::Clamp(Steering, -1.0f, 1.0f);
	bHandbrake = bInHandbrake;
}

void AORPVehicle::ServerSetDriver(APlayerController* NewDriver, AORPCharacter* NewDriverCharacter)
{
	if (!HasAuthority()) return;
	DriverController = NewDriver;
	DriverCharacter = NewDriverCharacter;
	if (!NewDriver)
	{
		LastThrottle = 0.0f;
		LastSteering = 0.0f;
		bHandbrake = false;
	}
	ForceNetUpdate();
}

void AORPVehicle::IntegrateMovement(float DeltaSeconds)
{
	if (DeltaSeconds <= 0.0f) return;

	// Fuel consumption (very light prototype rule).
	if (Fuel > 0.0f && FMath::Abs(LastThrottle) > 0.01f)
	{
		Fuel = FMath::Max(0.0f, Fuel - FMath::Abs(LastThrottle) * DeltaSeconds * 0.25f);
	}

	const float EffectiveThrottle = (Fuel > 0.0f) ? LastThrottle : 0.0f;

	if (EffectiveThrottle > 0.0f)
	{
		CurrentSpeed += AccelerationCmS2 * EffectiveThrottle * DeltaSeconds;
	}
	else if (EffectiveThrottle < 0.0f)
	{
		// Moving forward -> brake; stopped -> reverse.
		if (CurrentSpeed > 10.0f)
		{
			CurrentSpeed += BrakeDecelCmS2 * EffectiveThrottle * DeltaSeconds;
		}
		else
		{
			CurrentSpeed += AccelerationCmS2 * 0.6f * EffectiveThrottle * DeltaSeconds;
		}
	}

	// Drag + rolling resistance.
	CurrentSpeed -= CurrentSpeed * 0.35f * DeltaSeconds;
	if (bHandbrake)
	{
		const float Sign = (CurrentSpeed >= 0.0f) ? -1.0f : 1.0f;
		CurrentSpeed += Sign * BrakeDecelCmS2 * 1.4f * DeltaSeconds;
		if (FMath::Sign(CurrentSpeed) != FMath::Sign(CurrentSpeed - Sign * BrakeDecelCmS2 * 1.4f * DeltaSeconds))
		{
			CurrentSpeed = 0.0f;
		}
	}
	CurrentSpeed = FMath::Clamp(CurrentSpeed, -MaxSpeedCmS * 0.35f, MaxSpeedCmS);

	// Steering weakens at high speed (arcade stability).
	const float SpeedFactor = 1.0f - (FMath::Abs(CurrentSpeed) / MaxSpeedCmS) * 0.55f;
	const float TargetSteer = LastSteering * 35.0f * FMath::Max(0.25f, SpeedFactor);
	SteeringAngle = FMath::FInterpTo(SteeringAngle, TargetSteer, DeltaSeconds, 6.0f);

	if (!FMath::IsNearlyZero(CurrentSpeed))
	{
		const float YawRateDeg = (CurrentSpeed / 220.0f) * SteeringAngle * 0.55f;
		FRotator NewRot = GetActorRotation();
		NewRot.Yaw += YawRateDeg * DeltaSeconds * (CurrentSpeed >= 0.0f ? 1.0f : -1.0f);
		SetActorRotation(NewRot);

		const FVector Forward = GetActorForwardVector();
		FVector NewLocation = GetActorLocation() + Forward * CurrentSpeed * DeltaSeconds;
		NewLocation.Z = GetActorLocation().Z; // flat-city prototype: ignore gravity slope for now
		SetActorLocation(NewLocation, false, nullptr, ETeleportType::None);
	}
}

void AORPVehicle::UpdateWheelVisuals(float DeltaSeconds)
{
	WheelSpinAngle += (CurrentSpeed * DeltaSeconds) / 35.0f; // wheel radius ~35 cm

	for (UStaticMeshComponent* Wheel : WheelMeshes)
	{
		if (!Wheel) continue;
		const bool bFront = FrontWheelMeshes.Contains(Wheel);
		const float Yaw = bFront ? SteeringAngle : 0.0f;
		Wheel->SetRelativeRotation(FRotator(90.0f + WheelSpinAngle, Yaw, 0.0f));
	}
}
