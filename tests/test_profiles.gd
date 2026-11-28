extends SceneTree
const Profile=preload("res://scripts/player_profile.gd")
var checks=0
var failures=0
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func _initialize():call_deferred("run")
func run():
 for name in ["ACE","PLAYER TWO","RÉMI","PLAYER-1._"]:check(Profile.valid_name(name),"Valid nickname")
 for name in [""," "," A","A ","A\nB","A\tB","A".repeat(19),"A"+String.chr(0x202e)+"B"]:check(not Profile.valid_name(name),"Invalid nickname")
 var p=Profile.new();p.nickname="ACE";p.avatar_id=7
 check(p.save_profile(),"Save built-in profile")
 var loaded=Profile.new();check(loaded.load_profile() and loaded.nickname=="ACE" and loaded.avatar_id==7,"Profile persists")
 for id in range(Profile.AVATARS):
  p.avatar_id=id;var texture=p.texture()
  check(texture!=null and texture.get_width()==texture.get_height(),"Square original avatar %d" % id)
 var image=Image.create(400,200,false,Image.FORMAT_RGB8);image.fill(Color.CORAL)
 var path="user://original.png";image.save_png(path);var digest=FileAccess.get_sha256(path)
 check(p.import_picture(path) and p.custom,"Custom PNG loads")
 check(FileAccess.get_sha256(path)==digest,"Original photo unchanged")
 check(Profile.dimensions(p.picture)==Vector2i(256,256) and p.picture.size()<=65536,"Custom image cropped and bounded")
 check(p.save_profile() and loaded.load_profile() and loaded.custom and loaded.picture==p.picture,"Custom profile persists")
 check(Profile.valid_wire(p.wire_data()),"Self-contained profile exchanges")
 var broken=p.wire_data();broken.picture=PackedByteArray([1,2,3]);check(not Profile.valid_wire(broken),"Malformed image rejected")
 broken=p.wire_data();broken.avatar=Profile.AVATARS;check(not Profile.valid_wire(broken),"Invalid avatar rejected")
 broken=p.wire_data();broken.path="private";check(not Profile.valid_wire(broken),"Unexpected profile keys rejected")
 var file=FileAccess.open("user://invalid.png",FileAccess.WRITE);file.store_string("not an image");file.close()
 check(not p.import_picture("user://invalid.png"),"Invalid custom file rejected")
 var bomb=PackedByteArray([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,127,255,255,255,127,255,255,255])
 check(Profile.decode(bomb)==null,"Oversized image rejected before decode")
 p.avatar_id=2;p.custom=false;check(p.save_profile() and loaded.load_profile() and not loaded.custom and not loaded.picture.is_empty(),"Built-in selection preserves custom picture for later switching")
 loaded.custom=true;check(loaded.save_profile(),"Saved custom picture can be selected again")
 print("PROFILES: ",checks," checks, ",failures," failures")
 quit(0 if failures==0 else 1)
