extends SceneTree
var game
var role=""
var folder=""
var port=0
var scan_port=0
var task=""
var started=0.0
var checks=0
var failures=0
var saved_hash=""
func _initialize():call_deferred("run")
func mark(name: String):
 var f=FileAccess.open(folder.path_join(name),FileAccess.WRITE);f.store_string("ok");f.close()
func exists(name: String) -> bool:return FileAccess.file_exists(folder.path_join(name))
func check(ok: bool,label: String):
 checks+=1;print(role," · ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1;finish()
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
  if arg.begins_with("--run-dir="):folder=arg.trim_prefix("--run-dir=")
  if arg.begins_with("--port="):port=int(arg.trim_prefix("--port="))
  if arg.begins_with("--discovery="):scan_port=int(arg.trim_prefix("--discovery="))
 game=load("res://scenes/main.tscn").instantiate();game.set_meta("skip_title",true);root.add_child(game)
 game.set_process(false);game.set_process_input(false);game.set_process_unhandled_input(false);game.ui.process_mode=Node.PROCESS_MODE_DISABLED;game.controls.mode="keyboard";game.sound_enabled=false
 game.profile.nickname="HOST" if role=="host" else "GUEST";game.lan.discovery.broadcast_address="127.0.0.1"
 started=Time.get_ticks_msec()/1000.0
 if role=="host":
  game.launch_tournament("SAVED");check(game.save_slot(0,true).ok,"Create independent tournament save fixture")
  saved_hash=FileAccess.get_sha256(game.slot_path(0));game.open_menu()
  check(game.lan.host("Connection checks",port,scan_port),"Host creation")
  var old=game.lan.peer;check(not game.lan.host("Duplicate",port,scan_port) and game.lan.peer==old,"Cannot silently replace a live session")
  mark("host-ready");task="first_guest"
 elif role=="guest":
  task="initial"
 elif role=="bad_version":
  ProjectSettings.set_setting("application/config/version","incompatible-test")
  game.lan.join("127.0.0.1",port,scan_port);task="rejected"
 elif role=="bad_profile":
  game.profile.avatar_id=99;game.lan.join("127.0.0.1",port,scan_port);task="rejected"
 elif role in ["full","imposter"]:
  game.lan.join("127.0.0.1",port,scan_port);task="rejected"
 elif role=="unreachable":
  game.lan.join("127.0.0.1",port,scan_port);task="timeout"
 process_frame.connect(tick)
func tick():
 if Time.get_ticks_msec()/1000.0-started>65:check(false,"Edge scenario timeout at "+task);return
 var lan=game.lan
 if role=="host":
  if task=="first_guest" and lan.phase=="lobby":mark("lobby-connected");task="lobby_drop"
  elif task=="lobby_drop" and exists("guest-lobby-left") and lan.phase=="hosting":
   check(lan.guest_id==0 and lan.profiles[1]==null,"Guest departure releases lobby seat")
   mark("lobby-released");task="ready"
  elif task=="ready" and lan.phase=="lobby":lan.set_ready(true);task="start"
  elif task=="start" and lan.can_start():
   check(lan.start_match(),"Fresh guest can start after lobby departure")
   check(not lan.can_start(),"Cannot double-start an active frame")
   mark("active-match");task="drop"
  elif task=="drop" and lan.phase=="reconnecting":
   check(lan.remaining()>50 and lan.remaining()<=60,"Exactly one-minute reconnection reservation")
   mark("reserved-seat");task="expire"
  elif task=="expire" and exists("imposter-rejected"):
   check(lan.guest_id==0 and lan.phase=="reconnecting","Same nickname cannot take reserved seat without private token")
   lan.reconnect_deadline=lan.now()-0.01;task="expired"
  elif task=="expired" and lan.phase=="idle":
   check(lan.peer==null and lan.discovery.socket==null,"Expired window closes every socket")
   check(FileAccess.get_sha256(game.slot_path(0))==saved_hash,"LAN never alters existing tournament save")
   check(game.snapshot_match().is_empty() and game.score_offer.is_empty(),"No incomplete LAN save or championship submission")
   check(lan.host("Restarted",port,scan_port),"Ports reusable after cleanup")
   lan.leave();mark("host-complete");finish()
 elif role=="guest":
  if task=="initial" and exists("host-ready"):
   check(lan.join("127.0.0.1",port,scan_port),"First guest joins")
   task="lobby"
  elif task=="lobby" and lan.phase=="lobby" and exists("full-rejected"):
   lan.leave("Leaving lobby");mark("guest-lobby-left");task="join_again"
  elif task=="join_again" and exists("lobby-released"):
   check(lan.join("127.0.0.1",port,scan_port),"Guest can rejoin without restarting")
   task="ready"
  elif task=="ready" and lan.phase=="lobby":lan.set_ready(true);task="playing"
  elif task=="playing" and lan.active() and exists("active-match"):
   lan._server_lost();check(lan.peer==null and game.state=="menu" and game.ui.menu_page=="lan","Host loss safely stops guest gameplay")
   mark("guest-stopped");task="wait"
  elif task=="wait" and exists("host-complete"):finish()
 elif task=="rejected" and lan.peer==null and lan.phase=="idle":
  var expected="Incompatible" if role=="bad_version" else "profile" if role=="bad_profile" else "two players" if role=="full" else "reserved"
  check(expected in lan.message,"Clear rejection: "+expected)
  mark(role+"-rejected");finish()
 elif task=="timeout" and lan.peer==null and lan.phase=="idle":
  check("Could not reach" in lan.message,"Unreachable host times out with useful feedback")
  check(not lan.join("300.2.3.4",port,scan_port) and lan.peer==null,"Failed connection accepts another attempt safely")
  finish()
func finish():
 if process_frame.is_connected(tick):process_frame.disconnect(tick)
 var f=FileAccess.open(folder.path_join(role+"-edge-report"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"failures":failures}));f.close()
 print(role," EDGE CHECKS: ",checks," checks, ",failures," failures")
 if game!=null:await game.prepare_to_close()
 quit(0 if failures==0 else 1)
