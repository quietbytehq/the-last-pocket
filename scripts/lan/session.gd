extends Node
signal changed
const Profile=preload("res://scripts/player_profile.gd")
const Discovery=preload("res://scripts/lan/discovery.gd")
const Sync=preload("res://scripts/lan/sync.gd")
const Commands=preload("res://scripts/lan/commands.gd")
const PROTOCOL=1
const DEFAULT_PORT=28772
const RECONNECT_SECONDS=60.0
var game
var discovery
var sync=Sync.new()
var peer: ENetMultiplayerPeer
var is_host=false
var phase="idle"
var message=""
var game_port=DEFAULT_PORT
var discovery_port=Discovery.DEFAULT_PORT
var address=""
var session_name=""
var session_id=""
var profiles=[null,null]
var ready_flags=[false,false]
var resume_votes=[false,false]
var rematch_votes=[false,false]
var selected_mode=0
var lobby_revision=0
var suggestion=-1
var guest_id=0
var epoch=0
var sequence=0
var turn=0
var last_sequence=-1
var local_action=0
var last_action=0
var rejected_commands=0
var resume_token=""
var reconnect_deadline=0.0
var connect_deadline=0.0
var last_heard=0.0
var ping_time=0.0
var snapshot_time=0.0
var view_time=0.0
var last_view={}
var pending={}
var rate={}
var saved_frame={}
var applying=false
var sound_events=[]

func _ready():
 discovery=Discovery.new();discovery.name="Discovery";add_child(discovery)
 multiplayer.allow_object_decoding=false
 multiplayer.server_relay=false
 var config=ConfigFile.new()
 if config.load("user://lan.cfg")==OK:
  var saved_port=int(config.get_value("lan","game_port",DEFAULT_PORT))
  var saved_discovery=int(config.get_value("lan","discovery_port",Discovery.DEFAULT_PORT))
  if saved_port>=1024 and saved_port<=65535 and saved_discovery>=1024 and saved_discovery<=65535 and saved_port!=saved_discovery:game_port=saved_port;discovery_port=saved_discovery
 multiplayer.peer_connected.connect(_peer_connected)
 multiplayer.peer_disconnected.connect(_peer_disconnected)
 multiplayer.connected_to_server.connect(_connected)
 multiplayer.connection_failed.connect(_failed)
 multiplayer.server_disconnected.connect(_server_lost)

func version() -> String:return str(ProjectSettings.get_setting("application/config/version"))
func active() -> bool:return phase in ["playing","paused","reconnecting","result"] and game.campaign.kind=="lan"
func own_slot() -> int:return 0 if is_host else 1
func now() -> float:return Time.get_ticks_msec()/1000.0
func remaining() -> int:return clampi(ceili(reconnect_deadline-now()),0,int(RECONNECT_SECONDS))
func can_start() -> bool:return is_host and guest_id>0 and profiles[1]!=null and ready_flags==[true,true] and phase=="lobby"

static func valid_ip(value: String) -> bool:
 if value!=value.strip_edges() or not value.is_valid_ip_address() or ":" in value:return false
 var parts=value.split(".")
 if parts.size()!=4:return false
 for part in parts:
  if part.is_empty() or not part.is_valid_int() or str(int(part))!=part or int(part)<0 or int(part)>255:return false
 return int(parts[0])>=1 and int(parts[0])<224 and value!="255.255.255.255"

func configure_ports(port: int,scan_port: int) -> bool:
 if port<1024 or port>65535 or scan_port<1024 or scan_port>65535 or port==scan_port:
  message="Choose different game and discovery ports between 1024 and 65535.";changed.emit();return false
 game_port=port;discovery_port=scan_port
 var config=ConfigFile.new();config.set_value("lan","game_port",game_port);config.set_value("lan","discovery_port",discovery_port);config.save("user://lan.cfg")
 return true

func host(name_text: String,port: int=DEFAULT_PORT,scan_port: int=Discovery.DEFAULT_PORT) -> bool:
 if phase!="idle" and phase!="disconnected":message="Leave the current session before hosting another.";changed.emit();return false
 if not Profile.valid_name(game.profile.nickname):message="Create your player profile first.";changed.emit();return false
 if not configure_ports(port,scan_port):return false
 _drop_transport();is_host=true;address="";session_name=name_text.strip_edges().left(32)
 if session_name.is_empty():session_name=game.profile.nickname+"'s table"
 peer=ENetMultiplayerPeer.new()
 # One active guest; a second transport slot exists only to return a clear Full response.
 if peer.create_server(game_port,2,8)!=OK:
  peer.close();peer=null;message="Could not host. The UDP port may already be in use.";changed.emit();return false
 multiplayer.multiplayer_peer=peer;phase="hosting";guest_id=0
 session_id=Crypto.new().generate_random_bytes(16).hex_encode();resume_token=""
 profiles=[game.profile,null];ready_flags=[false,false];selected_mode=0;lobby_revision=0;suggestion=-1
 discovery.start(discovery_port,true);_advertise()
 message="Waiting for a guest. Share a local IPv4 address if discovery is unavailable."
 if not discovery.error.is_empty():message+=" "+discovery.error
 changed.emit();return true

func scan(port: int=Discovery.DEFAULT_PORT):
 if peer!=null:return
 discovery.start(port);phase="idle";message=discovery.error;changed.emit()

func join(host_ip: String,port: int=DEFAULT_PORT,scan_port: int=Discovery.DEFAULT_PORT,reconnect: bool=false) -> bool:
 if phase not in ["idle","disconnected"]:message="Leave the current session before joining another.";changed.emit();return false
 if not valid_ip(host_ip):message="Enter a valid IPv4 address, such as 192.168.1.20.";changed.emit();return false
 if not Profile.valid_name(game.profile.nickname):message="Create your player profile first.";changed.emit();return false
 if not configure_ports(port,scan_port):return false
 if reconnect and (resume_token.is_empty() or remaining()<=0):message="The one-minute reconnection window has expired.";changed.emit();return false
 if not reconnect:resume_token="";reconnect_deadline=0;epoch=0;last_sequence=-1;local_action=0;sync.clear()
 _drop_transport();discovery.stop();address=host_ip;is_host=false;profiles=[null,game.profile]
 peer=ENetMultiplayerPeer.new()
 if peer.create_client(address,game_port,8)!=OK:
  peer.close();peer=null;message="Could not create a LAN connection.";changed.emit();return false
 multiplayer.multiplayer_peer=peer;phase="joining";connect_deadline=now()+8
 message="Connecting to %s:%d…" % [address,game_port];changed.emit();return true

func leave(reason: String="Session ended."):
 if peer!=null and guest_id>0 and is_host:
  _ended.rpc_id(guest_id,reason)
  peer.host.flush()
 _drop_transport();discovery.stop();phase="idle";guest_id=0;profiles=[null,null]
 ready_flags=[false,false];resume_votes=[false,false];rematch_votes=[false,false]
 resume_token="";reconnect_deadline=0;pending.clear();rate.clear();sync.clear();saved_frame={};sound_events.clear()
 if game!=null and game.campaign.kind=="lan":
  game.campaign.kind="local";game.state="menu";game.controls.clear();game.ui.menu_page="hub";game.ui.help_panel.visible=false
 message=reason;changed.emit()

func _drop_transport():
 if peer!=null:
  multiplayer.clear()
  multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
  peer.close()
 peer=null;connect_deadline=0;ping_time=0;last_heard=now();snapshot_time=0;view_time=0

func _advertise():
 if not is_host or peer==null:return
 discovery.advertise({"id":session_id,"name":session_name,"host":game.profile.nickname,"avatar":game.profile.avatar_id,"thumb":Discovery.thumbnail(game.profile),"version":version(),"protocol":PROTOCOL,"port":game_port,"full":guest_id>0 or active()})

func _peer_connected(id: int):
 if not is_host:return
 pending[id]=now()+5
 if guest_id>0:_reject.rpc_id(id,"This session already has two players.");_disconnect_later(id)

func _disconnect_later(id: int):
 var closing_peer=peer
 await get_tree().create_timer(0.25).timeout
 if peer!=null and peer==closing_peer and id!=guest_id and id in multiplayer.get_peers():peer.disconnect_peer(id)

func _connected():
 if is_host:return
 _hello.rpc_id(1,game.profile.wire_data(),version(),PROTOCOL,resume_token)

@rpc("any_peer","call_remote","reliable",0)
func _hello(data: Dictionary,game_version: String,protocol: int,token: String):
 if not is_host:return
 var id=multiplayer.get_remote_sender_id()
 if not pending.has(id):return
 if guest_id>0:_reject.rpc_id(id,"This session already has two players.");_disconnect_later(id);return
 if game_version!=version() or protocol!=PROTOCOL:
  _reject.rpc_id(id,"Incompatible game version. Both computers need the same LAN release.");_disconnect_later(id);return
 if not Profile.valid_wire(data) or token.length()>64:
  _reject.rpc_id(id,"The player profile was not valid.");_disconnect_later(id);return
 var returning=phase=="reconnecting"
 if returning and (now()>reconnect_deadline or token!=resume_token):
  _reject.rpc_id(id,"This seat is reserved for the disconnected player for one minute.");_disconnect_later(id);return
 if not returning and phase not in ["hosting","lobby"]:
  _reject.rpc_id(id,"This match has already started.");_disconnect_later(id);return
 profiles[1]=Profile.new();profiles[1].apply_wire(data);guest_id=id;pending.erase(id)
 if not returning:resume_token=Crypto.new().generate_random_bytes(24).hex_encode()
 last_heard=now();ready_flags=[false,false];resume_votes=[false,false];last_action=0;local_action=0
 phase="paused" if returning else "lobby";reconnect_deadline=0
 _welcome.rpc_id(id,session_name,session_id,resume_token)
 _publish_lobby()
 if returning:
  message="Guest reconnected. Both players must confirm Resume.";publish()
 else:message="Guest connected. Choose a game and confirm readiness."
 _advertise();game._play_sound("ui_confirm",0.4);changed.emit()

@rpc("authority","call_remote","reliable",0)
func _welcome(name_text: String,id: String,token: String):
 if is_host or name_text.length()>32 or id.length()!=32 or token.length()!=48:return
 session_name=name_text;session_id=id;resume_token=token;connect_deadline=0;last_heard=now();phase="lobby";message="Connected. Choose Ready when the game is agreed.";changed.emit()

@rpc("authority","call_remote","reliable",0)
func _reject(reason: String):
 if is_host or reason.length()>200:return
 leave(reason)

@rpc("authority","call_remote","reliable",0)
func _ended(reason: String):
 if is_host:return
 leave(reason.left(200))
 game.state="menu";game.ui.menu_page="lan"

func _failed():
 if phase!="joining":return
 var token=resume_token;var deadline=reconnect_deadline
 _drop_transport();phase="disconnected" if not token.is_empty() else "idle";resume_token=token;reconnect_deadline=deadline
 message="Could not reach the host. Check its IP, UDP port, session capacity and firewall settings.";changed.emit()

func _server_lost():
 if is_host or phase in ["idle","disconnected"]:return
 _drop_transport();sync.clear();phase="disconnected";reconnect_deadline=now()+RECONNECT_SECONDS
 if game.campaign.kind=="lan":game.state="menu";game.controls.clear();game.ui.menu_page="lan"
 message="Host connection lost. Play stopped. Rejoin within one minute if the host is still waiting.";changed.emit()

func _peer_disconnected(id: int):
 pending.erase(id)
 for key in rate.keys():
  if str(key).begins_with(str(id)+":"):rate.erase(key)
 if not is_host or id!=guest_id:return
 guest_id=0;ready_flags=[false,false];resume_votes=[false,false]
 if phase in ["playing","paused"]:
  if game.state!="paused":game.pause_origin=game.state
  game.state="paused";game.controls.clear();phase="reconnecting";reconnect_deadline=now()+RECONNECT_SECONDS
  message="Guest disconnected. Match frozen for one minute; waiting for reconnection."
 else:
  profiles[1]=null;phase="hosting";message="Guest disconnected. Waiting for another player."
 _advertise();changed.emit()

func _publish_lobby():
 if guest_id>0:
  _lobby.rpc_id(guest_id,{"host":profiles[0].wire_data(),"guest":profiles[1].wire_data(),"mode":selected_mode,"revision":lobby_revision,"ready":ready_flags.duplicate(),"resume":resume_votes.duplicate(),"rematch":rematch_votes.duplicate(),"suggestion":suggestion,"phase":phase})
 changed.emit()

@rpc("authority","call_remote","reliable",0)
func _lobby(data: Dictionary):
 if is_host or not Profile.valid_wire(data.get("host")) or not Profile.valid_wire(data.get("guest")):return
 if not data.get("revision") is int or data.revision<0 or data.revision>1000000:return
 if not data.get("mode") is int or data.mode<0 or data.mode>8 or not data.get("suggestion") is int or data.suggestion< -1 or data.suggestion>8:return
 for key in ["ready","resume","rematch"]:
  if not data.get(key) is Array or data[key].size()!=2 or not data[key][0] is bool or not data[key][1] is bool:return
 if data.get("phase") not in ["lobby","playing","paused","result"]:return
 profiles=[Profile.new(),Profile.new()];profiles[0].apply_wire(data.host);profiles[1].apply_wire(data.guest)
 lobby_revision=data.revision
 selected_mode=data.mode;ready_flags=data.ready.duplicate();resume_votes=data.resume.duplicate();rematch_votes=data.rematch.duplicate();suggestion=data.suggestion;phase=data.phase;last_heard=now();changed.emit()

func select_mode(mode: int):
 if not is_host or phase not in ["hosting","lobby"] or mode<0 or mode>8:return
 if mode!=selected_mode:selected_mode=mode;ready_flags=[false,false];lobby_revision+=1
 suggestion=-1;_publish_lobby()

func suggest_mode(mode: int):
 if is_host or phase!="lobby" or mode<0 or mode>8:return
 _suggest.rpc_id(1,mode)

@rpc("any_peer","call_remote","reliable",0)
func _suggest(mode: int):
 if not _guest_sender() or not _allowed(guest_id,8,"lobby") or phase!="lobby" or mode<0 or mode>8:return
 suggestion=mode;_publish_lobby()

func decide_suggestion(accept: bool):
 if not is_host or suggestion<0:return
 if accept:select_mode(suggestion)
 else:suggestion=-1;_publish_lobby()

func set_ready(value: bool):
 if phase!="lobby":return
 if is_host:ready_flags[0]=value;_publish_lobby()
 else:_ready_request.rpc_id(1,value,selected_mode,lobby_revision)

@rpc("any_peer","call_remote","reliable",0)
func _ready_request(value: bool,mode: int,revision: int):
 if not _guest_sender() or not _allowed(guest_id,8,"lobby") or phase!="lobby" or mode!=selected_mode or revision!=lobby_revision:return
 ready_flags[1]=value;_publish_lobby()

func start_match() -> bool:
 if not can_start():return false
 epoch=(epoch+1)%0xffffffff;turn=0;sequence=0;last_action=0;local_action=0;last_sequence=-1;rematch_votes=[false,false];resume_votes=[false,false]
 game._invalidate_ai();game._join_ai();game.campaign.kind="lan";game.campaign.quick_tier=0
 game.rules.names=[profiles[0].nickname,profiles[1].nickname];game.start_match(selected_mode)
 phase="playing";_publish_lobby();publish();_advertise();return true

func _guest_sender() -> bool:return is_host and guest_id>0 and multiplayer.get_remote_sender_id()==guest_id
func _allowed(id: int,limit: int,category: String="input") -> bool:
 var stamp=int(now())
 var key=str(id)+":"+category
 var row=rate.get(key,[stamp,0])
 if row[0]!=stamp:row=[stamp,0]
 row[1]+=1;rate[key]=row;return row[1]<=limit

func command(kind: String,data: Dictionary={}) -> bool:
 if not active() or phase!="playing":return false
 local_action+=1
 var envelope={"epoch":epoch,"turn":turn,"sequence":local_action,"kind":kind,"data":data}
 if is_host:return _apply_command(0,envelope)
 if guest_id==0 and peer==null:return false
 _action.rpc_id(1,envelope);return true

@rpc("any_peer","call_remote","reliable",0)
func _action(envelope: Dictionary):
 if not _guest_sender() or not _allowed(guest_id,20):return
 last_heard=now()
 _apply_command(1,envelope)

func _apply_command(slot: int,envelope: Dictionary) -> bool:
 var accepted=false
 if phase=="playing" and game.state=="aim" and game.rules.player==slot and envelope.get("epoch")==epoch and envelope.get("turn")==turn and envelope.get("sequence") is int and envelope.sequence>0:
  if slot==0 or envelope.sequence>last_action:
   if slot==1:last_action=envelope.sequence
   if envelope.get("kind") is String and envelope.get("data") is Dictionary:
    applying=true;accepted=Commands.apply(game,envelope.kind,envelope.data);applying=false
 if not accepted:rejected_commands+=1
 # Rejection also resends authoritative state, undoing any stale preview.
 publish();return accepted

func pause():
 if not active() or phase not in ["playing","paused"]:return
 if is_host:_pause_authoritative()
 else:_pause_request.rpc_id(1)

@rpc("any_peer","call_remote","reliable",0)
func _pause_request():
 if _guest_sender() and _allowed(guest_id,8,"lobby"):_pause_authoritative()

func _pause_authoritative():
 if phase!="playing":return
 game.pause_origin=game.state;game.state="paused";game.controls.clear();phase="paused";resume_votes=[false,false]
 message="Match paused. Both players must confirm Resume.";_publish_lobby();publish()

func vote_resume():
 if phase!="paused":return
 if is_host:resume_votes[0]=true;_try_resume()
 else:_resume_request.rpc_id(1)

@rpc("any_peer","call_remote","reliable",0)
func _resume_request():
 if _guest_sender() and _allowed(guest_id,8,"lobby") and phase=="paused":resume_votes[1]=true;_try_resume()

func _try_resume():
 if resume_votes==[true,true] and guest_id>0:
  phase="playing";game.state=game.pause_origin;message="Both players ready. Match resumed.";resume_votes=[false,false]
 _publish_lobby();publish()

func finished():
 if not is_host:return
 phase="result";rematch_votes=[false,false];_publish_lobby();publish()

func rematch():
 if phase!="result":return
 if is_host:rematch_votes[0]=true;_try_rematch()
 else:_rematch_request.rpc_id(1)

@rpc("any_peer","call_remote","reliable",0)
func _rematch_request():
 if _guest_sender() and _allowed(guest_id,8,"lobby") and phase=="result":rematch_votes[1]=true;_try_rematch()

func _try_rematch():
 if rematch_votes==[true,true]:phase="lobby";ready_flags=[false,false];game.state="menu";game.ui.menu_page="lan"
 _publish_lobby()
 if phase=="lobby":_back_to_lobby.rpc_id(guest_id)

@rpc("authority","call_remote","reliable",0)
func _back_to_lobby():
 if is_host:return
 game.state="menu";game.ui.menu_page="lan";phase="lobby";changed.emit()

func publish():
 if not is_host or guest_id<=0 or not active():return
 sequence+=1
 var data=Sync.capture(game,epoch,sequence,turn)
 _world.rpc_id(guest_id,data)

@rpc("authority","call_remote","reliable",0)
func _world(data: Dictionary):
 if is_host or profiles[0]==null or not Sync.valid_snapshot(data):return
 if data.epoch<epoch or (data.epoch==epoch and data.sequence<=last_sequence):return
 var new_frame=game.campaign.kind!="lan" or epoch!=data.epoch or game.rules.mode!=data.rules.mode
 var previous_state=game.state
 var previous_turn=turn
 epoch=data.epoch;last_sequence=data.sequence;sequence=data.sequence;turn=data.turn;last_heard=now();sync.clear()
 game.campaign.kind="lan"
 if new_frame:
  game._invalidate_ai();game.table.upgrade=0;game.rules.configure(data.rules.mode,game.sim)
 for field in Sync.FIELDS:game.rules.set(field,data.rules[field].duplicate(true) if data.rules[field] is Array else data.rules[field])
 game.sim.balls.assign(data.balls.duplicate(true));game.pocketed_by=data.collected.duplicate(true)
 if new_frame:
  game.table.configure(game.sim,game.rules);game.ui.prime_ball_badges();game._apply_render_scale();game.ui.refresh_calls(false)
 if not new_frame:game.ui.refresh_calls(false)
 game.state=data.state;game.pause_origin=data.pause_origin
 if not game.human_turn() or game.state!="aim" or new_frame:_apply_view(data.view)
 phase="result" if game.state=="result" else "paused" if game.state=="paused" else "playing"
 # The host clears its own cue lock and spin after every shot; the guest must do the same when a new turn becomes theirs.
 if not new_frame and turn!=previous_turn and game.state=="aim" and game.human_turn():game.aim_locked=false;game.spin=Vector2.ZERO
 if previous_state!=game.state:
  if game.state=="rolling":game._play_sound("cue",0.3+game.power*0.6)
  elif game.state=="aim" and "FOUL" in game.rules.message:game._play_sound("foul")
  elif game.state=="result":game._play_sound("match_win" if game.rules.winner==own_slot() else "match_lose")
 game.table.sync(0);changed.emit()

func _apply_view(data: Dictionary):
 game.aim=data.aim;game.power=float(data.power);game.spin=data.spin;game.placements=data.placement;game.aim_locked=data.locked

@rpc("authority","call_remote","unreliable_ordered",2)
func _rolling(bytes: PackedByteArray):
 if is_host or game.campaign.kind!="lan" or game.state!="rolling":return
 var data=Sync.unpack_balls(bytes,game.sim,epoch)
 if data.is_empty() or data.sequence<=last_sequence:return
 last_sequence=data.sequence;last_heard=now();sync.push(data.balls)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func _view(data: Dictionary,frame_epoch: int,frame_turn: int):
 if not is_host and multiplayer.get_remote_sender_id()!=1:return
 if not Sync.valid_view(data) or frame_epoch!=epoch or frame_turn!=turn or phase!="playing" or game.state!="aim":return
 if is_host:
  if not _guest_sender() or game.rules.player!=1 or not _allowed(guest_id,40,"view"):return
  last_heard=now();_apply_view(data)
 elif game.rules.player==0:_apply_view(data)

@rpc("any_peer","call_remote","reliable",0)
func _heartbeat():
 if is_host and _guest_sender():last_heard=now()
 elif not is_host and multiplayer.get_remote_sender_id()==1:last_heard=now()

func collect_sound(event: Dictionary):
 if sound_events.size()<8:sound_events.append(event.duplicate())

@rpc("authority","call_remote","unreliable_ordered",3)
func _sounds(events: Array):
 if is_host or events.size()>8:return
 for event in events:
  if not event is Dictionary or event.get("kind") not in ["ball","rail","pocket"] or not (event.get("speed") is float or event.get("speed") is int) or not is_finite(event.speed) or not event.get("p") is Vector2 or not event.p.is_finite():continue
  game._play_sound(event.kind,clampf(event.speed/2.5,0.12,0.9),clampf(event.p.x/game.sim.half_size.x,-1,1))

func _process(dt: float):
 if peer==null:return
 var stamp=now()
 if phase=="joining" and stamp>connect_deadline:_failed();return
 if is_host:
  for id in pending.keys():
   if stamp>pending[id]:pending.erase(id);peer.disconnect_peer(id)
  if guest_id>0 and stamp-last_heard>8:peer.disconnect_peer(guest_id);_peer_disconnected(guest_id)
 elif phase not in ["joining","disconnected","idle"] and stamp-last_heard>8:_server_lost();return
 if phase=="reconnecting" and stamp>=reconnect_deadline:
  leave("Reconnection window expired. The LAN match ended without saving.");game.ui.menu_page="lan";return
 if guest_id>0 or (not is_host and phase not in ["joining","disconnected","idle"]):
  ping_time+=dt
  if ping_time>=1:
   ping_time=0;_heartbeat.rpc_id(guest_id if is_host else 1)
 if not active():return
 view_time+=dt
 if phase=="playing" and game.state=="aim" and game.human_turn() and view_time>=0.05:
  view_time=0
  var view={"aim":game.aim,"power":game.power,"spin":game.spin,"placement":game.placements,"locked":game.aim_locked}
  if Sync.valid_view(view) and view!=last_view:
   last_view=view.duplicate();_view.rpc_id(guest_id if is_host else 1,view,epoch,turn)
 if is_host and guest_id>0:
  snapshot_time+=dt
  if snapshot_time>=0.05:
   snapshot_time=0
   if game.state=="rolling":sequence+=1;_rolling.rpc_id(guest_id,Sync.pack_balls(game.sim,epoch,sequence))
   if not sound_events.is_empty():_sounds.rpc_id(guest_id,sound_events);sound_events=[]
 elif not is_host and game.state=="rolling":sync.interpolate(game.sim)

func _exit_tree():
 _drop_transport()
 if discovery!=null:discovery.stop()
