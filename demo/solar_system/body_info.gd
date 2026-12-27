extends RefCounted
## Builds the text of the information panel for a selected body.

const Catalog := preload("res://demo/solar_system/body_catalog.gd")
const Ephemeris := preload("res://demo/solar_system/solar_ephemeris.gd")


static func describe(body: int, ephemeris: Ephemeris, observer_lat_deg: float, observer_lon_deg: float) -> String:
	var text: String = "[font_size=20][color=#%s]%s[/color][/font_size]\n\n" % [
		Catalog.COLORS[body].to_html(false), Catalog.NAMES[body]]
	var earth: Vector3 = ephemeris.helio_j2000_au[Catalog.Body.EARTH]
	match body:
		Catalog.Body.SUN:
			text += _row("Type", "G2V main sequence")
			text += _row("Distance from Earth", "%.4f AU" % earth.length())
		Catalog.Body.MOON:
			text += _moon_rows(ephemeris)
			text += _row("Period", "27.3 days")
		Catalog.Body.EARTH:
			text += _planet_rows(body, ephemeris)
			text += _heading("Moon") + _moon_rows(ephemeris)
		_:
			text += _planet_rows(body, ephemeris)
			text += _row("Distance from Earth", "%.4f AU" % (ephemeris.helio_j2000_au[body] - earth).length())
			text += _observer_rows(body, ephemeris, observer_lat_deg, observer_lon_deg)
	return text


static func _planet_rows(body: int, ephemeris: Ephemeris) -> String:
	return (
		_row("Distance from Sun", "%.4f AU" % ephemeris.helio_j2000_au[body].length())
		+ _row("Period", "%.1f days" % Catalog.PERIODS_DAYS[body]))


static func _moon_rows(ephemeris: Ephemeris) -> String:
	var geo: AstroMoon.GeoMoonResult = ephemeris.moon_geo
	var libration: AstroMoon.LibrationResult = AstroMoon.libration(ephemeris.time, geo.ecliptic, geo.tobl)
	var phase_deg: float = AstroEngine.moon_phase(ephemeris.sun_geo_j2000_au, geo.j2000, ephemeris.time)
	return (
		_row("Phase", "%s (%.0f°)" % [CelestialState.phase_name(phase_deg), phase_deg])
		+ _row("Illuminated", "%.0f%%" % (CelestialState.phase_to_illumination(phase_deg) * 100.0))
		+ _row("Distance", "%.0f km" % libration.dist_km)
		+ _row("Diameter", "%.4f°" % libration.diam_deg))


static func _observer_rows(body: int, ephemeris: Ephemeris, lat_deg: float, lon_deg: float) -> String:
	var time: AstroTime.Moment = ephemeris.time
	var geo: Vector3 = AstroPlanets.geo_position(body as AstroPlanets.Planet, time)
	var observer: Vector3 = AstroCoords.geo_pos(time, lat_deg, lon_deg, 0.0)
	var equatorial: AstroCoords.RaDec = AstroCoords.vector2radec(AstroCoords.j2000_to_ofdate(geo - observer, time))
	var horizon: AstroCoords.HorizonCoord = AstroCoords.horizon(time, lat_deg, lon_deg, equatorial.ra, equatorial.dec)
	return (
		_heading("Seen from %.1f°N, %.1f°E" % [lat_deg, lon_deg])
		+ _row("Azimuth", "%.1f°" % horizon.azimuth)
		+ _row("Altitude", "%.1f°" % horizon.altitude)
		+ _row("Above horizon", "Yes" if horizon.altitude > 0.0 else "No"))


static func _heading(title: String) -> String:
	return "\n[color=#8fb4e8]%s[/color]\n" % title


static func _row(title: String, value: String) -> String:
	return "[color=#8a93a8]%s[/color]  %s\n" % [title, value]
