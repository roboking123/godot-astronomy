# Godot Astronomy

Real-time sun, moon, and planet positions for **Godot 4.6+**.
Made for accurate day/night cycles and astronomically correct skies.

![Preview](docs/images/preview.png)

## Installation

Copy `addons/godot_astronomy/` into your project's `addons/` folder, then enable it in **Project → Project Settings → Plugins**.

## Usage

Add a `CelestialBody` node to your scene and set its latitude and longitude. It creates the sun and moon lights and updates them every frame.

## Demos

Open the project and press **F5** to choose between a 3D solar system and a day/night cycle above a stone circle.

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
