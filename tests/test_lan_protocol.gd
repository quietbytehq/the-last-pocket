extends SceneTree
const Sync=preload("res://scripts/lan/sync.gd")
const Session=preload("res://scripts/lan/session.gd")
const Physics=preload("res://scripts/physics.gd")
const Rules=preload("res://scripts/rules.gd")
var checks=0
var failures=0
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func _initialize():call_deferred("run")
func run():
 for ip in ["127.0.0.1","192.168.10.20","10.3.40.2"]:check(Session.valid_ip(ip),"Unicast IPv4")
 for ip in ["", "1.2.3", "01.2.3.4", "256.1.1.1", "224.1.1.1", "::1", "example.com", "0.1.1.1", " 10.0.0.1"]:check(not Session.valid_ip(ip),"Invalid IPv4 rejected")
 for mode in range(9):
  var sim=Physics.new();var rules=Rules.new();rules.configure(mode,sim)
  sim.begin_shot(0,Vector2.RIGHT,2,Vector2.ZERO);sim.step(1.0/120.0)
  var bytes=Sync.pack_balls(sim,123,456)
  check(bytes.size()<=1200,"All-mode rolling packet fits 1200 bytes")
  var decoded=Sync.unpack_balls(bytes,sim,123)
  check(not decoded.is_empty() and decoded.sequence==456 and decoded.balls.size()==sim.balls.size(),"All-mode packet roundtrip")
  for i in range(sim.balls.size()):check(decoded.balls[i].p.distance_to(sim.balls[i].p)<0.000001,"Position precision retained")
  check(Sync.unpack_balls(bytes,sim,124).is_empty(),"Wrong frame rejected")
  check(Sync.unpack_balls(bytes.slice(0,bytes.size()-1),sim,123).is_empty(),"Truncated packet rejected")
  check(Sync.unpack_balls(bytes+PackedByteArray([0]),sim,123).is_empty(),"Trailing bytes rejected")
 var game=load("res://scenes/main.tscn").instantiate();game.set_meta("skip_title",true);root.add_child(game)
 await process_frame;game.set_process(false);game.set_physics_process(false)
 game.start_local(0)
 var snapshot=Sync.capture(game,1,1,0)
 check(Sync.valid_snapshot(snapshot),"Full snapshot validates")
 for field in ["epoch","sequence","turn"]:
  var bad=snapshot.duplicate(true);bad[field]=-1;check(not Sync.valid_snapshot(bad),"Invalid counters rejected")
 var bad=snapshot.duplicate(true);bad.balls[0].p=Vector2(NAN,0);check(not Sync.valid_snapshot(bad),"Nonfinite ball rejected")
 bad=snapshot.duplicate(true);bad.rules.mode=9;check(not Sync.valid_snapshot(bad),"Solo practice forbidden")
 bad=snapshot.duplicate(true);bad.rules.names[0]="";check(not Sync.valid_snapshot(bad),"Malformed player rejected")
 bad=snapshot.duplicate(true);bad.rules.called_pocket=100;check(not Sync.valid_snapshot(bad),"Invalid pocket rejected")
 bad=snapshot.duplicate(true);bad.balls[0].id="bad";check(not Sync.valid_snapshot(bad),"Wrong ball type rejected before typed access")
 var called=[];game.browser_opener=func(url):called.append(url);return OK
 check(game.open_global_scores()==OK and called==["https://lastpocket.quietbytehq.uk"],"Global board uses exact default-browser URL")
 check(game.snapshot_match().is_empty(),"Local match not tournament save")
 game.campaign.kind="lan";game.lan.phase="playing";game.lan.is_host=true
 check(game.snapshot_match().is_empty(),"LAN cannot enter tournament saves")
 game.campaign.points=2000;game._prepare_score_offer();check(game.score_offer.is_empty(),"LAN cannot enter global AI scores")
 game.rules.player=1;game._tick_ai(10);check(game.ai_thread==null,"No AI starts during guest turn")
 for mode in range(9):
  game.start_local(mode);game.campaign.kind="lan";game.lan.phase="playing";game.lan.is_host=true;game.lan.epoch=100+mode;game.lan.turn=1;game.lan.local_action=0
  check(not game.lan.command("place",{"point":Vector2(100,100)}),"Host rejects illegal placement in mode %d" % mode)
  if game.rules.ball_in_hand:check(game.lan.command("place",{"point":game.placements}),"Host validates legal cue placement %d" % mode)
  check(not game.lan.command("pocket",{"id":100}),"Invalid pocket blocked %d" % mode)
  check(not game.lan.command("ball",{"id":1000}),"Invalid called ball blocked %d" % mode)
  var view=game.lan_view();view.power=2.0
  check(not game.lan.command("shoot",{"view":view,"ball":-1,"pocket":-1,"colour":7}),"Excessive power blocked %d" % mode)
  check(not game.lan._apply_command(0,{"epoch":0,"turn":1,"sequence":1,"kind":"shoot","data":{}}),"Stale frame command blocked %d" % mode)
  check(not game.lan._apply_command(0,{"epoch":100+mode,"turn":0,"sequence":1,"kind":"shoot","data":{}}),"Stale turn command blocked %d" % mode)
  game.rules.player=1
  check(not game.lan.command("shoot",{"view":game.lan_view(),"ball":-1,"pocket":-1,"colour":7}),"Inactive host input blocked %d" % mode)
  game.rules.player=0
  check(game.lan.command("shoot",{"view":game.lan_view(),"ball":-1,"pocket":-1,"colour":7}) and game.state=="rolling","Valid shot uses existing engine %d" % mode)
 print("LAN PROTOCOL: ",checks," checks, ",failures," failures")
 await game.prepare_to_close();game.queue_free();await process_frame;quit(0 if failures==0 else 1)
