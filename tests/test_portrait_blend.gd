extends SceneTree
const Blend=preload("res://scripts/portrait_blend.gd")
var checks=0
var failures=0
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func _initialize():call_deferred("run")
func run():
 var art=Image.create(128,160,false,Image.FORMAT_RGBA8)
 art.fill(Color(0.75,0.75,0.75))
 for y in range(0,160,8):
  for x in range(0,128,8):
   if (x/8+y/8)%2==0:art.fill_rect(Rect2i(x,y,8,8),Color.WHITE)
 # White hair and clothing surrounded by printed ink, with a tiny contour gap.
 art.fill_rect(Rect2i(35,14,58,62),Color("080808"))
 art.fill_rect(Rect2i(38,17,52,56),Color.WHITE)
 art.fill_rect(Rect2i(62,14,2,3),Color.WHITE)
 art.fill_rect(Rect2i(25,76,78,84),Color("080808"))
 art.fill_rect(Rect2i(28,79,72,81),Color("f4e1b3"))
 art.fill_rect(Rect2i(115,20,2,110),Color("eeae38"))
 var texture=ImageTexture.create_from_image(art)
 var portrait=AtlasTexture.new();portrait.atlas=texture;portrait.region=Rect2(0,0,128,160)
 var blend=Blend.new();var material=blend.material_for(portrait)
 var mask=material.get_shader_parameter("background_mask").get_image()
 check(mask.get_pixel(4,4).r<0.1 and mask.get_pixel(120,150).r<0.1,"Connected checker backgrounds clear")
 check(mask.get_pixel(64,40).r>0.9,"White hair survives a small ink-contour gap")
 check(mask.get_pixel(64,100).r>0.9,"Light clothing remains opaque")
 check(mask.get_pixel(115,70).r>0.9,"Thin isolated pool cue remains visible")
 check(blend.material_for(portrait)==material,"Revisited portraits reuse the presentation mask")
 check(texture.get_image().get_data()==art.get_data(),"Original artwork pixels remain unchanged")
 check(blend.bank!=null and blend.bank.masks.size()==144,"All 144 expression masks ship in the resource bank")
 var overlay=load("res://scripts/overlay.gd").new()
 var rival=load("res://scripts/campaign.gd").new().roster[0]
 var real_portrait=overlay._portrait(rival)
 var real_material=blend.material_for(real_portrait)
 check(real_material.get_shader_parameter("background_mask")==blend.bank.masks[Blend.key_for(real_portrait)],"Real card uses a prepared mask without per-frame processing")
 overlay.free()
 print("PORTRAIT BLEND: ",checks," checks, ",failures," failures")
 quit(0 if failures==0 else 1)
