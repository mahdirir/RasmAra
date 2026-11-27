@vs vs
layout(location=0) in vec3 pos;
layout(location=1) in vec3 normal;
layout(location=2) in vec2 uv;

uniform vs_params {
    mat4 mvp;
    mat4 model;
};

out vec3 world_pos;
out vec3 world_normal;
out vec2 v_uv;

void main() {
    vec4 wp = model * vec4(pos, 1.0);
    world_pos = wp.xyz;
    world_normal = mat3(model) * normal;
    v_uv = uv;
    gl_Position = mvp * vec4(pos, 1.0);
}
@end

@fs fs
in vec3 world_pos;
in vec3 world_normal;
in vec2 v_uv;

#define MAX_LIGHTS 4

uniform fs_params {
    vec3 camera_pos;
    vec4 base_color;
    vec4 material;     // metallic, roughness, ao, unused
    vec3 ambient;
    vec3 emissive;
    int num_lights;
    vec4 light_dir[MAX_LIGHTS];    // xyz = direction (light travels), w unused
    vec4 light_color[MAX_LIGHTS];  // rgb = color, w = intensity
};

uniform texture2D albedo_tex;
uniform sampler albedo_smp;
uniform texture2D normal_tex;
uniform sampler normal_smp;
uniform texture2D rough_tex;
uniform sampler rough_smp;
uniform texture2D metal_tex;
uniform sampler metal_smp;

out vec4 frag_color;

const float PI = 3.14159265359;

float distribution_ggx(vec3 n, vec3 h, float roughness) {
    float a = roughness * roughness;
    float a2 = a * a;
    float ndh = max(dot(n, h), 0.0);
    float denom = ndh * ndh * (a2 - 1.0) + 1.0;
    return a2 / (PI * denom * denom);
}

float geometry_schlick(float ndv, float roughness) {
    float r = roughness + 1.0;
    float k = (r * r) / 8.0;
    return ndv / (ndv * (1.0 - k) + k);
}

float geometry_smith(vec3 n, vec3 v, vec3 l, float roughness) {
    return geometry_schlick(max(dot(n, v), 0.0), roughness) *
           geometry_schlick(max(dot(n, l), 0.0), roughness);
}

vec3 fresnel_schlick(float cos_theta, vec3 f0) {
    return f0 + (1.0 - f0) * pow(1.0 - cos_theta, 5.0);
}

void main() {
    vec3 n = normalize(world_normal);
    vec3 v = normalize(camera_pos - world_pos);

    vec3 albedo = base_color.rgb * texture(sampler2D(albedo_tex, albedo_smp), v_uv).rgb;
    float metallic = material.x * texture(sampler2D(metal_tex, metal_smp), v_uv).r;
    float roughness = clamp(material.y * texture(sampler2D(rough_tex, rough_smp), v_uv).r, 0.04, 1.0);
    float ao = material.z;

    // cheap detail-normal perturbation (flat default normal map leaves n unchanged)
    vec3 nmap = texture(sampler2D(normal_tex, normal_smp), v_uv).xyz * 2.0 - 1.0;
    n = normalize(n + vec3(nmap.x, nmap.y, 0.0));

    vec3 f0 = vec3(0.04);
    f0 = mix(f0, albedo, metallic);
    float ndv = max(dot(n, v), 0.0);

    vec3 Lo = vec3(0.0);
    int count = num_lights;
    if (count > MAX_LIGHTS) count = MAX_LIGHTS;
    for (int i = 0; i < count; i++) {
        vec3 l = normalize(-light_dir[i].xyz);
        vec3 h = normalize(v + l);
        float ndl = max(dot(n, l), 0.0);

        float ndf = distribution_ggx(n, h, roughness);
        float g   = geometry_smith(n, v, l, roughness);
        vec3  f   = fresnel_schlick(max(dot(h, v), 0.0), f0);

        vec3 numerator = ndf * g * f;
        float denominator = 4.0 * ndv * ndl + 0.0001;
        vec3 specular = numerator / denominator;

        vec3 kS = f;
        vec3 kD = vec3(1.0) - kS;
        kD *= 1.0 - metallic;

        vec3 radiance = light_color[i].rgb * light_color[i].w;
        Lo += (kD * albedo / PI + specular) * radiance * ndl;
    }

    vec3 ambient = ambient * albedo * ao;
    vec3 color = ambient + Lo + emissive;
    color = color / (color + vec3(1.0));
    color = pow(color, vec3(1.0 / 2.2));
    frag_color = vec4(color, base_color.a);
}
@end

@program pbr vs fs