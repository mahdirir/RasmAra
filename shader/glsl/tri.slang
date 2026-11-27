// Simple triangle in Slang (target SPIR-V)
struct VertexOut {
    float4 pos : SV_Position;
    float3 color : COLOR;
}

VertexOut vs_main(float2 pos : POSITION) {
    VertexOut o;
    o.pos = float4(pos, 0.0, 1.0);
    o.color = float3(1.0, 0.0, 0.0);
    return o;
}

float4 fs_main(VertexOut i) : SV_Target {
    return float4(i.color, 1.0);
}