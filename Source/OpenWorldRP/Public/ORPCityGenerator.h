#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "ORPCityGenerator.generated.h"

class UStaticMesh;
class UMaterialInterface;
class UMaterialInstanceDynamic;

/**
 * Procedural city for the MainCity level.
 *
 * Place ONE instance in the level (see README). Behaviour:
 *  - Decor (roads, buildings, trees, lamps, default sun/sky light) is generated
 *    locally on every peer from the same seed => identical city everywhere,
 *    zero network traffic for static geometry.
 *  - Parked vehicles and fallback PlayerStarts are spawned by the authority
 *    (server) and therefore replicate normally.
 *
 * Replace the blocky basic-shape look with real meshes/materials later:
 * materials from /Game/Materials (created by Tools/CreatePrototypeContent.py
 * or imported manually) are picked up automatically when present.
 */
UCLASS(BlueprintType, Blueprintable)
class AORPCityGenerator : public AActor
{
	GENERATED_BODY()

public:
	AORPCityGenerator();

	virtual void BeginPlay() override;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	int32 GridBlocks = 5;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	float BlockSizeCm = 4000.0f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	float RoadWidthCm = 1200.0f;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	int32 Seed = 1337;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	int32 ParkedVehicleCount = 14;

	UPROPERTY(EditAnywhere, BlueprintReadWrite, Category = "ORP|City")
	bool bSpawnDefaultSkyAndSun = true;

protected:
	void GenerateDecor();
	void SpawnAuthorityActors();
	void SpawnBox(const FString& Name, const FVector& Location, const FVector& SizeCm,
		UMaterialInterface* Material, const FRotator& Rotation = FRotator::ZeroRotator);
	void SpawnCylinder(const FString& Name, const FVector& Location, const FVector& Scale,
		UMaterialInterface* Material);
	void SpawnSphere(const FString& Name, const FVector& Location, float Scale,
		UMaterialInterface* Material);
	UMaterialInterface* GetColorMaterial(const FColor& Color);
	UMaterialInterface* GetMaterialIfExists(const TCHAR* Path) const;
	float BlockCenterCoord(int32 Index) const;
	float RoadCenterCoord(int32 RoadIndex) const;
	float CityExtentCm() const;

	UPROPERTY()
	TObjectPtr<UStaticMesh> CubeMesh;

	UPROPERTY()
	TObjectPtr<UStaticMesh> CylinderMesh;

	UPROPERTY()
	TObjectPtr<UStaticMesh> SphereMesh;

	UPROPERTY()
	TObjectPtr<UMaterialInterface> BasicShapeMaterial;

	UPROPERTY()
	TMap<int32, TObjectPtr<UMaterialInstanceDynamic>> ColorMaterialCache;

	// mutable: filled lazily by const GetMaterialIfExists()
	mutable TMap<FString, TObjectPtr<UMaterialInterface>> NamedMaterialCache;
};
