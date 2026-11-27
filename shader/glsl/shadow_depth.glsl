// Depth-only pass for directional shadows.
// NOTE: must be generated with `sokol-shdc -m shadow` so all generated symbols
// are prefixed (shadow_vs_source_glsl430, ...) and can share a C translation
// unit with pbr.h in a future combined shadowed-PBR module. Plain
// `v shader` has no --module flag, so this header is produced by
// tools/gen_shader.v. Program name `depth` keeps the exported desc name
// `shadow_depth_shader_desc` (module "shadow" + program "depth").
@vs vs
layout(location=0) in vec3 pos;

uniform shadow_params {
    mat4 light_mvp;
};

void main() {
    gl_Position = light_mvp * vec4(pos, 1.0);
}
@end

@fs fs
void main() {
    // depth-only; nothing to output
}
@end

@program depth vs fs