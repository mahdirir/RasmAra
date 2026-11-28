@vs vs
out vec2 v_uv;

void main() {
    // fullscreen triangle without a vertex buffer
    vec2 pos[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
    v_uv = pos[gl_VertexIndex] * 0.5 + 0.5;
    gl_Position = vec4(pos[gl_VertexIndex], 0.0, 1.0);
}
@end

@fs fs
in vec2 v_uv;

#define MAX_LIGHTS 4

uniform lfs_params {
    vec3 camera_pos;
    vec3 ambient;
    int num_lights;
    vec4 light_dir[MAX_LIGHTS];    // xyz = direction the light travels, w unused
    vec4 light_color[MAX_LIGHTS];  // rgb = color, w = intensity
};

uniform texture2D albedo_tex;
uniform sampler albedo_smp;
uniform texture2D normal_tex;
uniform sampler normal_smp;
uniform texture2D world_tex;
uniform sampler world_smp;
// slots 3/4: prefiltered environment cubemaps (diffuse irradiance + roughness mips)
uniform textureCube irradiance_tex;
uniform sampler irradiance_smp;
uniform textureCube prefiltered_tex;
uniform sampler prefiltered_smp;

layout(location=0) out vec4 frag_color;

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

// Sample the prefiltered cubemaps generated on the CPU by render/ibl.v.
const float IBL_MAX_MIP = 4.0;

vec3 env_irradiance(vec3 dir) {
    return texture(samplerCube(irradiance_tex, irradiance_smp), dir).rgb;
}

vec3 env_prefiltered(vec3 dir, float roughness) {
    return textureLod(samplerCube(prefiltered_tex, prefiltered_smp), dir, roughness * IBL_MAX_MIP).rgb;
}

void main() {
    vec4 alb = texture(sampler2D(albedo_tex, albedo_smp), v_uv);
    vec4 nrm = texture(sampler2D(normal_tex, normal_smp), v_uv);
    vec4 wpos = texture(sampler2D(world_tex, world_smp), v_uv);

    // background (nothing rendered into the g-buffer) is not shaded
    if (nrm.w < 0.0 || length(nrm.xyz) < 0.001) {
        frag_color = vec4(alb.rgb, 1.0);
        return;
    }

    vec3 n = normalize(nrm.xyz);
    float metallic = nrm.w;
    float roughness = clamp(wpos.w, 0.04, 1.0);
    float ao = alb.a;
    vec3 albedo = alb.rgb;
    vec3 world_pos = wpos.xyz;
    vec3 v = normalize(camera_pos - world_pos);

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

    // IBL: convolved irradiance cubemap for diffuse, prefiltered specular
    // cubemap selected by roughness, Fresnel-weighted.
    vec3 diffuse_env = env_irradiance(n);
    vec3 reflected = reflect(-v, n);
    vec3 f_ibl = fresnel_schlick(ndv, f0);
    vec3 kd_ibl = (vec3(1.0) - f_ibl) * (1.0 - metallic);
    vec3 specular_ibl = env_prefiltered(reflected, roughness) * f_ibl;
    vec3 color = ambient * albedo * ao
               + kd_ibl * diffuse_env * albedo * ao
               + specular_ibl * ao
               + Lo;
    color = color / (color + vec3(1.0));
    color = pow(color, vec3(1.0 / 2.2));
    frag_color = vec4(color, 1.0);
}
@end

@program deferred_light vs fs
