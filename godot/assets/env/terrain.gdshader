shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base_color : source_color = vec4(0.35,0.3,0.23,1.0);
uniform vec4 secondary_color : source_color = vec4(0.19,0.25,0.12,1.0);
// 0 stone, 1 deck, 2 earth/grass, 3 snow, 4 sand, 5 cave
uniform int biome = 0;
uniform vec2 hover_tile = vec2(-100.0);
uniform float grid_strength = 0.0;
uniform float detail_quality = 0.0;
uniform float map_seed = 0.0;
uniform int atlas_quadrant = 0;
uniform sampler2D atlas_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_roughness : filter_linear_mipmap, repeat_disable;
varying vec3 world_pos;
varying vec3 world_normal;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void vertex() {
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec2 p=world_pos.xz;
	bool legacy=false;
	float broad=legacy?noise(p*0.22):noise(p*0.14+vec2(map_seed*0.013));
	float mid=noise(p*0.72+vec2(map_seed*0.027));
	float grain=noise(p*(legacy?32.0:22.0));
	float detail=legacy?noise(p*4.0)*0.23+grain*0.08:noise(p*5.0)*0.20+grain*0.09;
	vec2 quad=vec2(float(atlas_quadrant%2),float(atlas_quadrant/2));
	vec2 uv=(quad+clamp(fract(p*0.32+map_seed*0.0001),vec2(0.012),vec2(0.988)))*0.5;
	vec3 tex=texture(atlas_albedo,uv).rgb;
	float rough_tex=texture(atlas_roughness,uv).r;
	float mark_rough=texture(atlas_albedo,uv).a;
	float tile=noise(p*0.31+vec2(map_seed*0.017,map_seed*0.031));
	float wear=noise(p*0.78+vec2(map_seed*0.011,map_seed*0.023));
	vec3 col=base_color.rgb*(legacy?(0.72+broad*0.18+detail*0.55+tile*0.06):(0.68+broad*0.32+mid*0.10+detail*0.42+tile*0.04));
	col=mix(col,col*tex*(legacy?2.0:1.5),legacy?0.27:0.30);
	col*=mix(0.88,1.06,smoothstep(0.12,0.84,wear));
	float rough=legacy?clamp(0.61+rough_tex*0.33+grain*0.07,0.55,0.98):clamp(0.51+rough_tex*0.16+mark_rough*0.21+grain*0.07,0.55,0.98);
	float metal=0.015;
	// World-aligned joints cross neighboring meshes without a tile material.
	vec2 joint=abs(fract(p+0.5)-0.5);
	float seam=smoothstep(0.458,0.494,max(joint.x,joint.y));
	seam*=0.60+0.40*noise(floor(p+0.5)*2.7+vec2(map_seed*0.01));
	float edge_wear=smoothstep(0.405,0.474,max(joint.x,joint.y))*(1.0-seam);
	if(biome==0) {
		float vein=sin(p.x*7.0+p.y*3.0+noise(p)*8.0)*0.025;
		float crack=smoothstep(0.76,0.88,noise(p*1.37+vec2(4.0,7.0)));
		col*=1.0+vein-crack*0.11-seam*0.11+edge_wear*0.07;
		// Raised terraces and stair treads keep a cooler, worn stone face.
		col=mix(col,col*vec3(0.84,0.91,0.97),smoothstep(0.18,1.0,world_pos.y)*0.18);
		if(detail_quality>0.5) {
			float chips=noise(p*11.0+vec2(3.7,8.1));
			col*=0.94+chips*0.10;
			rough=clamp(0.56+rough_tex*0.30+chips*0.08,0.55,0.95);
		}
	} else if(biome==1) {
		float tread=step(0.85,sin((p.x+p.y)*55.0))*step(0.6,sin((p.x-p.y)*32.0));
		float scorch=smoothstep(0.70,0.86,noise(p*0.55+vec2(map_seed*0.01)));
		col*=1.0+tread*0.06-scorch*0.15-seam*0.14+edge_wear*0.08;
		rough=0.29+rough_tex*0.19+mark_rough*0.21; metal=0.55;
		float puddle=smoothstep(0.77,0.89,wear)*step(0.65,tile);
		col=mix(col,col*vec3(0.64,0.82,0.91),puddle*0.58);
		rough=mix(rough,0.20,puddle*0.72);
		if(detail_quality>0.5) rough+=noise(p*16.0)*0.08;
	} else if(biome==2) {
		// Broad grass fields, close tufts, and two meandering dirt tracks share one atlas/material.
		float meadow=noise(p*0.13+vec2(map_seed*0.013,2.7));
		float tufts=noise(p*2.9+vec2(1.3,map_seed*0.023));
		float dry=smoothstep(0.61,0.81,noise(p*0.39+vec2(8.1,2.5)));
		float cross_a=abs(sin((p.x+sin(p.y*0.16+map_seed*0.003)*1.8)*0.16));
		float cross_b=abs(sin((p.y+sin(p.x*0.18+map_seed*0.002)*1.5)*0.20));
		float trail=max(1.0-smoothstep(0.12,0.31,cross_a),1.0-smoothstep(0.10,0.27,cross_b));
		vec3 grass=base_color.rgb*(0.55+meadow*0.43+tufts*0.17+grain*0.08);
		grass=mix(grass,grass*tex*1.32,0.42);
		grass=mix(grass,secondary_color.rgb*1.12,dry*0.32);
		vec3 earth=mix(base_color.rgb,secondary_color.rgb,0.78)*vec3(1.13,1.01,0.82);
		earth*=0.71+mid*0.24+grain*0.11;
		col=mix(grass,earth,clamp(trail*0.88+dry*0.29,0.0,0.92));
		rough=clamp(0.71+rough_tex*0.14+tufts*0.11,0.68,0.98);
	} else if(biome==3) {
		// Blue shadowed hollows, packed wind tracks, and rare exposed blue-gray rock.
		float drift=noise(p*0.16+vec2(map_seed*0.011,3.8));
		float crust=noise(p*1.8+vec2(4.2,map_seed*0.021));
		float hollow=smoothstep(0.45,0.78,1.0-drift);
		float track_axis=abs(sin((p.x+sin(p.y*0.22+map_seed*0.003)*0.9)*0.23));
		float track=1.0-smoothstep(0.12,0.34,track_axis);
		float exposed=smoothstep(0.70,0.86,noise(p*0.32+vec2(7.1,map_seed*0.017)))*smoothstep(0.40,0.70,mid);
		vec3 snow=mix(secondary_color.rgb,base_color.rgb,0.73+drift*0.20);
		snow*=0.82+crust*0.10+grain*0.05;
		snow=mix(snow,snow*tex*1.28,0.31);
		snow*=0.82*(1.0-hollow*0.23);
		vec3 packed=mix(snow,secondary_color.rgb*1.18,0.58);
		col=mix(snow,packed,track*0.82);
		col=mix(col,secondary_color.rgb*vec3(0.56,0.65,0.71),exposed*0.58);
		rough=clamp(0.76+rough_tex*0.15+crust*0.07-exposed*0.13,0.58,0.98);
	} else if(biome==4) {
		col*=0.88+wear*0.22+sin(p.y*18.0+noise(p)*5.0)*0.035;
	} else {
		col=mix(col,secondary_color.rgb,noise(p*1.9)*0.23);
		col*=0.82+wear*0.24+abs(sin(p.x*3.0+p.y*2.0+noise(p)*6.0))*0.12;
	}
	if(world_normal.y<0.65) {
		// Vertical step risers sit below the tread even with Low shadows disabled.
		col*=mix(0.70,1.0,clamp(world_normal.y+0.35,0.0,1.0));
		rough=clamp(rough+0.12,0.0,1.0);
	}
	// Tactical grid is local to the hovered destination; never a permanent checkerboard.
	vec2 edge=abs(fract(p+0.5)-0.5);
	float line=smoothstep(0.43,0.50,max(edge.x,edge.y));
	float grid=line*(1.0-smoothstep(1.0,4.5,distance(p,hover_tile)))*grid_strength*step(0.7,world_normal.y);
	ALBEDO=mix(col,vec3(0.28,0.62,0.68),grid*0.22);
	EMISSION=vec3(0.15,0.45,0.53)*grid*0.08;
	ROUGHNESS=rough; METALLIC=metal;
	float micro=detail_quality>0.5?noise(p*25.0):grain;
	NORMAL_MAP=vec3(0.5+(grain-0.5)*0.08,0.5+(micro-0.5)*0.08,1.0);
	NORMAL_MAP_DEPTH=detail_quality>0.5?0.42:0.3;
}
