# CHEMICAL zone textures

Drop replacement surfaces here. Every file is optional: a slot with no file
falls back to the shared texture one folder up, so the zone can be re-skinned
one surface at a time. Geometry is unchanged.

Name each file `<slot>_diff.png`, plus optional `<slot>_nor.png` (normal) and
`<slot>_rough.png` (roughness). An override `_diff` without its own `_nor`
renders flat rather than borrowing the default's relief.

| slot         | used for                                    | replaces                  |
|--------------|---------------------------------------------|---------------------------|
| `deck`       | hall floor                                  | concrete_floor_painted    |
| `wall`       | hall walls, intersection walls              | factory_wall              |
| `shaft_wall` | the CLIMB / FALL cylinder                   | corrugated_iron_02        |
| `struct`     | beams, columns, rails, machinery            | rusty_metal               |
| `walk`       | gratings and walkways                       | metal_grate_rusty         |
| `plate`      | plate, ducts, machine housings (shaft, hub) | metal_plate               |
| `container`  | shipping containers, intersection crates    | container_side            |
| `crate`      | small crates in the hall bays               | blue_metal_plate          |

Textures are tinted by the zone palette (teal-cyan), so author them fairly
neutral. Add an entry to ../CREDITS.md for anything not made in-house.
