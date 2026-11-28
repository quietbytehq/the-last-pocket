shader_type canvas_item;
render_mode unshaded;
uniform sampler2D background_mask : filter_linear, repeat_disable;
uniform vec4 atlas_region;
void fragment() {
 vec2 uv=clamp((UV-atlas_region.xy)/atlas_region.zw,vec2(0.0),vec2(1.0));
 vec4 art=texture(TEXTURE,UV);
 float matte=smoothstep(0.12,0.88,texture(background_mask,uv).r);
 vec2 pixel=1.0/vec2(textureSize(background_mask,0));
 float neighbour=min(min(texture(background_mask,uv+vec2(pixel.x,0.0)).r,texture(background_mask,uv-vec2(pixel.x,0.0)).r),min(texture(background_mask,uv+vec2(0.0,pixel.y)).r,texture(background_mask,uv-vec2(0.0,pixel.y)).r));
 float neutral=1.0-smoothstep(0.06,0.14,max(art.r,max(art.g,art.b))-min(art.r,min(art.g,art.b)));
 float fringe=neutral*smoothstep(0.5,0.8,max(art.r,max(art.g,art.b)))*(1.0-neighbour);
 art.rgb=mix(art.rgb,art.rgb*0.28,fringe);
 float edge=smoothstep(0.0,0.055,uv.x)*smoothstep(0.0,0.055,1.0-uv.x);
 edge*=smoothstep(0.0,0.018,uv.y)*smoothstep(0.0,0.13,1.0-uv.y);
 COLOR=vec4(art.rgb,art.a*matte*edge);
}
