extends SceneTree
var game
var role=""
var folder=""
var game_port=0
var discovery_port=0
var checks=0
var failures=0
var mode_index=0
var task=""
var since=0.0
var started=0.0
var last_ball=Vector2.ZERO
var observed_moving=false
var observed_position=false
var observed_turn=-1
var guest_action_done=false
var host_shot_done=false
var forged_sent=false
var did_reconnect=false
var did_pause=false
var trace_at=0.0
var profile_before=""
func mark(name: String,value: String="ok"):
 var file=FileAccess.open(folder.path_join(name),FileAccess.WRITE);file.store_string(value);file.close()
func exists(name: String) -> bool:return FileAccess.file_exists(folder.path_join(name))
func check(ok: bool,label: String):
 checks+=1;print(role," · ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1;finish()
func _initialize():call_deferred("run")
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
  if arg.begins_with("--run-dir="):folder=arg.trim_prefix("--run-dir=")
  if arg.begins_with("--port="):game_port=int(arg.trim_prefix("--port="))
  if arg.begins_with("--discovery="):discovery_port=int(arg.trim_prefix("--discovery="))
 game=load("res://scenes/main.tscn").instantiate();game.set_meta("skip_title",true);game.set_meta("lan_trace",true);root.add_child(game)
 game.set_process(false);game.set_process_input(false);game.set_process_unhandled_input(false);game.ui.process_mode=Node.PROCESS_MODE_DISABLED;game.controls.mode="keyboard";game.sound_enabled=false;game.profile.nickname="HOST" if role=="host" else "GUEST";game.profile.avatar_id=8 if role=="host" else 11
 if role=="host":
  var image=Image.create(150,220,false,Image.FORMAT_RGB8);image.fill(Color.TEAL);image.save_png("user://host-picture.png")
  check(game.profile.import_picture("user://host-picture.png"),"Custom host picture created")
 game.lan.changed.connect(func():print(role," SESSION ",game.lan.phase," epoch=",game.lan.epoch," message=",game.lan.message))
 game.lan.discovery.broadcast_address="127.0.0.1"
 started=Time.get_ticks_msec()/1000.0;since=started
 if role=="host":
  check(game.lan.host("Independent peer test",game_port,discovery_port),"Host binds actual ENet socket")
  check(not game.lan.start_match(),"Cannot launch without guest ready")
  task="wait_guest"
 else:
  game.lan.scan(discovery_port);task="discover"
 process_frame.connect(tick)
func go(next: String):print(role," TASK ",next);task=next;since=Time.get_ticks_msec()/1000.0
func fixture(player: int):
 var sim=game.sim;var rules=game.rules
 for ball in sim.balls:ball.active=false;ball.fall=1.0;ball.pocket=-1;ball.v=Vector2.ZERO;ball.spin=Vector2.ZERO
 rules.player=player;rules.ball_in_hand=false;rules.baulk_only=false;rules.break_shot=false;rules.match_over=false;rules.winner=-1;rules.called_ball=-1;rules.called_pocket=-1;rules.phase="red"
 sim.shot.clear();game.state="aim";game.stationary_time=0;game.lan.phase="playing"
 sim.place(rules.cue_id(),Vector2(-0.7,0.3));sim.place(3,Vector2(0.6,-0.3))
 if rules.mode in [2,3]:rules.called_ball=3;rules.called_pocket=1
 game.aim=Vector2.RIGHT;game.power=0.10;game.spin=Vector2.ZERO;game.aim_locked=true;game.lan.turn+=1;game.lan.publish()
func tick():
 if game==null:return
 var now=Time.get_ticks_msec()/1000.0
 if now-started>210:check(false,"Peer scenario timeout at "+task);return
 var lan=game.lan
 if now-trace_at>0.5:
  trace_at=now
  mark(role+"-status",JSON.stringify({"task":task,"state":game.state,"phase":lan.phase,"turn":lan.turn,"player":game.rules.player,"rejected":lan.rejected_commands,"action":lan.local_action,"last_action":lan.last_action,"sequence":lan.sequence,"last_sequence":lan.last_sequence,"view":str(game.lan_view()),"ball_in_hand":game.rules.ball_in_hand,"message":lan.message,"epoch":lan.epoch,"snapshot_valid":lan.Sync.valid_snapshot(lan.Sync.capture(game,lan.epoch,lan.sequence,lan.turn))}))
 if role=="host":
  if task=="wait_guest" and lan.phase=="lobby":
   check(lan.profiles[1].nickname=="GUEST" and lan.profiles[1].avatar_id==11,"Guest profile arrived over ENet")
   check(not lan.start_match(),"Connected players still need readiness")
   lan.select_mode(1);go("suggestion")
  elif task=="suggestion" and lan.suggestion==2:
   check(lan.selected_mode==1,"Guest suggestion cannot change host selection")
   lan.decide_suggestion(false);lan.select_mode(0);lan.set_ready(true);go("stale_ready")
  elif task=="stale_ready" and exists("stale-ready-sent") and now-since>0.3:
   check(not lan.can_start(),"Stale readiness from previous game selection rejected")
   mark("stale-ready-rejected");go("start")
  elif task=="start" and lan.can_start():
   check(lan.start_match(),"Both ready launches authoritative match")
   fixture(0);mark("host-fixture-0",str(lan.turn));go("host_shot")
  elif task=="host_shot" and exists("guest-watching-"+str(mode_index)):
   if not host_shot_done:
    host_shot_done=true;game.strike();check(game.state=="rolling","Host shot enters simulation")
   if game.state=="aim":
    fixture(1);mark("guest-fixture-"+str(mode_index),str(lan.turn));go("guest_shot")
  elif task=="guest_shot":
   if game.state=="rolling":observed_moving=true
   if observed_moving and game.state=="aim":
    check(lan.turn>=3 and game.rules.ball_in_hand==(mode_index in [0,1,2,4]),"Guest miss resolved as real foul and ball in hand")
    check(lan.rejected_commands>0,"Out-of-turn guest command rejected")
    mark("guest-resolved-"+str(mode_index))
    go("resolution_ack")
  elif task=="resolution_ack" and exists("guest-seen-resolution-"+str(mode_index)):
   if mode_index==0:lan.pause();go("pause")
   else:go("finish_mode")
  elif task=="pause" and lan.phase=="paused" and exists("guest-resume-vote"):
   check(game.state=="paused","LAN pause freezes host")
   lan.vote_resume();check(lan.phase=="playing","Both votes resume")
   mark("resume-complete");go("disconnect")
  elif task=="disconnect" and lan.phase=="reconnecting":
   check(lan.remaining()<=60 and lan.remaining()>50 and game.state=="paused","Guest loss freezes frame for one minute")
   mark("host-waiting");go("reconnect")
  elif task=="reconnect" and lan.phase=="paused" and lan.guest_id>0:
   check(lan.profiles[1].nickname=="GUEST","Reconnected guest restored")
   lan.vote_resume();go("resume_reconnected")
  elif task=="resume_reconnected" and lan.phase=="playing":go("finish_mode")
  elif task=="finish_mode":
   # Host-only referee fixture exercises each existing mode's final-win resolution.
   var rules=game.rules;var sim=game.sim
   rules.player=0;rules.ball_in_hand=false;rules.break_shot=false;rules.groups=[0,1]
   for ball in sim.balls:
    if ball.id!=rules.cue_id():ball.active=false;ball.fall=1.0
   var target=8 if mode_index in [0,4] else 9 if mode_index==1 else 10 if mode_index==2 else 1 if mode_index==3 else 7 if mode_index in [5,6] else 3
   if rules.is_carom():
    for ball in sim.balls:ball.active=true
    rules.scores[0]=rules.target-1
   else:sim.ball(target).active=true
   if rules.is_snooker():rules.phase="clearance";rules.clearance=7;rules.scores=[20,0]
   if mode_index==3:rules.scores=[24,0]
   rules.called_ball=target;rules.called_pocket=1
   var prior=rules.before_shot(sim)
   if not rules.is_carom():sim.ball(target).active=false
   else:
    sim.ball(0).p=Vector2(-0.6,0.2);sim.ball(16).p=Vector2(-0.6,-0.2);sim.ball(3).p=Vector2(0.6,0)
   sim.shot={"cue":rules.cue_id(),"first":target,"potted":[] if rules.is_carom() else [{"id":target,"pocket":1}],"scratch":false,"rail_after_contact":true,"rails":3,"contacts":[3,16],"cushions_at_second":3}
   rules.resolve(sim,prior)
   check(rules.match_over and rules.winner==0,"Existing mode referee resolves final win "+str(mode_index))
   game._match_finished();mark("result-"+str(mode_index));go("result")
  elif task=="result" and exists("guest-result-"+str(mode_index)):
   check(game.score_offer.is_empty() and game.campaign.points==0 and game.snapshot_match().is_empty(),"LAN results isolated from tournaments")
   if mode_index==8:mark("host-done");go("done")
   else:
    lan.rematch();go("lobby_next")
  elif task=="lobby_next" and lan.phase=="lobby":
   mode_index+=1;lan.select_mode(mode_index)
   check(lan.ready_flags==[false,false],"New game resets both readiness flags")
   lan.set_ready(true);host_shot_done=false;observed_moving=false;go("start_next")
  elif task=="start_next" and lan.can_start():
   check(lan.start_match(),"Next competitive mode starts "+str(mode_index))
   fixture(0);mark("host-fixture-"+str(mode_index),str(lan.turn));go("host_shot")
  elif task=="done" and exists("guest-done"):
   lan.leave("Verified host shutdown");check(lan.peer==null and lan.discovery.socket==null,"Sockets cleaned up")
   finish()
 else:
  if task=="discover" and not lan.discovery.sessions.is_empty():
   check(true,"Independent UDP query discovers host session")
   var row=lan.discovery.sessions.values()[0]
   check(row.host=="HOST" and not row.thumb.is_empty(),"Host nickname and custom thumbnail discovered")
   check(lan.join("127.0.0.1",game_port,discovery_port),"Manual IPv4 connects via ENet");go("lobby")
  elif task=="lobby" and lan.phase=="lobby" and lan.selected_mode==1:
   check(lan.profiles[0].nickname=="HOST" and lan.profiles[0].custom,"Full compressed avatar and host profile synchronized")
   lan.suggest_mode(2);go("ready")
  elif task=="ready" and lan.phase=="lobby" and lan.selected_mode==0:
   lan._ready_request.rpc_id(1,true,0,lan.lobby_revision-1);mark("stale-ready-sent");go("real_ready")
  elif task=="real_ready" and exists("stale-ready-rejected"):
   lan.set_ready(true);go("wait_match")
  elif task=="wait_match" and lan.active() and game.state=="aim" and exists("host-fixture-"+str(mode_index)) and lan.turn==int(FileAccess.get_file_as_string(folder.path_join("host-fixture-"+str(mode_index)))):
   check(game.rules.mode==mode_index,"Guest enters same competitive mode")
   # Send a forged guest shot while host owns the turn; host must reject it.
   lan.local_action+=1
   lan._action.rpc_id(1,{"epoch":lan.epoch,"turn":lan.turn,"sequence":lan.local_action,"kind":"shoot","data":{"view":game.lan_view(),"ball":-1,"pocket":-1,"colour":7}})
   last_ball=game.sim.ball(0).p;observed_position=false
   mark("guest-watching-"+str(mode_index));go("watch_host")
  elif task=="watch_host":
   if game.state=="rolling":
    observed_moving=true
    if game.sim.ball(0).p.distance_to(last_ball)>0.03:observed_position=true
   if exists("guest-fixture-"+str(mode_index)) and game.rules.player==1 and game.state=="aim" and lan.turn==int(FileAccess.get_file_as_string(folder.path_join("guest-fixture-"+str(mode_index)))):
    check(observed_moving and observed_position,"Authoritative host ball motion arrived on independent guest")
    game.aim=Vector2.RIGHT;game.power=0.10;game.spin=Vector2.ZERO;game.aim_locked=true
    last_ball=game.sim.ball(game.rules.cue_id()).p;observed_position=false
    game.strike();observed_moving=false;go("watch_own")
  elif task=="watch_own":
   if game.state=="rolling":
    observed_moving=true
    if game.sim.ball(game.rules.cue_id()).p.distance_to(last_ball)>0.03:observed_position=true
   if exists("guest-resolved-"+str(mode_index)) and game.state=="aim" and game.rules.ball_in_hand==(mode_index in [0,1,2,4]):
    check(observed_moving and observed_position and game.rules.player==0,"Guest shot, authoritative foul and turn synchronized")
    mark("guest-seen-resolution-"+str(mode_index))
    go("pause" if mode_index==0 else "result")
  elif task=="pause" and lan.phase=="paused":
   lan.vote_resume();mark("guest-resume-vote");go("drop")
  elif task=="drop" and exists("resume-complete") and lan.phase=="playing":
   lan._server_lost();go("rejoin")
  elif task=="rejoin" and exists("host-waiting"):
   check(lan.join("127.0.0.1",game_port,discovery_port,true),"Original guest reuses private reconnect token");go("resume_again")
  elif task=="resume_again" and lan.phase=="paused":lan.vote_resume();go("result")
  elif task=="result" and game.state=="result":
   check(game.rules.winner==0 and game.rules.match_over,"Final authoritative result reaches guest "+str(mode_index))
   mark("guest-result-"+str(mode_index))
   if mode_index==8:mark("guest-done");go("wait_end")
   else:lan.rematch();go("next")
  elif task=="next" and lan.phase=="lobby" and lan.selected_mode==mode_index+1:
   mode_index+=1;lan.set_ready(true);observed_moving=false;go("wait_match")
  elif task=="wait_end" and lan.phase in ["idle","disconnected"]:
   check(lan.peer==null and game.state=="menu" and game.ui.menu_page=="lan","Host closure safely stops guest and returns to LAN menu");finish()
func finish():
 process_frame.disconnect(tick)
 mark(role+"-report",JSON.stringify({"checks":checks,"failures":failures,"task":task}))
 print(role," NETWORK CHECKS: ",checks," checks, ",failures," failures")
 if game!=null:await game.prepare_to_close()
 quit(0 if failures==0 else 1)
