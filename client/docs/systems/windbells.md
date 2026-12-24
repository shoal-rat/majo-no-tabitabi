# Return bells

Desktop, Android and web exports use this Godot system. The first flight uses the flooded trial ground. Only the eastern post road requires a delivery. Free travel, the four other summits and the letter home remain optional.

## First flight and discovery

The first broom ride teaches the call and landing. Advanced cards can resume once the landing and the lake crossing are over. The chapter-two lake objective points west, with chevrons from the player's map position. It has no range or named destination until the first approach within 99 horizontal metres of the stone arch. This radius covers the existing eclipse trigger 12 m away. A shore trail, a sign and a gust give a second reading of the landmark from the ground. The arch and its solid disappear together on restoring the dry world.

## Crossing and landing

Each row in `systems/windbells/roads.gd` holds a horizontal ellipse and one or two surveyed polylines. A sleeping bell covers all flight altitudes. At 117 m beyond the edge the rider gets advance notice and an unnamed boundary on the map. Leaving restores the normal controls. Neither an encounter nor a detour changes the tracked quest. Only entering the boundary, or loading existing progress for that place, records its name.

The mount check and both sides of the movement tick enforce the boundary. The return wind catches a mounted rider without spending stamina or requiring wings. It sets a witch who glides on her own [wings](player.md#wings-of-light) down in the same way, and lends none inside: asking for them says whose wind sleeps there. Descent slows from 18 m/s to 3 m/s, with 6 m/s steering. Over open water or a steep face a one-time radial search looks for dry ground in the same pass. When found, the wind carries the rider to that bank before releasing her. A save during this crossing records the bank. Normal gliding and falls use the player's regular rules.

## Five approaches

| Place | Trail start (x, z) | Bell (x, z) | What to follow |
| --- | --- | --- | --- |
| East Post Hill | 1130, −164 | 858, −4 | Collect the letter under the red flag. Walk past the hillside stamp at 1000, −64, then deliver it at the bell. |
| Sea cliff | 210, 522 | 36, 552 | Spray breaks at the cliff's foot over the Mirror Lake and climbs the rock until the bell has rung. Follow the bent pennants along the lee stairs. The sea mist parts over a landable island at −120, 866. |
| Frostwatch | 214, −530 | 366, −658 | Find the next banded pole by its chime, with boot prints on the lee side. The nearest segment updates the bearing after a detour. |
| West pass | −842, −538 | −848, −754 | A clear line through the canopy frames the bell. The railed stairs run about 268 m in plan, the narrow crest about 217 m. The cord reaches ground level. |
| South pasture | 1660, 422 | 1474, 532 | The shepherd takes in the flag and points at the track. From the summit the two mills start at different times. |

The east road alone uses stages 0, 1, 2 and 3. It gates the end of the existing `mages.wilds` step, after camp. A player who rang it earlier keeps the unlock. A save beyond that step does not go back. The other four roads start at stage 2 and accept any grounded approach within reach of their summit. There is no hidden progress counter. The last bell brings a letter home in any order. Episode two's camp account and pass inscription explain the distinction. An earlier save that missed the camp can learn the story at the postbox.

## Implementation and persistence

- `roads.gd` feeds the terrain path channel, vegetation clearance, camera sightline, geometry, interactions and maps. The island uses the heightfield, water mask and streamed terrain collision. It is still present in fog.
- `trails.gd` builds nearby detail in batches. The wind, spray and snow use a vertex shader. Fine flakes, spray, pebbles and island plants scale with quality. Important trail markers and the cover of the fog are constant.
- The fog over the island (`fog_bank.gdshader`) is a heap of 14 great billows and some 210 small ones on their crowns, in the five colours the clouds of that hour wear (`cloud_look.gdshaderinc`), so from the coast it is one more cloud that lies on the sea. Each billow takes the light half by its own round and half by the great one it sits on: lit one by one they fall apart into balls. The great ones shade one another. The smaller growth of the volume shapes the puffs as well, so none sits there like a ball, and the foot runs out over the water and is gone in rags before it touches it. Within some 200 m the fog loses its shade by degrees: from close by one looks into it, not at it. Before a rider's face the billows shrink away one by one. When the bell has rung they part, sink and are gone.
- The same snow mask drives grass, detailed terrain and fallback terrain.
- Forest layout uses the existing grounded offsets in `data/world_fixes.json`. Low fir branches can be wider than the original prototype. The ridge survey allowed room for the outer sprays (1.48 times the bounding radius plus 1.5 m on the snow road, with an extra apron at a bell). The same 55 trees stay in their original chunks with the same IDs for felling and loading, and the collision follows the slope. Deciduous crowns high over the wide road keep their shade.
- The lee and outer pass roads have a narrow graded footing. The centreline is sampled before grading. The cut and fill taper to zero at 6 m and never exceed 1.42 m. It affects the same near terrain, texture and physics grid, with no change to the distant terrain budget. The pass tower faces between the two approaches so neither leads into a pier.
- `stoneway.gd` joins flights on a shared mitre. Broad treads get a small crown, a draining outer course and a solid coping edge. Steep grades carry a reduced lip or a run of pitched slabs, so the step edges don't stop a walking capsule. Check against both the grid interpolation and the actual LOD 0 face. A low triangle face can hide a projecting corner on the diagonal. Marker posts and the split rail have simple physical shells. Flags, relief and flowers don't snag the player.
- The timber gate, pulley, casting and flared crown share a 3.54 m span between the posts. The stone feet sit on the terrain, with short footings on the western tower. A separate smooth shell carries the player and camera on the posts, roof and casting. Only the bell swings. The pull runs beside the opening. The western rope hangs off centre so it clears the path underneath.
- During the closing dialogue the camera looks towards the mills or island. The sea shot cuts to a 24° view over the cape, leaving the foreground free for the open book. On release the unobstructed arch frames the same bearing. Set the direction just once, before the first line. Skipping and steering work immediately, even while the mist is lifting.
- The existing `wind_<id>_seen`, `_taken`, `_passed`, `_awake` and `wind_law` flags stay in the journey. Older stamps count as discovery and are left intact. New flags `wind_arch_seen` and `wind_first_landing` default to false. No save schema, quest step index or installation preferences change.

## Crossing to the light

Two red bands and a broken band of lantern glass give a bearing from the arch. The shaft, lantern and gallery stay in the distant view. The cut stones, shutters and balustrade fittings stop drawing beyond the near approach. The apron follows the existing skerry into a level circle below the door. A very short spur keeps the treads free of grass. Neither the island footprint nor the height of the landing has changed.

The outside wall can be climbed. The threshold, lantern cap and gallery rail are separate smooth barriers. A hands-off fall back into the gallery should settle on its floor, 14.32 m above the apron. The follow camera can lift the beginning of a sweep to see past a low rail, provided both parts of the new route to the eye are clear.

After the coast has opened, land on the step or beside it and read the copper plate. The door
is within reach at 2.64 m on the seaward side. The two hinge strokes trip two small glass lamps,
0.38 s apart. The reply from the coast cannot arrive faster than the sound would travel both ways
at 343 m/s. If the reader lingers on the second line, hold the reply until the cut across the water.
A short swing and a glint on the actual belfry share that return cue. A skip leaves full control
with the player. A replay uses the ring and sound without moving the camera.

The only persistent addition is `wind_lantern_reply`. It restores the two lamps and the new paragraph
on the same coastal page. It does not award a stamp or change route, chapter or flight access.

## Landscape references

- [Étretat, Normandy](https://en.normandie-tourisme.fr/unmissable-sites/etretat/) informed the chalk layers, grass above the arch, cliff path and pale shingle on the waterline.
- [Nugget Point, Otago](https://lostraveleros.com/que-hacer-en-dunedin/) suggested a lighthouse silhouetted among detached rock stacks. The headland becomes a small offshore island here.
- [Trinity House on daymarks](https://www.trinityhouse.co.uk/about-us/trinity-house-faq/why-are-lighthouses-different-colours-and-heights) informed the bands that make the light recognisable against sky and cliff.
- [South Stack on Anglesey](https://www.visitanglesey.co.uk/en-gb/region/west) and [the coastal path](https://avenue85.co.uk/blogs/advice-inspiration/best-things-to-do-anglesey-families) suggested the contrast between a bright masonry tower on an open grass slope and the darker intertidal rock.
- [Kinderdijk](https://kinderdijk.nl/en/visit-the-windmills/) informed the spacing and legible sails of working mills in a shared landscape. Here the mills belong to the pastoral valley.
- The [Cairngorm plateau](https://www.kompaswatches.com/blog/cairngorms-winter-guide) informed the loss of the horizon in blowing snow. Short-range markers and sounds are game navigation aids.

## Checks

From `client/`, run the project wrapper. The long walking pass drives real movement and interaction input along all six approaches, including both branches. It goes back down both paved roads, then from the trail to the open bank and back. There is no jump on a paved route. Add `--sweep_bells` to the long run for 55 more crossings, including the last pier. The usual story driver travels by placement between objectives.

```sh
tools/godot.sh --headless --fixed-fps 30 --path . -s res://tests/runner.gd -- --nosave --only=test_windbells.gd --walk_bells --file-timeout=2400
tools/godot.sh --headless --fixed-fps 30 --path . -s res://tests/runner.gd -- --nosave --only=test_tide_lantern.gd
tools/godot.sh --headless --fixed-fps 30 --path . -s res://tests/runner.gd -- --nosave --only=test_inn_street.gd
tools/godot.sh --headless --fixed-fps 30 --path . -s res://tests/runner.gd -- --nosave --only=test_story.gd
```

The checks cover the atmospheric changes, opening sighting, old flags, alternate ascents, offshore landing and reload, a clear view over the western ridge and open racing lines. Touch controls, actual WebGL devices and mobile frame times need separate hardware checks.
