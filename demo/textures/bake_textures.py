"""Prepare the planet textures used by the demo scenes.

Usage: uv run --with numpy,scipy,pillow bake_textures.py <folder with source maps>

The source maps are the public-domain NASA images listed in SOURCES.md, saved
under the names in SOURCE_FILES. Everything else is generated from noise.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d, map_coordinates

Image.MAX_IMAGE_PIXELS = None

OUTPUT_DIR = Path(__file__).resolve().parent
JPEG_QUALITY = 78
SOURCE_FILES = {
    "earth_day": "world.topo.bathy.200407.3x5400x2700.jpg",
    "earth_night": "earthlights.jpg",
    "moon": "moon.jpg",
    "moon_height": "moon_height.jpg",
    "mars": "mars.jpg",
    "mercury": "mercury.jpg",
    "jupiter": "jupiter.jpg",
}


def smoothstep(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def sphere_points(width):
    """Unit vectors for an equirectangular grid: +Y is north, longitude grows eastward."""
    height = width // 2
    lon = (np.arange(width, dtype=np.float32) + 0.5) / width * 2.0 * np.pi - np.pi
    lat = np.pi / 2.0 - (np.arange(height, dtype=np.float32) + 0.5) / height * np.pi
    lon, lat = np.meshgrid(lon, lat)
    return np.stack([np.cos(lat) * np.sin(lon), np.sin(lat), np.cos(lat) * np.cos(lon)], axis=-1)


def points_to_pixels(points, width):
    height = width // 2
    lon = np.arctan2(points[..., 0], points[..., 2])
    lat = np.arcsin(np.clip(points[..., 1], -1.0, 1.0))
    return np.stack([(0.5 - lat / np.pi) * height - 0.5, (lon / (2.0 * np.pi) + 0.5) * width - 0.5])


def sample_map(values, points):
    """Bilinear lookup that wraps in longitude and clamps at the poles."""
    height, width = values.shape
    padded = np.pad(np.pad(values, ((0, 0), (1, 1)), mode="wrap"), ((1, 1), (0, 0)), mode="edge")
    pixels = points_to_pixels(points, width) + 1.0
    return map_coordinates(padded, pixels, order=1, mode="nearest").astype(np.float32)


class GradientNoise:
    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        self.permutation = np.tile(rng.permutation(256), 3).astype(np.int32)
        gradients = rng.normal(size=(256, 3))
        self.gradients = (gradients / np.linalg.norm(gradients, axis=1, keepdims=True)).astype(np.float32)

    def sample(self, points):
        cell = np.floor(points).astype(np.int32)
        frac = (points - cell).astype(np.float32)
        cell &= 255
        fade = frac * frac * frac * (frac * (frac * 6.0 - 15.0) + 10.0)
        perm = self.permutation
        total = np.zeros(points.shape[:-1], dtype=np.float32)
        for corner in range(8):
            offset = np.array([corner & 1, corner >> 1 & 1, corner >> 2 & 1])
            index = perm[perm[perm[cell[..., 0] + offset[0]] + cell[..., 1] + offset[1]] + cell[..., 2] + offset[2]]
            weight = np.prod(np.where(offset, fade, 1.0 - fade), axis=-1)
            total += weight * np.sum(self.gradients[index] * (frac - offset), axis=-1)
        return total * 1.6

    def fbm(self, points, octaves, gain=0.5, ridged=False):
        total = np.zeros(points.shape[:-1], dtype=np.float32)
        amplitude, norm = 1.0, 0.0
        for octave in range(octaves):
            value = self.sample(points * 2.0**octave + octave * 17.3)
            if ridged:
                value = 1.0 - 2.0 * np.abs(value)
            total += amplitude * value
            norm += amplitude
            amplitude *= gain
        return total / norm


def surface_velocity(stream, points):
    """Divergence-free flow on the sphere from a stream function sampled on the same grid."""
    height, width = stream.shape
    cos_lat = np.maximum(np.sqrt(1.0 - points[..., 1] ** 2), 0.05)
    d_lon = (np.roll(stream, -1, axis=1) - np.roll(stream, 1, axis=1)) / (4.0 * np.pi / width)
    d_lat = -np.gradient(stream, np.pi / height, axis=0)
    east = np.stack([points[..., 2], np.zeros_like(cos_lat), -points[..., 0]], axis=-1) / cos_lat[..., None]
    north = np.cross(points, east)
    return east * -d_lat[..., None] + north * (d_lon / cos_lat)[..., None]


def backtrace(velocity, points, steps, distance):
    """Follow the flow backwards so that noise sampled at the result looks stirred."""
    traced = points.copy()
    for _ in range(steps):
        local = np.stack([sample_map(velocity[..., axis], traced) for axis in range(3)], axis=-1)
        traced -= local * (distance / steps)
        traced /= np.linalg.norm(traced, axis=-1, keepdims=True)
    return traced


def upsample_points(points, width):
    target = sphere_points(width)
    result = np.stack([sample_map(points[..., axis], target) for axis in range(3)], axis=-1)
    return result / np.linalg.norm(result, axis=-1, keepdims=True)


def add_vortices(stream, points, seed, count, lat_range_deg, radius_range, strength):
    rng = np.random.default_rng(seed)
    for _ in range(count):
        hemisphere = rng.choice([-1.0, 1.0])
        lat = hemisphere * np.radians(rng.uniform(*lat_range_deg))
        lon = rng.uniform(-np.pi, np.pi)
        center = np.array([np.cos(lat) * np.sin(lon), np.sin(lat), np.cos(lat) * np.cos(lon)])
        radius = rng.uniform(*radius_range)
        squared = np.sum((points - center) ** 2, axis=-1) / radius**2
        stream -= hemisphere * strength * radius * np.exp(-squared)


def save(name, pixels):
    image = Image.fromarray((np.clip(pixels, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))
    image.save(OUTPUT_DIR / f"{name}.jpg", quality=JPEG_QUALITY, optimize=True, subsampling=0 if name == "jupiter" else 2)
    print(name, image.size, (OUTPUT_DIR / f"{name}.jpg").stat().st_size // 1024, "KB", flush=True)


def load(source_dir, key, width, mode="RGB"):
    image = Image.open(source_dir / SOURCE_FILES[key])
    image.draft(mode, (width, width // 2))
    image = image.convert(mode).resize((width, width // 2), Image.LANCZOS)
    return np.asarray(image, dtype=np.float32) / 255.0


def color_ramp(value, stops):
    positions = [stop[0] for stop in stops]
    return np.stack([np.interp(value, positions, [stop[1][c] for stop in stops]) for c in range(3)], axis=-1)


def bake_photo_maps(source_dir):
    save("earth_day", load(source_dir, "earth_day", 4096))

    night = load(source_dir, "earth_night", 4096)
    # The source paints unlit land in dark blue; only the lights are kept.
    lights = np.maximum(night[..., 1] - 0.22, 0.0) / 0.78
    save("earth_night", lights**0.8)

    save("moon", load(source_dir, "moon", 4096))
    height = load(source_dir, "moon_height", 2048, "L")
    save("moon_height", (height - height.min()) / (height.max() - height.min()))

    mars = load(source_dir, "mars", 4096)
    luminance = mars @ np.array([0.45, 0.45, 0.10], dtype=np.float32)
    rust = color_ramp(luminance, [
        (0.10, (0.13, 0.075, 0.055)), (0.30, (0.40, 0.21, 0.13)), (0.48, (0.74, 0.42, 0.25)),
        (0.65, (0.90, 0.64, 0.44)), (0.85, (0.95, 0.91, 0.87)), (1.00, (1.0, 1.0, 1.0)),
    ])
    save("mars", rust * 0.85 + mars * 0.15)

    mercury = load(source_dir, "mercury", 4096, "L")
    # The mosaic has unlit gaps at the poles; fade them into the average tone.
    lat_deg = np.abs(np.linspace(90.0, -90.0, mercury.shape[0]))[:, None]
    polar_fade = smoothstep(78.0, 86.0, lat_deg)
    save("mercury", mercury * (1.0 - polar_fade) + np.median(mercury) * polar_fade)

    save("jupiter", load(source_dir, "jupiter", 3600))


def bake_earth_clouds():
    flow_grid = sphere_points(2048)
    flow_noise = GradientNoise(11)
    stream = 0.16 * flow_noise.fbm(flow_grid * 1.8, 2, 0.45)
    add_vortices(stream, flow_grid, 5, 17, (36.0, 62.0), (0.07, 0.16), 0.85)
    add_vortices(stream, flow_grid, 8, 5, (12.0, 22.0), (0.03, 0.05), 2.0)
    traced = upsample_points(backtrace(surface_velocity(stream, flow_grid), flow_grid, 32, 0.34), 4096)

    points = sphere_points(4096)
    lat_deg = np.degrees(np.arcsin(points[..., 1]))
    noise = GradientNoise(23)
    systems = noise.fbm(traced * np.array([2.3, 3.2, 2.3], dtype=np.float32), 5, 0.50)
    fronts = noise.fbm(traced * np.array([3.0, 6.5, 3.0], dtype=np.float32) + 40.0, 6, 0.58, ridged=True)
    grain = noise.fbm(points * 22.0 + 9.0, 6, 0.66)
    puffs = noise.fbm(points * 60.0 + 3.0, 4, 0.62)
    patches = noise.fbm(points * 3.1 + 71.0, 4)

    wavy_lat = lat_deg + 11.0 * noise.fbm(points * 1.7 + 5.0, 3)
    coverage = (
        0.20 * np.exp(-((wavy_lat - 6.0) / 7.0) ** 2)
        + 0.24 * np.exp(-((np.abs(wavy_lat) - 57.0) / 16.0) ** 2)
        - 0.16 * np.exp(-((np.abs(wavy_lat) - 22.0) / 11.0) ** 2)
    )
    body = 0.95 * systems + coverage + 0.24 * fronts
    thick = smoothstep(0.02, 0.85, body + 0.44 * grain)
    haze = 0.30 * smoothstep(-0.15, 0.55, body + 0.22 * grain)
    cumulus = 0.55 * smoothstep(0.10, 0.60, puffs + 0.4 * grain) * smoothstep(-0.05, 0.35, patches)
    save("earth_clouds", 1.0 - (1.0 - thick) * (1.0 - haze) * (1.0 - cumulus))


def bake_venus():
    grid = sphere_points(2048)
    noise = GradientNoise(31)
    lat = np.arcsin(grid[..., 1])
    stream = 0.10 * noise.fbm(grid * np.array([1.6, 3.0, 1.6], dtype=np.float32), 4)
    traced = backtrace(surface_velocity(stream, grid), grid, 20, 0.9)
    # Cloud tops race westward fastest at the equator, which bends features into the "Y" shape.
    lon = np.arctan2(traced[..., 0], traced[..., 2]) + 2.4 * np.abs(np.sin(lat)) ** 1.3
    bent = np.stack([np.cos(lat) * np.sin(lon), traced[..., 1], np.cos(lat) * np.cos(lon)], axis=-1)
    broad = noise.fbm(bent * np.array([1.3, 3.4, 1.3], dtype=np.float32), 6, 0.52)
    streaks = noise.fbm(bent * np.array([2.6, 15.0, 2.6], dtype=np.float32) + 9.0, 6, 0.55)
    value = 0.56 + 0.42 * broad + 0.17 * streaks + 0.14 * smoothstep(0.75, 1.15, np.abs(lat))
    save("venus", color_ramp(value, [
        (0.20, (0.60, 0.43, 0.25)), (0.45, (0.80, 0.63, 0.40)), (0.65, (0.92, 0.80, 0.58)), (0.90, (0.99, 0.94, 0.80)),
    ]))


def band_profile(seed, height, layers):
    """Sum of smoothed random steps, used as a latitude-only brightness profile in -1..1."""
    rng = np.random.default_rng(seed)
    profile = np.zeros(height)
    for sigma, weight in layers:
        layer = gaussian_filter1d(rng.normal(size=height), sigma * height / 1024.0, mode="nearest")
        profile += weight * layer / np.abs(layer).max()
    return profile / np.abs(profile).max()


def sample_bands(profile, latitude_rad):
    height = profile.size
    return np.interp((0.5 - latitude_rad / np.pi) * height, np.arange(height), profile)


def bake_banded_planets():
    grid = sphere_points(2048)
    noise = GradientNoise(47)
    lat = np.arcsin(grid[..., 1])
    stretched = np.array([1.0, 9.0, 1.0], dtype=np.float32)
    ripple = noise.fbm(grid * 5.0 * stretched, 5, 0.55)

    saturn_bands = sample_bands(band_profile(3, 4096, [(34, 1.0), (13, 0.55), (4, 0.22)]), lat + 0.004 * ripple)
    value = 0.60 + 0.21 * saturn_bands + 0.022 * ripple + 0.16 * np.cos(lat) ** 4 - 0.18 * smoothstep(1.1, 1.5, np.abs(lat))
    save("saturn", color_ramp(value, [
        (0.20, (0.50, 0.42, 0.32)), (0.45, (0.74, 0.62, 0.44)), (0.65, (0.88, 0.77, 0.57)), (0.95, (0.98, 0.92, 0.76)),
    ]))

    uranus_bands = sample_bands(band_profile(9, 2048, [(60, 1.0), (24, 0.4)]), lat)
    value = 0.50 + 0.13 * uranus_bands + 0.01 * ripple + 0.30 * smoothstep(0.55, 1.35, lat)
    save("uranus", color_ramp(value, [
        (0.20, (0.42, 0.68, 0.76)), (0.55, (0.58, 0.82, 0.87)), (0.90, (0.80, 0.94, 0.95)),
    ])[::2, ::2])

    stream = 0.03 * noise.fbm(grid * np.array([3.0, 8.0, 3.0], dtype=np.float32), 4)
    spot = np.array([np.cos(-0.36) * np.sin(0.5), np.sin(-0.36), np.cos(-0.36) * np.cos(0.5)])
    offset = (grid - spot) * np.array([1.0, 2.0, 1.0])
    spot_distance = np.sqrt(np.sum(offset**2, axis=-1)) / 0.24
    stream += 0.05 * np.exp(-(spot_distance**2))
    traced = backtrace(surface_velocity(stream, grid), grid, 24, 0.8)
    traced_lat = np.arcsin(np.clip(traced[..., 1], -1.0, 1.0))
    neptune_bands = sample_bands(band_profile(21, 2048, [(48, 1.0), (18, 0.5)]), traced_lat)
    streaks = noise.fbm(traced * np.array([1.6, 34.0, 1.6], dtype=np.float32) + 3.0, 6, 0.55)
    patches = noise.fbm(grid * 2.4 + 30.0, 3)
    value = 0.45 + 0.30 * neptune_bands + 0.07 * streaks - 0.30 * smoothstep(1.0, 0.45, spot_distance)
    cirrus = smoothstep(0.30, 0.95, streaks + 0.5 * patches)
    rim_cloud = np.exp(-(((spot_distance - 1.05) / 0.13) ** 2)) * smoothstep(-0.36, -0.50, lat) * smoothstep(-0.3, 0.3, streaks)
    base = color_ramp(value, [
        (0.05, (0.05, 0.12, 0.36)), (0.40, (0.14, 0.31, 0.72)), (0.70, (0.28, 0.50, 0.90)), (1.00, (0.60, 0.78, 0.98)),
    ])
    white = np.clip(0.75 * cirrus + 0.8 * rim_cloud, 0.0, 1.0)[..., None]
    save("neptune", base * (1.0 - white) + np.array([0.90, 0.95, 1.0]) * white)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    bake_photo_maps(Path(sys.argv[1]))
    bake_earth_clouds()
    bake_venus()
    bake_banded_planets()


if __name__ == "__main__":
    main()
