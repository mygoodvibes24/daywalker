extends RefCounted
## WORLD SCALE: the one place the human-scale ratios of Port Vesper live. Sol is a 1.88 m man and
## the city is grand Southern streets around him (the French Quarter, Royal and Chartres: tall
## shuttered doors with transoms, 5 m shop floors, ~4 m storeys, deep cast-iron galleries, heavy
## cornices, 6 m gas lamps; the owner, Dec 17: "the buildings look small" at the Dec RE pass's
## 2.3 m doors and 3.1 m storeys). Generators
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
const DOOR_H := 2.75 # a street door's leaf (French Quarter: tall shuttered doors 2.7-3.2 m; ratio to Sol ~1.46)
const DOOR_W := 1.1 # a single leaf
const DOOR_W_DOUBLE := 1.7 # a pair of French doors
const GRAND_DOOR_H := 3.4 # a landmark's front doors (tower, chapel, club)
const SHOP_TOP := 3.5 # top of a shopfront's glazing / opening (grand shopfronts 3.3-3.8 m)
const SHOP_TOP_QUARTER := 3.7 # the Old Quarter's tall shop bays (the door, its transom and a lintel)
const TRANSOM := 0.6 # the glass fanlight over a street door (its top: DOOR_H + TRANSOM)

# ---------------------------------------------------------------- storeys
const GROUND_STOREY := 4.8 # street floor, slab to slab (grand shop floors: real 4.5-5.5 m)
const GROUND_STOREY_QUARTER := 5.0
const GROUND_STOREY_DOCKS := 5.4 # warehouse fronts
const STOREY := 3.7 # an upper floor, slab to slab (19th-century commercial: real 3.6-4.2 m)
const STOREY_QUARTER := 4.0 # Creole townhouses: floor-length French windows
const STOREY_VELVET := 3.8
const STOREY_DOCKS := 4.2
const CEILING := 3.4 # an old interior's clear height (real 3.0-4.0 m in the Quarter)
const WINDOW_SILL := 0.85
const WINDOW_H := 2.1 # an upper window on an ordinary street (tall sash: real 1.9-2.4 m)
const WINDOW_W := 1.2
const QUARTER_WINDOW_HEAD := 0.75 # wall left over a Quarter French window (its top: storey - this)
const PARAPET := 1.1 # the wall over the roof line
const PARAPET_QUARTER := 0.9
const CORNICE := 1.1 # the two-tier cornice's full height under the roof line (reads heavy from the street)
const CORNICE_DEPTH := 0.55 # its upper tier's projection

# ---------------------------------------------------------------- streets
const LANE := 3.75 # one traffic lane (city.gd ROAD_HALF is one lane each way)
const SIDEWALK := 2.25
const CURB := 0.1 # visual only (sidewalks have no collider, so they stay low: real 0.15 m)
const STREET_LAMP_H := 5.8 # a gas lantern on its cast-iron post, finial included (real 5-6 m)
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
## Dec 17 scale pass: the lens narrowed from 70 to 60 degrees (vertical; settings.gd fov), so the
## arm backs off a touch to keep Sol's share of the frame (was 1.45 / 1.3).
const OTS_ARM := 1.6
const OTS_FIGHT := 1.45
