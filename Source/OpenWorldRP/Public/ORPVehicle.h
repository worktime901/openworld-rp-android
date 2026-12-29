#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "ORPVehicle.generated.h"

class USceneComponent;
class UStaticMeshComponent;
class AORPCharacter;
class APlayerController;

/**
 * Arcade vehicle pawn (first playable version).
 *
 * Design notes:
 *  - Server-authoritative movement: the owning client sends throttle/steering
 *    via Server RPC (see AORPPlayerController), the server integrates physics.
 *  - Body/cabin/wheels are built from Engine basic shapes in code so the car
 *    works in an empty level without any imported mesh. Replace components
 *    (or subclass in Blueprint) with a real SkeletalMesh + ChaosVehicle later.
 *  - Speed/steering/fuel are replicated; wheels are spun locally for visuals.
 */
UCLASS(BlueprintType, Blueprintable)
class AORPVehicle : public APawn
{
	GENERATED_BODY()

public:
	AORPVehicle();

	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Server sets the last received driver input (called from PlayerController RPC).
	void ServerSetDriverInput(float Throttle, float Steering, bool bHandbrake);

	UFUNCTION(BlueprintPure, Category = "ORP|Vehicle")
	bool IsOccupied() const { return DriverController != nullptr; }

	UFUNCTION(BlueprintPure, Category = "ORP|Vehicle")
	float GetSpeedKmh() const { return FMath::Abs(CurrentSpeed) * 0.036f; }

	UFUNCTION(BlueprintPure, Category = "ORP|Vehicle")
	float GetReplicatedSpeed() const { return CurrentSpeed; }

	// Only called on the server by the character/controller enter-exit flow.
	void ServerSetDriver(APlayerController* NewDriver, AORPCharacter* DriverCharacter);
	AORPCharacter* GetDriverCharacter() const { return DriverCharacter.Get(); }
	APlayerController* GetDriverController() const { return DriverController.Get(); }

	// Visual helpers used by HUD / prompts.
	UFUNCTION(BlueprintPure, Category = "ORP|Vehicle")
	FString GetDisplayName() const { return DisplayName; }

protected:
	virtual void BeginPlay() override;
	void BuildVisualMeshes();
	void IntegrateMovement(float DeltaSeconds);
	void UpdateWheelVisuals(float DeltaSeconds);

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Vehicle")
	TObjectPtr<UStaticMeshComponent> BodyMesh;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Vehicle")
	TObjectPtr<UStaticMeshComponent> CabinMesh;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Vehicle")
	TArray<TObjectPtr<UStaticMeshComponent>> WheelMeshes;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Vehicle")
	TArray<TObjectPtr<UStaticMeshComponent>> FrontWheelMeshes;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Vehicle")
	FString DisplayName = TEXT("Sedan");

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Vehicle", meta = (ClampMin = "0.0"))
	float MaxSpeedCmS = 4500.0f; // ~162 km/h

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Vehicle", meta = (ClampMin = "0.0"))
	float AccelerationCmS2 = 1600.0f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Vehicle", meta = (ClampMin = "0.0"))
	float BrakeDecelCmS2 = 2600.0f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Vehicle")
	float CurrentSpeed = 0.0f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Vehicle")
	float SteeringAngle = 0.0f; // degrees, -35..35

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Vehicle")
	float Fuel = 100.0f;

	// Server-side last input.
	float LastThrottle = 0.0f;
	float LastSteering = 0.0f;
	bool bHandbrake = false;

	UPROPERTY(Replicated)
	TWeakObjectPtr<APlayerController> DriverController;

	UPROPERTY(Replicated)
	TWeakObjectPtr<AORPCharacter> DriverCharacter;

	float WheelSpinAngle = 0.0f;
};
