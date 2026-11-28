@vs vs
layout(location=0) in vec3 pos;
layout(location=1) in vec3 normal;
layout(location=2) in vec2 uv;

uniform gvs_params {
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

uniform gfs_params {
    vec4 base_color;    // rgb albedo, a opacity
    vec4 material;      // x metallic, y roughness, z ao, w emissive-in-albedo flag
};

layout(location=0) out vec4 g_albedo;   // rgb albedo, a ao
layout(location=1) out vec4 g_normal;   // rgb world normal, a metallic
layout(location=2) out vec4 g_world;    // rgb world position, a roughness

void main() {
    g_albedo = vec4(base_color.rgb, material.z);
    g_normal = vec4(normalize(world_normal), material.x);
    g_world  = vec4(world_pos, clamp(material.y, 0.04, 1.0));
}
@end

@program gbuffer vs fs
