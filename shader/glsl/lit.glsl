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

uniform fs_params {
    vec3 light_dir;
    vec3 light_color;
    vec3 camera_pos;
    vec4 albedo;
};

out vec4 frag_color;

void main() {
    vec3 n = normalize(world_normal);
    vec3 l = normalize(-light_dir);
    float ndl = max(dot(n, l), 0.0);
    float ambient = 0.2;
    vec3 base = albedo.rgb;
    vec3 diffuse = base * light_color * ndl;
    vec3 amb = base * ambient;
    // simple specular
    vec3 view_dir = normalize(camera_pos - world_pos);
    vec3 reflect_dir = reflect(-l, n);
    float spec = pow(max(dot(view_dir, reflect_dir), 0.0), 32.0);
    vec3 specular = light_color * spec * 0.3;
    frag_color = vec4(amb + diffuse + specular, albedo.a);
}
@end

@program lit vs fs