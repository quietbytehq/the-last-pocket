extends SceneTree
# Plays a host turn followed by guest turns through the real snapshot and
# mouse-input paths, as the joining player's game experiences them.
const Sync=preload("res://scripts/lan/sync.gd")
var checks=0
var failures=0
var game
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func snapshot(state: String,turn: int,player: int,locked: bool,sequence: int) -> Dictionary:
 var data=Sync.capture(game,7,sequence,turn)
 data.state=state;data.rules.player=player
 data.view={"aim":Vector2.RIGHT,"power":0.8,"spin":Vector2(0.3,0),"placement":Vector2.ZERO,"locked":locked}
 return data
func click(point: Vector2,button: int=MOUSE_BUTTON_LEFT):
 var event=InputEventMouseButton.new();event.button_index=button;event.pressed=true
 event.position=game.table.camera.unproject_position(Vector3(point.x,game.table.BED+game.sim.radius,point.y))
 game.pointer_position=event.position;game._unhandled_input(event)
func _initialize():call_deferred("run")
func run():
 game=load("res://scenes/main.tscn").instantiate();game.set_meta("skip_title",true);root.add_child(game)
 await process_frame
 game.set_process(false);game.set_physics_process(false);game.start_local(0)
 game.sim.place(game.rules.cue_id(),Vector2(-0.9,0.25));game.rules.ball_in_hand=false
 game.campaign.kind="lan";game.lan.is_host=false;game.lan.phase="playing";game.lan.profiles=[game.profile,game.profile]
 game.lan.epoch=7;game.lan.turn=3;game.lan.last_sequence=0;game.controls.mode="mouse"
 game.ui._process(0)
 var first=snapshot("aim",3,0,true,1)
 check(Sync.valid_snapshot(first),"Test snapshots are valid host snapshots")
 # Host aims with a locked cue, shoots, and the table passes to the guest.
 game.lan._world(first)
 check(not game.human_turn() and game.aim_locked,"Guest mirrors the host's locked cue while the host aims")
 game.lan._world(snapshot("rolling",3,0,true,2))
 game.lan._world(snapshot("aim",4,1,false,3))
 check(game.human_turn() and game.state=="aim","Table passes to the guest")
 check(not game.aim_locked,"Guest turn starts with the aim unlocked")
 check(game.spin==Vector2.ZERO,"Guest turn starts without the host's spin")
 var target=Vector2(-0.3,-0.25)
 var cue: Vector2=game.sim.ball(game.rules.cue_id()).p
 game.pointer_position=game.table.camera.unproject_position(Vector3(target.x,game.table.BED+game.sim.radius,target.y));game._process(0.1)
 check(Vector2.RIGHT.dot((target-cue).normalized())<0.9,"Test target differs from the host's last aim")
 check(game.aim.dot((target-cue).normalized())>0.98,"Guest cue follows the mouse before any click")
 var sent: int=game.lan.local_action
 click(target)
 check(game.aim_locked and game.state=="aim" and game.lan.local_action==sent,"Guest's first click locks the aim without shooting")
 var wheel=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;wheel.position=game.pointer_position
 var before_power: float=game.power
 game._unhandled_input(wheel)
 check(game.power<before_power and game.lan.local_action==sent,"Guest lowers power with the wheel after locking")
 game.power_drag=true;game.pointer_position=game.ui.get_global_transform()*Vector2(40,300);game._process(0.1);game.power_drag=false
 check(game.power>0.8 and game.aim_locked and game.lan.local_action==sent,"Guest sets power on the meter without shooting")
 var chosen_power: float=game.power
 var chosen_aim: Vector2=game.aim
 # The host re-sends the table mid-turn, for example after a called pocket.
 game.lan._world(snapshot("aim",4,1,false,4))
 check(game.aim_locked and game.aim==chosen_aim and game.power==chosen_power,"Host refresh keeps the guest's own aim, lock and power")
 click(target)
 check(game.lan.local_action==sent+1,"Guest's second click sends the shot")
 # The guest pots and keeps the table: the next turn must start unlocked too.
 game.lan._world(snapshot("rolling",4,1,true,5))
 game.lan._world(snapshot("aim",5,1,false,6))
 check(game.human_turn() and not game.aim_locked,"Guest's following turn also starts unlocked")
 sent=game.lan.local_action
 click(target)
 check(game.aim_locked and game.lan.local_action==sent,"First click of the following turn locks without shooting")
 print("LAN GUEST TURN: ",checks," checks, ",failures," failures")
 await game.prepare_to_close();game.queue_free();await process_frame;quit(0 if failures==0 else 1)
