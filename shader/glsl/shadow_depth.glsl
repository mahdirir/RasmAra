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

@program shadow_depth vs fs