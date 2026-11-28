@vs vs
layout(location=0) in vec3 pos;

layout(binding=0) uniform vs_params {
    mat4 light_mvp;
};

void main() {
    gl_Position = light_mvp * vec4(pos, 1.0);
}
@end

@fs fs
// gl_FragCoord.z is in [0,1] on every backend after sokol-shdc's clipspace
// fixups; storing it in a color target makes the shadow map a normal
// filterable texture (depth textures require comparison samplers).
out vec4 frag_color;

void main() {
    frag_color = vec4(gl_FragCoord.z, 0.0, 0.0, 1.0);
}
@end

@program depth vs fs
