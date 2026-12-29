#include "ORPCityGenerator.h"
#include "ORPVehicle.h"
#include "Engine/DirectionalLight.h"
#include "Engine/Light.h"
#include "Engine/PointLight.h"
#include "Engine/SkyLight.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerStart.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialInterface.h"
#include "UObject/ConstructorHelpers.h"

AORPCityGenerator::AORPCityGenerator()
{
	PrimaryActorTick.bCanEverTick = false;

	static ConstructorHelpers::FObjectFinder<UStaticMesh> CubeFinder(TEXT("/Engine/BasicShapes/Cube.Cube"));
	static ConstructorHelpers::FObjectFinder<UStaticMesh> CylinderFinder(TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
	static ConstructorHelpers::FObjectFinder<UStaticMesh> SphereFinder(TEXT("/Engine/BasicShapes/Sphere.Sphere"));
	static ConstructorHelpers::FObjectFinder<UMaterialInterface> BasicMatFinder(TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
	if (CubeFinder.Succeeded()) CubeMesh = CubeFinder.Object;
	if (CylinderFinder.Succeeded()) CylinderMesh = CylinderFinder.Object;
	if (SphereFinder.Succeeded()) SphereMesh = SphereFinder.Object;
	if (BasicMatFinder.Succeeded()) BasicShapeMaterial = BasicMatFinder.Object;
}

void AORPCityGenerator::BeginPlay()
{
	Super::BeginPlay();

	GenerateDecor();

	if (HasAuthority())
	{
		SpawnAuthorityActors();
	}
}

float AORPCityGenerator::BlockCenterCoord(int32 Index) const
{
	const float Pitch = BlockSizeCm + RoadWidthCm;
	const float HalfGrid = (static_cast<float>(GridBlocks) - 1.0f) * 0.5f;
	return (static_cast<float>(Index) - HalfGrid) * Pitch;
}

float AORPCityGenerator::RoadCenterCoord(int32 RoadIndex) const
{
	const float Pitch = BlockSizeCm + RoadWidthCm;
	const float FirstBlockCenter = BlockCenterCoord(0);
	return FirstBlockCenter - Pitch * 0.5f + static_cast<float>(RoadIndex) * Pitch;
}

float AORPCityGenerator::CityExtentCm() const
{
	const float Pitch = BlockSizeCm + RoadWidthCm;
	return static_cast<float>(GridBlocks) * Pitch + RoadWidthCm;
}

UMaterialInterface* AORPCityGenerator::GetMaterialIfExists(const TCHAR* Path) const
{
	if (!Path || !*Path) return nullptr;
	if (UMaterialInterface** Cached = NamedMaterialCache.Find(Path)) return *Cached;
	UMaterialInterface* Mat = LoadObject<UMaterialInterface>(nullptr, Path);
	if (Mat)
	{
		NamedMaterialCache.Add(Path, Mat);
		return Mat;
	}
	return nullptr;
}

UMaterialInterface* AORPCityGenerator::GetColorMaterial(const FColor& Color)
{
	const int32 Key = static_cast<int32>(Color.R) |
		(static_cast<int32>(Color.G) << 8) |
		(static_cast<int32>(Color.B) << 16);
	if (UMaterialInstanceDynamic** Cached = ColorMaterialCache.Find(Key)) return *Cached;
	if (!BasicShapeMaterial) return nullptr;

	UMaterialInstanceDynamic* MID = UMaterialInstanceDynamic::Create(BasicShapeMaterial, this);
	if (MID)
	{
		MID->SetVectorParameterValue(TEXT("Color"), FLinearColor(Color));
		ColorMaterialCache.Add(Key, MID);
	}
	return MID;
}

void AORPCityGenerator::SpawnBox(const FString& Name, const FVector& Location, const FVector& SizeCm,
	UMaterialInterface* Material, const FRotator& Rotation)
{
	UWorld* World = GetWorld();
	if (!World || !CubeMesh) return;

	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AStaticMeshActor* Actor = World->SpawnActor<AStaticMeshActor>(AStaticMeshActor::StaticClass(), Location, Rotation, Params);
	if (!Actor) return;

	Actor->SetActorLabel(Name);
	Actor->SetActorScale3D(FVector(SizeCm.X / 100.0f, SizeCm.Y / 100.0f, SizeCm.Z / 100.0f));
	if (UStaticMeshComponent* Comp = Actor->GetStaticMeshComponent())
	{
		Comp->SetMobility(EComponentMobility::Static);
		Comp->SetStaticMesh(CubeMesh);
		if (Material) Comp->SetMaterial(0, Material);
		Comp->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
	}
}

void AORPCityGenerator::SpawnCylinder(const FString& Name, const FVector& Location, const FVector& Scale,
	UMaterialInterface* Material)
{
	UWorld* World = GetWorld();
	if (!World || !CylinderMesh) return;

	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AStaticMeshActor* Actor = World->SpawnActor<AStaticMeshActor>(AStaticMeshActor::StaticClass(), Location, FRotator::ZeroRotator, Params);
	if (!Actor) return;

	Actor->SetActorLabel(Name);
	Actor->SetActorScale3D(Scale);
	if (UStaticMeshComponent* Comp = Actor->GetStaticMeshComponent())
	{
		Comp->SetMobility(EComponentMobility::Static);
		Comp->SetStaticMesh(CylinderMesh);
		if (Material) Comp->SetMaterial(0, Material);
		Comp->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	}
}

void AORPCityGenerator::SpawnSphere(const FString& Name, const FVector& Location, float Scale,
	UMaterialInterface* Material)
{
	UWorld* World = GetWorld();
	if (!World || !SphereMesh) return;

	FActorSpawnParameters Params;
	Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	AStaticMeshActor* Actor = World->SpawnActor<AStaticMeshActor>(AStaticMeshActor::StaticClass(), Location, FRotator::ZeroRotator, Params);
	if (!Actor) return;

	Actor->SetActorLabel(Name);
	Actor->SetActorScale3D(FVector(Scale, Scale, Scale));
	if (UStaticMeshComponent* Comp = Actor->GetStaticMeshComponent())
	{
		Comp->SetMobility(EComponentMobility::Static);
		Comp->SetStaticMesh(SphereMesh);
		if (Material) Comp->SetMaterial(0, Material);
		Comp->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	}
}

void AORPCityGenerator::GenerateDecor()
{
	UWorld* World = GetWorld();
	if (!World) return;

	FRandomStream Random(Seed);
	const float Extent = CityExtentCm();

	// Optional material assets created by Tools/CreatePrototypeContent.py
	UMaterialInterface* AsphaltMat = GetMaterialIfExists(TEXT("/Game/Materials/M_Asphalt.M_Asphalt"));
	UMaterialInterface* SidewalkMat = GetMaterialIfExists(TEXT("/Game/Materials/M_Sidewalk.M_Sidewalk"));
	UMaterialInterface* GlassMat = GetMaterialIfExists(TEXT("/Game/Materials/M_GlassBuilding.M_GlassBuilding"));
	if (!AsphaltMat) AsphaltMat = GetColorMaterial(FColor(28, 28, 30));
	if (!SidewalkMat) SidewalkMat = GetColorMaterial(FColor(150, 150, 148));

	static const FColor BuildingPalette[] = {
		FColor(110, 115, 125), FColor(140, 125, 110), FColor(95, 110, 140),
		FColor(160, 140, 110), FColor(125, 105, 100), FColor(80, 95, 115),
		FColor(170, 160, 145), FColor(100, 100, 100)
	};
	const FColor GrassColor(55, 95, 55);
	const FColor RoofColor(45, 45, 48);
	const FColor TrunkColor(95, 65, 40);
	const FColor LeafColor(45, 120, 50);
	const FColor LampPoleColor(40, 40, 45);
	const FColor LampHeadColor(255, 225, 150);

	// Ground slab under everything (avoids the void in an Empty Level).
	SpawnBox(TEXT("Ground"), FVector(0, 0, -15), FVector(Extent + 8000, Extent + 8000, 30),
		GetMaterialIfExists(TEXT("/Game/Materials/M_Ground.M_Ground")) ? GetMaterialIfExists(TEXT("/Game/Materials/M_Ground.M_Ground")) : GetColorMaterial(GrassColor));

	// Roads (GridBlocks+1 in each direction).
	for (int32 r = 0; r <= GridBlocks; ++r)
	{
		const float C = RoadCenterCoord(r);
		SpawnBox(FString::Printf(TEXT("RoadX_%d"), r), FVector(C, 0, 4), FVector(RoadWidthCm, Extent, 8), AsphaltMat);
		SpawnBox(FString::Printf(TEXT("RoadY_%d"), r), FVector(0, C, 5), FVector(Extent, RoadWidthCm, 8), AsphaltMat);
	}

	// Blocks: sidewalk + buildings + trees.
	for (int32 ix = 0; ix < GridBlocks; ++ix)
	{
		for (int32 iy = 0; iy < GridBlocks; ++iy)
		{
			const float CX = BlockCenterCoord(ix);
			const float CY = BlockCenterCoord(iy);

			SpawnBox(FString::Printf(TEXT("Sidewalk_%d_%d"), ix, iy), FVector(CX, CY, 10),
				FVector(BlockSizeCm + 400, BlockSizeCm + 400, 20), SidewalkMat);

			const int32 BuildingCount = Random.RandRange(2, 4);
			for (int32 b = 0; b < BuildingCount; ++b)
			{
				const float BW = Random.FRandRange(1100.0f, 2100.0f);
				const float BD = Random.FRandRange(1100.0f, 2100.0f);
				const float BH = Random.FRandRange(1200.0f, 5200.0f);
				const float Margin = 900.0f;
				const float BX = CX + Random.FRandRange(-(BlockSizeCm * 0.5f - Margin), BlockSizeCm * 0.5f - Margin);
				const float BY = CY + Random.FRandRange(-(BlockSizeCm * 0.5f - Margin), BlockSizeCm * 0.5f - Margin);

				UMaterialInterface* BuildingMat = nullptr;
				const int32 PaletteIndex = Random.RandRange(0, 7);
				if (GlassMat && Random.RandBool()) BuildingMat = GlassMat;
				else BuildingMat = GetColorMaterial(BuildingPalette[PaletteIndex]);

				SpawnBox(FString::Printf(TEXT("Building_%d_%d_%d"), ix, iy, b),
					FVector(BX, BY, 20 + BH * 0.5f), FVector(BW, BD, BH), BuildingMat);

				// Roof cap.
				SpawnBox(FString::Printf(TEXT("Roof_%d_%d_%d"), ix, iy, b),
					FVector(BX, BY, 20 + BH + 15), FVector(BW + 60, BD + 60, 30), GetColorMaterial(RoofColor));

				// Two horizontal window bands on the south face (cheap detail).
				if (GlassMat)
				{
					for (int32 band = 0; band < 2; ++band)
					{
						const float BandZ = 20 + BH * (0.35f + 0.35f * static_cast<float>(band));
						SpawnBox(FString::Printf(TEXT("Windows_%d_%d_%d_%d"), ix, iy, b, band),
							FVector(BX, BY - BD * 0.5f - 6, BandZ), FVector(BW * 0.9f, 12, BH * 0.18f), GlassMat);
					}
				}
			}

			// Trees at random block corners.
			const int32 TreeCount = Random.RandRange(1, 4);
			for (int32 t = 0; t < TreeCount; ++t)
			{
				const float TX = CX + Random.FRandRange(-BlockSizeCm * 0.5f, BlockSizeCm * 0.5f);
				const float TY = CY + (Random.RandBool() ? -1.0f : 1.0f) * Random.FRandRange(BlockSizeCm * 0.35f, BlockSizeCm * 0.52f);
				SpawnCylinder(FString::Printf(TEXT("TreeTrunk_%d_%d_%d"), ix, iy, t),
					FVector(TX, TY, 170), FVector(0.35f, 0.35f, 3.0f), GetColorMaterial(TrunkColor));
				SpawnSphere(FString::Printf(TEXT("TreeTop_%d_%d_%d"), ix, iy, t),
					FVector(TX, TY, 380), 3.2f, GetColorMaterial(LeafColor));
			}
		}
	}

	// Street lamps at intersections (mesh only - real PointLights everywhere
	// would murder mobile FPS; add a few real lights in the editor by hand).
	for (int32 rx = 0; rx <= GridBlocks; ++rx)
	{
		for (int32 ry = 0; ry <= GridBlocks; ++ry)
		{
			const float X = RoadCenterCoord(rx) + RoadWidthCm * 0.42f;
			const float Y = RoadCenterCoord(ry) + RoadWidthCm * 0.42f;
			SpawnCylinder(FString::Printf(TEXT("LampPole_%d_%d"), rx, ry), FVector(X, Y, 320),
				FVector(0.18f, 0.18f, 6.0f), GetColorMaterial(LampPoleColor));
			SpawnSphere(FString::Printf(TEXT("LampHead_%d_%d"), rx, ry), FVector(X, Y, 640),
				0.45f, GetColorMaterial(LampHeadColor));
		}
	}

	// Default sky/sun so an Empty Level is playable immediately.
	if (bSpawnDefaultSkyAndSun)
	{
		FActorSpawnParameters LightParams;
		LightParams.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;

		if (ADirectionalLight* Sun = World->SpawnActor<ADirectionalLight>(ADirectionalLight::StaticClass(),
			FVector(0, 0, 3000), FRotator(-48.0f, -35.0f, 0.0f), LightParams))
		{
			Sun->SetActorLabel(TEXT("ORP_DefaultSun"));
			if (UDirectionalLightComponent* Comp = Sun->GetLightComponent())
			{
				Comp->SetIntensity(3.0f);
				Comp->SetMobility(EComponentMobility::Movable);
				Comp->SetCastShadows(true);
			}
		}
		if (ASkyLight* Sky = World->SpawnActor<ASkyLight>(ASkyLight::StaticClass(), FVector(0, 0, 2000), FRotator::ZeroRotator, LightParams))
		{
			Sky->SetActorLabel(TEXT("ORP_DefaultSkyLight"));
			if (USkyLightComponent* Comp = Sky->GetLightComponent())
			{
				Comp->SetMobility(EComponentMobility::Movable);
			}
		}
	}
}

void AORPCityGenerator::SpawnAuthorityActors()
{
	UWorld* World = GetWorld();
	if (!World) return;

	FRandomStream Random(Seed + 777);

	// Parked vehicles along random roads.
	for (int32 i = 0; i < ParkedVehicleCount; ++i)
	{
		const int32 RoadIndex = Random.RandRange(0, GridBlocks);
		const float RoadCoord = RoadCenterCoord(RoadIndex);
		const float Along = Random.FRandRange(-CityExtentCm() * 0.42f, CityExtentCm() * 0.42f);
		const float LaneOffset = (Random.RandBool() ? -1.0f : 1.0f) * RoadWidthCm * 0.28f;

		FVector Location;
		FRotator Rotation;
		if (Random.RandBool())
		{
			Location = FVector(RoadCoord + LaneOffset, Along, 10);
			Rotation = FRotator(0, Random.RandBool() ? 90.0f : -90.0f, 0);
		}
		else
		{
			Location = FVector(Along, RoadCoord + LaneOffset, 10);
			Rotation = FRotator(0, Random.RandBool() ? 0.0f : 180.0f, 0);
		}

		FActorSpawnParameters Params;
		Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AdjustIfPossibleButAlwaysSpawn;
		if (AORPVehicle* Vehicle = World->SpawnActor<AORPVehicle>(AORPVehicle::StaticClass(), Location, Rotation, Params))
		{
			Vehicle->SetActorLabel(FString::Printf(TEXT("ParkedCar_%d"), i));
		}
	}

	// Fallback PlayerStarts if the designer did not place any in the level.
	bool bHasPlayerStart = false;
	for (TActorIterator<APlayerStart> It(World); It; ++It)
	{
		bHasPlayerStart = true;
		break;
	}
	if (!bHasPlayerStart)
	{
		for (int32 ix = 0; ix < 3; ++ix)
		{
			for (int32 iy = 0; iy < 3; ++iy)
			{
				const FVector Location(BlockCenterCoord(ix) + BlockSizeCm * 0.62f,
					BlockCenterCoord(iy) + BlockSizeCm * 0.62f, 60);
				FActorSpawnParameters Params;
				Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
				if (APlayerStart* Start = World->SpawnActor<APlayerStart>(APlayerStart::StaticClass(), Location, FRotator(0, 45, 0), Params))
				{
					Start->SetActorLabel(FString::Printf(TEXT("ORP_PlayerStart_%d_%d"), ix, iy));
				}
			}
		}
		UE_LOG(LogTemp, Log, TEXT("ORPCityGenerator: spawned fallback PlayerStarts (none found in level)"));
	}
}
