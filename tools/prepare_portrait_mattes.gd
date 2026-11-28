extends SceneTree
const Blend=preload("res://scripts/portrait_blend.gd")
func _initialize():call_deferred("run")
func run():
 var roster=load("res://scripts/campaign.gd").new().roster
 var hashes={}
 for rival in roster:
  for field in ["portrait","portrait_win","portrait_loss"]:
   if not hashes.has(rival[field]):hashes[rival[field]]=FileAccess.get_sha256(rival[field])
 var blend=Blend.new()
 if blend.bank!=null and blend.bank.revision==Blend.REVISION and blend.bank.source_hashes==hashes and blend.bank.masks.size()==144:
  print("PORTRAIT MATTES: current (144 expressions)");quit();return
 blend.bank=null
 var data=load("res://scripts/portrait_mattes_resource.gd").new();data.revision=Blend.REVISION;data.source_hashes=hashes
 var overlay=load("res://scripts/overlay.gd").new()
 for rival in roster:
  for outcome in ["","win","loss"]:
   var portrait=overlay._portrait(rival,outcome)
   var material=blend.material_for(portrait)
   data.masks[Blend.key_for(portrait)]=material.get_shader_parameter("background_mask")
  print("PORTRAIT MATTES: ",int(rival.id)+1," / 48 rivals")
 var result=ResourceSaver.save(data,Blend.BANK_PATH,ResourceSaver.FLAG_COMPRESS)
 overlay.free()
 print("PORTRAIT MATTES: ","saved 144 expression masks" if result==OK else "FAILED")
 quit(0 if result==OK else 1)
