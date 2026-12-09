extends RefCounted
## WORLD SCALE: the one place the human-scale ratios of Port Vesper live (the owner's Resident
## Evil Requiem references: a 1.8 m person, 2.1 m doors, 3 m storeys, 1.45 m cars). Generators
## preload this (`const WS = preload("res://scripts/world_scale.gd")`) and build from these
## numbers instead of their own, so every building, interior and prop follows one change.
## tests/scale_checks.gd measures the built world against them.
##
## Measured in-engine: Sol (the skinned hero, node scale 1) stands 1.88 m to the top of his hair
## (Head bone 1.59 m), the street enemies 1.77-1.86 m. Sol is right; the world is sized to him.
## Furniture agents (drawers, cabinets, lockers): use the FURNITURE_* heights below.

# ---------------------------------------------------------------- people
const SOL_HEIGHT := 1.88 # top of his hair, feet at 0 (measured: tests/scale_checks.gd)
const PERSON := 1.8 # a typical adult: the reference every ratio below is checked against

# ---------------------------------------------------------------- doors and openings
const DOOR_H := 2.3 # a street door's clear opening (real 2.0-2.4 m; ratio to Sol ~1.22)
const DOOR_W := 1.0 # a single leaf
const DOOR_W_DOUBLE := 1.6 # a pair of French doors
const GRAND_DOOR_H := 2.7 # a landmark's front doors (tower, chapel, club)
const SHOP_TOP := 2.85 # top of a shopfront's glazing / opening (real 2.6-3.0 m)
const SHOP_TOP_QUARTER := 2.95 # the Old Quarter's tall shop bays
const TRANSOM := 0.45 # the glass light over a door

# ---------------------------------------------------------------- storeys
const GROUND_STOREY := 3.9 # street floor, slab to slab (shops: real 3.6-4.2 m)
const GROUND_STOREY_QUARTER := 4.0
const GROUND_STOREY_DOCKS := 4.4 # warehouse fronts
const STOREY := 3.1 # an upper floor, slab to slab (real 2.9-3.3 m)
const STOREY_QUARTER := 3.4 # Creole townhouses: tall French windows
const STOREY_VELVET := 3.2
const STOREY_DOCKS := 3.6
const CEILING := 2.8 # an interior's clear height (real 2.4-3.0 m)
const WINDOW_SILL := 0.85
const WINDOW_H := 1.6
const WINDOW_W := 1.1

# ---------------------------------------------------------------- streets
const LANE := 3.75 # one traffic lane (city.gd ROAD_HALF is one lane each way)
const SIDEWALK := 2.25
const CURB := 0.1 # visual only (sidewalks have no collider, so they stay low: real 0.15 m)
const STREET_LAMP_H := 4.6
const STAIR_RISE := 0.175 # real 0.17-0.18 m
const STAIR_TREAD := 0.28

# ---------------------------------------------------------------- vehicles
## The generated 1970s models (tools/build_vehicle_assets.gd) come out at 1.54 m (sedan) and
## 1.77 m (pickup). Real: a 1970s full-size sedan 1.37-1.45 m x 5.3-5.6 m, a C10 pickup ~1.75 m.
const SEDAN_SCALE := 0.94 # -> 1.45 m tall, 5.08 m long, 1.99 m wide
const PICKUP_SCALE := 1.0 # -> 1.77 m tall, 5.2 m long

# ---------------------------------------------------------------- furniture and props
const TABLE_H := 0.76
const CHAIR_SEAT := 0.45
const COUNTER_H := 0.92
const FURNITURE_DRAWER_H := 0.8 # a chest of drawers / desk
const FURNITURE_CABINET_H := 1.9 # a tall cabinet, wardrobe or locker
const CRATE := 0.8 # a wooden crate's side
const HYDRANT_H := 0.8
const BIN_H := 1.0

# ---------------------------------------------------------------- the camera
## The over-the-shoulder arm (player.gd OTS_ARM / OTS_FIGHT): the reference frames Leon from the
## head to about the thigh, his back a third of the frame wide, his head in the top quarter.
const OTS_ARM := 1.45
const OTS_FIGHT := 1.3
