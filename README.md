# Godot Astronomy

Real-time sun, moon, and planet positions for **Godot 4.6+**, in pure GDScript with no dependencies.

![Preview](docs/images/preview.png)

- Sun, moon, and Mercury–Neptune positions for any time and place
- Sunrise, sunset, and moon phase search
- `CelestialBody` node that drives sun and moon lights for day/night cycles

## Installation

Copy `addons/godot_astronomy/` into your project's `addons/` folder, then enable it in **Project → Project Settings → Plugins**.

## Usage

**In a scene:** add a `CelestialBody` node and set its latitude and longitude. It creates the sun and moon lights and updates them every frame.

**In code:** times are UTC, angles are in degrees, and longitude is positive to the east.

```gdscript
# Sun and moon over Taipei
var sky := AstroEngine.compute(2026, 6, 4, 14, 30, 0.0, 25.033, 121.565)
print(sky.sun_alt, " ", sky.moon_phase_deg)  # Phase: 0 = new, 180 = full

# Next sunrise within one day (null if there is none)
var now := AstroTime.make_time(2026, 6, 4, 0, 0, 0.0)
var sunrise := AstroSearch.search_rise_set(
	AstroSearch.Body.SUN, AstroSearch.Direction.RISE,
	25.033, 121.565, 0.0, now, 1.0)
```

More recipes are in [`demo/examples.gd`](demo/examples.gd). For the full API, press **F1** in the editor and search for a class:

| Class | Purpose |
|-------|---------|
| `AstroEngine` | Sun and moon data in one call |
| `AstroSearch` | Rise, set, and moon phase times |
| `AstroPlanets` | Planet positions |
| `AstroSun`, `AstroMoonMeeus`, `AstroMoon` | Sun position, moon position, libration |
| `AstroCoords`, `AstroTime` | Coordinate transforms and time |
| `CelestialBody`, `CelestialState` | Scene node and its current state |

## Demos

Open the project and press **F5** to choose between a 3D solar system and a day/night cycle above a stone circle. Planet directions are real; sizes and distances are not to scale.

## Accuracy

| Model | Accuracy |
|-------|----------|
| Sun (VSOP87) | < 1 arcsecond, within 4000 years of J2000 |
| Moon (Meeus) | ~10 arcseconds, modern dates |

## Credits

Algorithms ported from [cosinekitty/astronomy](https://github.com/cosinekitty/astronomy) by Don Cross (MIT). Moon position from Jean Meeus, *Astronomical Algorithms*, chapter 47.

Planet maps in the demos are public-domain NASA imagery; see [SOURCES.md](demo/textures/SOURCES.md).

## License

[MIT](LICENSE)
