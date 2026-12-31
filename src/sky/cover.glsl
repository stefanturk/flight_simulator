#[compute]
#version 450
// Clears the picture's alpha wherever nothing solid was drawn, just before the see-through things are drawn.
// Afterwards alpha there says how much smoke, spray or glow covers the sky, so air.glsl can paint the sky behind it.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D depth_tex;
layout(set = 0, binding = 1, rgba16f) uniform restrict image2D color;
layout(push_constant) uniform Far { float depth; float a; float b; float c; } far; // depth where the air ends: planets in the sky lie beyond
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, imageSize(color)))) return;
	if (texelFetch(depth_tex, px, 0).r > far.depth) return;
	imageStore(color, px, vec4(imageLoad(color, px).rgb, 0.0));
}
