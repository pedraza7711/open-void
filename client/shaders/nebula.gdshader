shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;

uniform vec4 cloud_color : source_color = vec4(0.1, 0.3, 0.6, 0.08);
uniform vec4 emission_color : source_color = vec4(0.05, 0.2, 0.5, 0.4);
uniform float noise_scale = 1.2;
uniform float density = 0.4;
uniform float time_speed = 0.008;

float hash(vec3 p) {
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i + vec3(0,0,0)), hash(i + vec3(1,0,0)), f.x),
                   mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
                   mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
    float v = 0.0;
    float a = 0.5;
    vec3 shift = vec3(100.0);
    for (int i = 0; i < 4; ++i) {
        v += a * noise(p);
        p = p * 2.0 + shift;
        a *= 0.5;
    }
    return v;
}

void fragment() {
    vec3 pos = VERTEX * noise_scale + vec3(TIME * time_speed);
    float n = fbm(pos);
    
    // Suavizado extremo de bordes exteriores (Rim Fade)
    float rim = 1.0 - abs(dot(NORMAL, VIEW));
    rim = pow(clamp(rim, 0.0, 1.0), 2.5);
    
    float alpha = smoothstep(0.3, 0.8, n) * rim * cloud_color.a * density;
    
    ALBEDO = mix(cloud_color.rgb, emission_color.rgb, n);
    EMISSION = emission_color.rgb * (n * 0.4 + 0.1) * alpha;
    ALPHA = clamp(alpha, 0.0, 0.12); // Transparencia casi imperceptible
}
