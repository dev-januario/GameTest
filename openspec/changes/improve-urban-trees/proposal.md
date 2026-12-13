# Proposal

## Why

The scenario's trees break immersion. Each crown is a cluster of deformed spheres
that reads as a green blob, and the trees are short: trunks of 2–4 m and a total
height of about 4–6 m, well below the 7 m lamps and the 6–7 m signal arms. The
player walks straight through them because they have no collision. Front-yard
trees are placed by their own random draw that knows nothing about the house, so
some of them stand right in front of a door or a garage. Nothing moves, so the
street feels frozen even when the weather is windy.

The user asked for better, more realistic trees with more realistic shapes and
sizes, better placement, and a light sway in the wind, "even if it is just a
breath".

## What Changes

- **New tree models**: broadleaf trees have a tapered trunk, branches and a crown
  made of leaf or flower clusters (textured, alpha-cut cards) instead of blobs.
  Palms have a single trunk and a crown of arching fronds with cut-out leaflets.
  Silhouettes are irregular and see-through at the edges, as real crowns are.
- **Species inspired by common Brazilian urban trees** (shape and colour only),
  chosen from reference photos the user shared:
  - a dense rounded green tree;
  - a rounded tree covered in pink bloom;
  - a rounded green tree with hanging yellow flower clusters;
  - a tall slender palm (median, plazas and parks);
  - a short stout palm with a wide crown of long fronds (parks only).
- **Realistic sizes**: median trees about 7–9 m (palms 8.5–10 m), yard trees
  about 5–7 m, park trees about 8–12 m, plaza palms 9–12 m and short palms
  5.5–6.5 m. There is a clear trunk under every crown (at least 2.4 m over
  sidewalks, bike lanes and paths), and no crown reaches over the carriageway.
- **Wind**: crowns and branches always sway gently (a breeze), and sway more
  when the weather's wind rises (rain, storm). The trunk base stays fixed.
  Leaves also flutter a little on top of the branch sway.
- **Collision**: tree trunks block the player. The crowns stay out of reach.
- **Better placement**:
  - yard trees keep the front door, the garage and the driveway clear, with one
    tree per front yard at most, near the sidewalk side of the yard;
  - no tree crown touches a building, a lamp luminaire, a signal head or arm, or
    another tree's trunk;
  - median, plaza and park trees keep their areas, with spacing so that crowns
    do not merge into a single mass.
- **Cost**: the trees keep a fixed, small number of meshes, and their real
  triangle count stays within the current tree cost plus 10%. The graphics
  detail preset still reduces tree detail.
- **Evidence**: eye-level captures (street, median, front yard with door, park,
  plaza), a top view, a night view and a wind check comparing two frames.

## Capabilities

### New Capabilities
- `urban-trees`: shape, size, species, placement, collision, wind sway and cost
  of the scenario's trees.

### Modified Capabilities
<!-- None. No existing spec covers trees; the signal-pole clearance in
     `street-furniture` is unchanged and keeps holding. -->

## Impact

- `scripts/scenario/scenario_builder.gd`: tree candidates and placement rules,
  per-lot door and garage records (written while the houses are built), the
  tree mesh build, and trunk collision.
- New `scripts/scenario/tree_generator.gd` (trunk, branch and leaf-card geometry
  per species, with per-vertex wind weights) and a wind shader shared by bark
  and leaves (`shaders/tree_*.gdshader`).
- `scripts/scenario/scenario_kit.gd` and `scripts/gfx/texture_factory.gd`: bark
  and leaf-cluster materials and textures.
- `scripts/scenario/scenario_world.gd` and
  `scripts/atmosphere/atmosphere_controller.gd`: pass the current wind to the
  tree materials.
- Tests: `tools/validate_scenario.gd` (items 47–55 and new tree checks),
  `tools/validate_scenario_runtime.gd` (player against a trunk),
  `tools/validate_atmosphere.gd` (items 59–60b keep working),
  `tools/measure_scenario_cost.gd` (tree budget).
- New capture tool and report under `docs/`.
