extends RefCounted
## Battle lighting in one table. Colors are linearized by Godot from HTML notation.
const PRESETS := {
	"temple": {"mood":"warm stone, cool recesses","sun":"f4d4aa","sun_angle":Vector3(-38,-55,0),"sun_power":1.24,"fill":"7e9bb0","fill_power":0.25,"ambient":"7d8999","ambient_power":0.53,"fog":"735f69","fog_density":0.004,"height":0.014,"exposure":0.85,"glow":0.30},
	"snow": {"mood":"cold overcast blue-white","sun":"d4e6f4","sun_angle":Vector3(-43,39,0),"sun_power":0.96,"fill":"799bb8","fill_power":0.27,"ambient":"819bb5","ambient_power":0.60,"fog":"8faec3","fog_density":0.0035,"height":0.011,"exposure":0.81,"glow":0.23},
	"jungle": {"mood":"humid green haze","sun":"e3d8a2","sun_angle":Vector3(-49,-28,0),"sun_power":1.05,"ambient":"5d8067","ambient_power":0.56,"fog":"466e56","fog_density":0.009,"height":0.035,"exposure":0.94,"glow":0.30},
	"city": {"mood":"sodium night","sun":"ffa966","sun_angle":Vector3(-19,75,0),"sun_power":0.88,"ambient":"435877","ambient_power":0.50,"fog":"343f5b","fog_density":0.010,"height":0.026,"exposure":0.92,"glow":0.40},
	"dock": {"mood":"lit work deck at blue hour","sun":"ffcf9d","sun_angle":Vector3(-32,-68,0),"sun_power":1.30,"fill":"87abc0","fill_power":0.42,"ambient":"7898aa","ambient_power":0.68,"fog":"52697b","fog_density":0.005,"height":0.014,"exposure":1.03,"glow":0.32},
	"caves": {"mood":"cool subterranean glow","sun":"9ac5df","sun_angle":Vector3(-57,22,0),"sun_power":0.98,"ambient":"566d86","ambient_power":0.58,"fog":"425469","fog_density":0.007,"height":0.018,"exposure":0.94,"glow":0.34},
	"ruins": {"mood":"violet twilight","sun":"e5bca3","sun_angle":Vector3(-31,-73,0),"sun_power":1.10,"ambient":"77708e","ambient_power":0.55,"fog":"5e5977","fog_density":0.006,"height":0.022,"exposure":0.88,"glow":0.32},
	"plains": {"mood":"warm late-day grassland","sun":"ffd4a0","sun_angle":Vector3(-32,-48,0),"sun_power":1.22,"fill":"839caf","fill_power":0.24,"ambient":"8b998b","ambient_power":0.55,"fog":"a58d77","fog_density":0.003,"height":0.010,"exposure":0.90,"glow":0.24},
}

static func get_preset(theme: String) -> Dictionary:
	return PRESETS.get(theme,PRESETS.temple)

static func low_grade(theme: String) -> Dictionary:
	# Compatibility uses inexpensive distance/height fog and a distinct ambient value.
	var preset := get_preset(theme)
	return {"fog": Color(preset.fog), "density": minf(float(preset.fog_density) * 0.62, 0.006),
		"height": minf(float(preset.height) * 0.24, 0.008),
		"ambient": Color(preset.ambient).darkened(0.04 if theme in ["temple", "dock"] else 0.07 if theme in ["plains", "snow"] else 0.12),
		"contrast": 1.10 if theme == "temple" else 1.08 if theme == "dock" else 1.14 if theme == "snow" else 1.12 if theme in ["ruins", "city", "plains"] else 1.08,
		"saturation": 0.94 if theme in ["temple", "dock"] else 0.91 if theme in ["plains", "snow"] else 0.88 if theme in ["ruins", "city"] else 0.94}

static func motes(theme: String) -> Dictionary:
	if theme in ["city", "dock", "temple", "ruins", "caves"]:
		return {"color": Color("dba76b") if theme != "caves" else Color("92c9e6"), "rise": 0.22}
	if theme == "snow": return {"color": Color("dceeff"), "rise": -0.10}
	return {"color": Color("c4d3a0"), "rise": 0.04}
