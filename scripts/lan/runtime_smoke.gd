extends Node
## Opt-in packaged network verification, using isolated data directories in the runner.
var game
var host=false
var port=0
var folder=""
var stage=""
var started=0.0
var moving=false
var checks=0
var failures=0
func _ready():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("PACKAGED LAN ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1;finish()
func mark(name: String,data: Dictionary={}):
 var file=FileAccess.open(folder.path_join(name),FileAccess.WRITE);file.store_string(JSON.stringify(data));file.close()
func exists(name: String) -> bool:return FileAccess.file_exists(folder.path_join(name))
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--lan-smoke-host="):host=true;port=int(arg.trim_prefix("--lan-smoke-host="))
  if arg.begins_with("--lan-smoke-guest="):port=int(arg.trim_prefix("--lan-smoke-guest="))
  if arg.begins_with("--lan-smoke-folder="):folder=arg.trim_prefix("--lan-smoke-folder=")
 if folder.is_empty() or not DirAccess.dir_exists_absolute(folder) or port<1024 or port>65534:get_tree().quit(2);return
 game.set_process(false);game.set_process_input(false);game.set_process_unhandled_input(false);game.ui.process_mode=Node.PROCESS_MODE_DISABLED;game.controls.mode="keyboard";game.sound_enabled=false
 game.profile.nickname="PACKAGE HOST" if host else "PACKAGE GUEST";game.profile.avatar_id=8 if host else 11
 game.lan.discovery.broadcast_address="127.0.0.1";started=Time.get_ticks_msec()/1000.0
 check(game.profile.texture()!=null,"Additional portraits embedded")
 if host:
  check(game.lan.host("Packaged LAN",port,port+1),"Executable binds host socket");mark("ready");stage="lobby"
 else:stage="connect"
func signature() -> Array:
 var result=[]
 for b in game.sim.balls:result.append([b.id,snappedf(b.p.x,0.00001),snappedf(b.p.y,0.00001),b.active,b.pocket])
 return result
func _process(_dt: float):
 if stage.is_empty():return
 var lan=game.lan
 if Time.get_ticks_msec()/1000.0-started>40:check(false,"Packaged scenario timeout at "+stage);return
 if host:
  if stage=="lobby" and lan.phase=="lobby":
   check(lan.profiles[1].nickname=="PACKAGE GUEST","Executable receives guest profile")
   lan.set_ready(true);stage="start"
  elif stage=="start" and lan.can_start():
   check(lan.start_match(),"Executable starts agreed frame")
   check(game.place_cue(Vector2(-0.9,0.25)),"Authoritative placement accepted")
   game.aim=Vector2.RIGHT;game.power=0.22;game.strike();stage="host_shot"
  elif stage=="host_shot" and game.state=="aim":
   check(lan.turn==1,"Compiled host resolves its shot")
   game.rules.player=1;game.rules.ball_in_hand=false;game.state="aim";lan.turn+=1;lan.publish();mark("guest-turn");stage="guest_shot"
  elif stage=="guest_shot":
   if game.state=="rolling":moving=true
   if moving and game.state=="aim":
    check(lan.turn==3,"Compiled host resolves guest command")
    mark("final",{"balls":signature(),"turn":lan.turn,"player":game.rules.player});stage="finish"
  elif stage=="finish" and exists("guest-confirmed"):
   lan.leave("Packaged test complete");finish()
 else:
  if stage=="connect" and exists("ready"):
   check(lan.join("127.0.0.1",port,port+1),"Executable creates guest connection");stage="lobby"
  elif stage=="lobby" and lan.phase=="lobby":
   check(lan.profiles[0].nickname=="PACKAGE HOST","Executable receives host profile")
   lan.set_ready(true);stage="watch_host"
  elif stage=="watch_host":
   if game.state=="rolling":moving=true
   if exists("guest-turn") and game.state=="aim" and lan.turn==2 and game.rules.player==1:
    check(moving,"Packaged guest receives live rolling updates")
    game.aim=Vector2.RIGHT;game.power=0.16;game.spin=Vector2.ZERO;game.strike();stage="final"
  elif stage=="final" and exists("final") and game.state=="aim" and lan.turn==3:
   var data=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("final")))
   # JSON numbers are floats; compare numeric values, not encoded Variant types.
   var actual=signature();var equal=actual.size()==data.balls.size()
   for i in range(actual.size()):
    for j in range(actual[i].size()):
     if str(actual[i][j])!=str(data.balls[i][j]) and actual[i][j]!=data.balls[i][j]:equal=false
   check(equal and game.rules.player==int(data.player),"Final authoritative ball positions and turn match")
   mark("guest-confirmed");finish()
func finish():
 stage="";set_process(false)
 mark("host-report" if host else "guest-report",{"checks":checks,"failures":failures})
 print("PACKAGED LAN CHECKS: ",checks," checks, ",failures," failures")
 await game.prepare_to_close();get_tree().quit(0 if failures==0 else 1)
