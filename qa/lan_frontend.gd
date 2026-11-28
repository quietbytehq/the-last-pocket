extends SceneTree
var game
var checks=0
var failures=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func frames(count: int):
 for i in range(count):await process_frame;await RenderingServer.frame_post_draw
func click(button: Button):
 var point=button.get_global_rect().get_center()
 for pressed in [true,false]:
  var event=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event,true)
func capture(name: String):
 await frames(8);root.get_texture().get_image().save_png("res://qa/"+name+".png")
func run():
 game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
 game.set_process(false);game.set_physics_process(false);game.sound_enabled=false
 game.profile.nickname="";game.ui.show_hub();await frames(5)
 check(game.ui.menu_page=="profile" and game.profile_ui.required,"First visit requires player profile")
 check(game.profile_ui.buttons.size()==12,"Twelve original avatars are available")
 game.profile_ui.name_field.text="CLUB ACE";click(game.profile_ui.buttons[8]);await frames(2)
 check(game.profile_ui.draft.avatar_id==8,"Mouse selects added hijab portrait")
 await capture("lan-profile")
 click(game.profile_ui.save_button);await frames(4)
 check(game.profile.nickname=="CLUB ACE" and game.ui.menu_page=="hub","Profile save opens main menu")
 var loaded=game.Profile.new();check(loaded.load_profile() and loaded.avatar_id==8,"Player profile persists")
 await capture("lan-main-menu")
 var load_buttons=0;var old_wording=false
 for button in game.ui.find_children("*","Button",true,false):
  old_wording=old_wording or "LOAD TOURNAMENT" in button.text.to_upper()
  if button.text.strip_edges().to_upper()=="LOAD SAVED GAME":load_buttons+=1
 check(not old_wording,"Old load wording removed")
 check(load_buttons==3,"Main menu, AI entry and pause offer Load Saved Game")
 game.ui.show_saves("load")
 check(game.ui.save_heading.text=="LOAD SAVED GAME","Save picker heading matches menu")
 game.ui.save_panel.hide();game.ui.show_hub()
 game.profile_ui.open();game.profile_ui.name_field.text="UNSAVED";game.profile_ui.cancel();check(game.profile.nickname=="CLUB ACE","Cancel keeps saved profile")
 game.lan_ui.open();await frames(4)
 check(game.ui.menu_page=="lan" and game.lan_ui.panel.visible,"LAN entry appears within club design")
 await capture("lan-host-join")
 var calls=[];game.browser_opener=func(url):calls.append(url);return OK
 game.open_global_scores();check(calls==["https://lastpocket.quietbytehq.uk"],"Global score opens exact default-browser target")
 game.browser_opener=func(_url):return ERR_CANT_FORK
 check(game.open_global_scores()==ERR_CANT_FORK,"Browser launch failure is handled")
 var dialogs=game.ui.find_children("*","AcceptDialog",true,false)
 check(not dialogs.is_empty(),"Browser error provides visible link")
 for dialog in dialogs:dialog.queue_free()
 if "--real-browser" in OS.get_cmdline_user_args():
  game.browser_opener=game.browser.open_url
  var opened=[];game.browser.opened.connect(func():opened.append(true))
  game.ui.show_board();await frames(4)
  for button in game.ui.board_panel.find_children("*","Button",true,false):
   if button.text.strip_edges()=="GLOBAL TOP 100":click(button)
  for i in range(600):
   if not opened.is_empty():break
   await process_frame
  check(not opened.is_empty(),"Real Global Top 100 click accepted by desktop browser service")
 game.start_local(0);game.rules.names=["CLUB ACE","LOCAL FRIEND"];await frames(4)
 check(game.table.ball_nodes.size()==16 and game.ui.profile_images[0].texture!=null,"Local gameplay retains profiles and table")
 print("LAN FRONTEND: ",checks," checks, ",failures," failures")
 await game.prepare_to_close();game.queue_free();await process_frame;quit(0 if failures==0 else 1)
