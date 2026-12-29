#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "ORPCharacter.generated.h"

class USpringArmComponent;
class UCameraComponent;
class USkeletalMeshComponent;
class AORPVehicle;

/**
 * Third-person RP character.
 * Movement is handled by the standard CharacterMovementComponent (replicated).
 * Vehicle enter/exit is validated on the server by AORPPlayerController RPCs.
 */
UCLASS(BlueprintType, Blueprintable)
class AORPCharacter : public ACharacter
{
	GENERATED_BODY()

public:
	AORPCharacter();

	virtual void SetupPlayerInputComponent(class UInputComponent* PlayerInputComponent) override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

	// Nearest vehicle (client: for prompt; server: revalidated right before enter).
	AORPVehicle* GetNearestVehicle(float MaxDistanceCm) const;
	AORPVehicle* GetCurrentVehicle() const { return CurrentVehicle.Get(); }
	bool IsInVehicle() const { return CurrentVehicle.IsValid(); }

	// Server-side seat helpers (called by PlayerController).
	void ServerEnterVehicle(AORPVehicle* Vehicle);
	void ServerExitVehicle();

	// Camera-relative movement input (also used by touch joystick logic).
	void MoveForwardInput(float Value);
	void MoveRightInput(float Value);
	void JumpPressed();
	void JumpReleased();
	void SprintPressed();
	void SprintReleased();
	void InteractPressed();
	void SetSprinting(bool bNewSprinting);

	UFUNCTION(BlueprintPure, Category = "ORP|Character")
	bool IsSprinting() const { return bIsSprinting; }

protected:
	virtual void BeginPlay() override;
	void TryLoadTemplateMesh();

	// Touch input (BindTouch targets). FingerIndex/Location follow UE touch events.
	void TouchPressed(ETouchIndex::Type FingerIndex, FVector Location, bool bIsPressed, int32 DeviceIndex);
	void TouchReleased(ETouchIndex::Type FingerIndex, FVector Location, bool bIsPressed, int32 DeviceIndex);
	void TouchMoved(ETouchIndex::Type FingerIndex, FVector Location, bool bIsPressed, int32 DeviceIndex);

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Camera")
	TObjectPtr<USpringArmComponent> CameraBoom;

	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "ORP|Camera")
	TObjectPtr<UCameraComponent> FollowCamera;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Movement")
	float WalkSpeed = 450.0f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Movement")
	float SprintSpeed = 750.0f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|Movement")
	float InteractDistanceCm = 400.0f;

	UPROPERTY(Replicated, BlueprintReadOnly, Category = "ORP|Vehicle")
	TWeakObjectPtr<AORPVehicle> CurrentVehicle;

	bool bIsSprinting = false;

	// Touch state (used on Android; harmless on PC).
	int32 MoveTouchHandle = INDEX_NONE;
	FVector2D MoveTouchStart = FVector2D::ZeroVector;
	FVector2D LastCameraTouchLocation = FVector2D::ZeroVector;
	bool bHasCameraTouch = false;
};
