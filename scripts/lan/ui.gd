extends Node
var game
var ui
var panel: Panel
var status: Label
var host_name: LineEdit
var ip: LineEdit
var port: SpinBox
var scan_port: SpinBox
var sessions: ItemList
var mode: OptionButton
var portraits=[]
var names=[]
var states=[]
var host_button: Button
var join_button: Button
var ready_button: Button
var start_button: Button
var suggest_button: Button
var accept_button: Button
var decline_button: Button
var leave_button: Button
var retry_button: Button
var session_rows=[]
var pause_panel: Panel
var pause_status: Label
var resume_button: Button
var result_panel: Panel
var result_status: Label
var result_faces=[]
var result_names=[]
var rematch_button: Button
var last_stamp=""

func _ready():
 panel=ui._page_panel(Vector2(220,30),Vector2(1160,840));panel.visible=false
 ui._label("PLAY ON LAN",Vector2(30,18),32,panel,ui.GOLD)
 ui._icon_button(" BACK","back",Vector2(974,16),Vector2(154,43),back,panel)
 ui._wrapped("Two computers. One table. No account or internet required.",Vector2(33,66),Vector2(1080,30),18,panel,ui.DIM)
 ui._label("SESSION NAME",Vector2(33,115),14,panel,ui.GOLD)
 host_name=LineEdit.new();host_name.position=Vector2(31,143);host_name.size=Vector2(455,43);host_name.max_length=32;panel.add_child(host_name)
 ui._label("HOST IPv4 ADDRESS",Vector2(33,203),14,panel,ui.GOLD)
 ip=LineEdit.new();ip.position=Vector2(31,232);ip.size=Vector2(455,43);ip.placeholder_text="192.168.1.20";panel.add_child(ip)
 port=_spin("GAME UDP",Vector2(33,291),game.lan.game_port)
 scan_port=_spin("DISCOVERY UDP",Vector2(260,291),game.lan.discovery_port)
 host_button=ui._icon_button(" HOST GAME","players",Vector2(31,380),Vector2(219,52),host,panel)
 join_button=ui._icon_button(" JOIN IP","play",Vector2(267,380),Vector2(219,52),join_ip,panel)
 ui._label("AVAILABLE TABLES",Vector2(33,453),15,panel,ui.GOLD)
 ui._icon_button(" REFRESH","chart",Vector2(320,442),Vector2(166,40),refresh,panel)
 sessions=ItemList.new();sessions.position=Vector2(31,492);sessions.size=Vector2(455,185);sessions.fixed_icon_size=Vector2i(48,48);sessions.add_theme_font_override("font",ui.regular);sessions.add_theme_font_size_override("font_size",17)
 sessions.add_theme_stylebox_override("panel",ui._style(Color("10272b"),Color("45666a"),10));sessions.item_selected.connect(_selected_session);sessions.item_activated.connect(func(index):_selected_session(index);join_ip());panel.add_child(sessions)
 ui._label("YOUR TABLE",Vector2(550,115),16,panel,ui.GOLD)
 for slot in range(2):
  portraits.append(ui._art(Vector2(553+slot*280,154),Vector2(138,138),panel))
  names.append(ui._wrapped("Waiting…",Vector2(553+slot*280,306),Vector2(260,38),22,panel,ui.LIGHT))
  states.append(ui._wrapped("HOST" if slot==0 else "GUEST",Vector2(553+slot*280,348),Vector2(260,55),16,panel,ui.GOLD))
 ui._label("SELECTED GAME",Vector2(553,422),14,panel,ui.GOLD)
 mode=OptionButton.new();mode.position=Vector2(550,450);mode.size=Vector2(575,46);mode.add_theme_font_override("font",ui.bold);mode.add_theme_font_size_override("font_size",20)
 for i in range(9):mode.add_item(game.rules.MODES[i],i)
 mode.add_theme_stylebox_override("normal",ui._style(Color("17373b"),Color("56767b"),10));mode.item_selected.connect(_mode_selected);panel.add_child(mode)
 suggest_button=ui._icon_button(" SUGGEST GAME","chart",Vector2(550,511),Vector2(278,47),suggest,panel)
 ready_button=ui._icon_button(" READY","play",Vector2(846,511),Vector2(278,47),toggle_ready,panel)
 accept_button=ui._icon_button(" ACCEPT","play",Vector2(550,570),Vector2(278,43),func():game.lan.decide_suggestion(true),panel)
 decline_button=ui._icon_button(" DECLINE","close",Vector2(846,570),Vector2(278,43),func():game.lan.decide_suggestion(false),panel)
 start_button=ui._icon_button(" START MATCH","play",Vector2(550,628),Vector2(575,49),func():game.lan.start_match(),panel)
 status=ui._wrapped("",Vector2(33,693),Vector2(1090,65),17,panel,ui.GOLD)
 leave_button=ui._icon_button(" LEAVE SESSION","close",Vector2(550,768),Vector2(575,45),func():game.lan.leave("You left the LAN session."),panel)
 retry_button=ui._icon_button(" RECONNECT","play",Vector2(31,768),Vector2(455,45),retry,panel)
 _make_pause();_make_result()
 game.lan.changed.connect(_refresh)
 game.lan.discovery.changed.connect(_refresh_sessions)

func _spin(title: String,at: Vector2,value: int) -> SpinBox:
 ui._label(title,at,13,panel,ui.DIM)
 var field=SpinBox.new();field.position=at+Vector2(-2,28);field.size=Vector2(205,43);field.min_value=1024;field.max_value=65535;field.value=value;field.rounded=true;field.add_theme_font_override("font",ui.regular);field.add_theme_font_size_override("font_size",19);panel.add_child(field);return field

func open():
 if not game.Profile.valid_name(game.profile.nickname):game.profile_ui.open(true);return
 if game.lan.active():return
 game._close_previous_run();game.state="menu";ui.menu_page="lan"
 host_name.text=game.profile.nickname+"'s table"
 if game.lan.phase in ["idle","disconnected"] and game.lan.peer==null:game.lan.scan(int(scan_port.value))
 _refresh()

func host():
 if game.lan.host(host_name.text,int(port.value),int(scan_port.value)):_refresh()
func join_ip():
 game.lan.join(ip.text,int(port.value),int(scan_port.value));_refresh()
func retry():game.lan.join(game.lan.address,game.lan.game_port,game.lan.discovery_port,true)
func refresh():
 if game.lan.peer==null:game.lan.scan(int(scan_port.value))
 else:game.lan.discovery.refresh()
func back():
 game.lan.leave("You left the LAN session.");ui.show_hub()
func _selected_session(index: int):
 if index<0 or index>=session_rows.size():return
 ip.text=session_rows[index].address;port.value=session_rows[index].port
func _mode_selected(index: int):
 if game.lan.is_host:game.lan.select_mode(index)
 elif game.lan.phase=="lobby":status.text="Proposal: "+game.rules.MODES[index]+". Send Suggest Game for host approval.
Host’s current selection: "+game.rules.MODES[game.lan.selected_mode]
func suggest():game.lan.suggest_mode(mode.selected)
func toggle_ready():
 mode.select(game.lan.selected_mode)
 game.lan.set_ready(not game.lan.ready_flags[game.lan.own_slot()])

func _refresh_sessions():
 sessions.clear();session_rows=[]
 for key in game.lan.discovery.sessions:
  var data=game.lan.discovery.sessions[key]
  session_rows.append(data)
  sessions.add_item(data.name+" · "+data.host+(" · FULL" if data.full else ""),game.lan.Discovery.texture(data))
  sessions.set_item_tooltip(sessions.item_count-1,"%s:%d · version %s" % [data.address,data.port,data.version])

func _refresh():
 var lan=game.lan;var connected=lan.profiles[0]!=null and lan.profiles[1]!=null
 var idle=lan.phase in ["idle","disconnected"]
 host_button.disabled=not idle;join_button.disabled=not idle;host_name.editable=idle;ip.editable=idle;port.editable=idle;scan_port.editable=idle
 ready_button.disabled=lan.phase!="lobby";ready_button.text=" NOT READY" if lan.ready_flags[lan.own_slot()] else " READY"
 leave_button.disabled=idle
 start_button.disabled=not lan.can_start();start_button.visible=lan.is_host
 suggest_button.visible=not lan.is_host;suggest_button.disabled=lan.phase!="lobby"
 accept_button.visible=lan.is_host and lan.suggestion>=0;decline_button.visible=accept_button.visible
 if lan.is_host and lan.suggestion>=0:status.text="Guest suggests "+game.rules.MODES[lan.suggestion]+". Accept or decline?"
 else:status.text=lan.message+("
Host selected: "+game.rules.MODES[lan.selected_mode] if lan.phase=="lobby" else "")
 if lan.is_host and lan.phase=="hosting":
  var addresses=[]
  for local_ip in IP.get_local_addresses():
   if lan.valid_ip(local_ip) and not local_ip.begins_with("127."):addresses.append(local_ip)
  status.text+="\nHost IP: "+(", ".join(addresses.slice(0,4)) if not addresses.is_empty() else "127.0.0.1")+" · UDP "+str(lan.game_port)
 if lan.is_host or idle:mode.select(lan.selected_mode)
 elif lan.phase=="lobby" and not mode.has_focus():mode.select(lan.selected_mode)
 for slot in range(2):
  var profile=(game.profile if slot==0 else null) if idle else lan.profiles[slot]
  if profile==null and slot==(0 if idle else lan.own_slot()):profile=game.profile
  portraits[slot].texture=profile.texture() if profile!=null else null
  names[slot].text=profile.nickname if profile!=null else "Waiting for player…"
  states[slot].text=("YOU" if slot==0 else "WAITING FOR OPPONENT") if idle else (("HOST" if slot==0 else "GUEST")+("  ·  READY" if lan.ready_flags[slot] else "  ·  NOT READY") if profile!=null else "NOT CONNECTED")
 if connected and lan.phase in ["playing","paused","result"]:status.text="Connected · "+game.rules.MODES[lan.selected_mode]
 last_stamp=""

func _make_pause():
 pause_panel=ui._panel(Vector2(450,170),Vector2(700,530));pause_panel.visible=false
 ui._wood_surface(Vector2.ZERO,Vector2(700,530),pause_panel,0.78)
 ui._label("LAN MATCH PAUSED",Vector2(30,25),30,pause_panel,ui.GOLD)
 pause_status=ui._wrapped("",Vector2(32,91),Vector2(636,115),20,pause_panel,ui.LIGHT)
 resume_button=ui._wood_button("CONFIRM RESUME","play",Vector2(30,205),Vector2(640,62),func():game.lan.vote_resume(),pause_panel)
 ui._wood_button("MUSIC  [N]","music",Vector2(30,287),Vector2(310,62),func():game.toggle_music(),pause_panel)
 ui._wood_button("SOUND EFFECTS  [M]","sound",Vector2(360,287),Vector2(310,62),func():game.toggle_sound(),pause_panel)
 ui._wood_button("TOGGLE GRAPHICS QUALITY","settings",Vector2(30,367),Vector2(640,52),func():game.toggle_quality(),pause_panel)
 ui._wood_button("END LAN SESSION","close",Vector2(30,438),Vector2(640,60),back,pause_panel)

func _make_result():
 result_panel=ui._page_panel(Vector2(220,110),Vector2(1160,680));result_panel.visible=false
 ui._label("A FRAME TO REMEMBER",Vector2(310,30),30,result_panel,ui.GOLD)
 for slot in range(2):
  result_faces.append(ui._art(Vector2(185+slot*570,110),Vector2(220,220),result_panel))
  result_names.append(ui._wrapped("",Vector2(85+slot*570,350),Vector2(420,50),26,result_panel,ui.LIGHT))
 result_status=ui._wrapped("",Vector2(80,420),Vector2(1000,75),24,result_panel,ui.GOLD)
 rematch_button=ui._icon_button(" RETURN TO LOBBY","play",Vector2(80,535),Vector2(620,65),func():game.lan.rematch(),result_panel)
 ui._icon_button(" LEAVE SESSION","close",Vector2(725,535),Vector2(355,65),back,result_panel)

func focus_scope() -> Control:
 if pause_panel.visible:return pause_panel
 if result_panel.visible:return result_panel
 return panel

func _process(_dt: float):
 var lan=game.lan
 panel.visible=game.state=="menu" and ui.menu_page=="lan"
 pause_panel.visible=lan.active() and game.state=="paused"
 result_panel.visible=lan.active() and game.state=="result"
 if panel.visible:ui.front.move_child(panel,ui.front.get_child_count()-1)
 if pause_panel.visible:
  ui.move_child(pause_panel,ui.get_child_count()-1)
  pause_status.text=("Guest disconnected. Waiting for reconnection: %d seconds.\nYou can end the session below." % lan.remaining()) if lan.phase=="reconnecting" else "Both players must confirm Resume.\nHost: %s    Guest: %s" % ["Ready" if lan.resume_votes[0] else "Waiting","Ready" if lan.resume_votes[1] else "Waiting"]
  resume_button.disabled=lan.phase!="paused" or lan.resume_votes[lan.own_slot()]
 if result_panel.visible:
  ui.front.move_child(result_panel,ui.front.get_child_count()-1)
  var stamp=str([game.rules.winner,lan.profiles[0].revision if lan.profiles[0]!=null else -1,lan.profiles[1].revision if lan.profiles[1]!=null else -1,lan.rematch_votes])
  if stamp!=last_stamp:
   last_stamp=stamp
   for slot in range(2):
    result_faces[slot].texture=lan.profiles[slot].texture() if lan.profiles[slot]!=null else null
    result_names[slot].text=game.rules.names[slot]+(" · WINNER" if slot==game.rules.winner else " · GOOD GAME")
   result_status.text=game.rules.names[game.rules.winner]+" wins · "+game.rules.MODES[game.rules.mode]+"\nBoth players can return to the lobby for another frame."
  rematch_button.disabled=lan.rematch_votes[lan.own_slot()]
 retry_button.visible=lan.phase=="disconnected" and lan.remaining()>0 and not lan.resume_token.is_empty()
