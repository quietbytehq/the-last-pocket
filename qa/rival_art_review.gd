extends SceneTree
var game
func _initialize():call_deferred("run")
func frames(count: int):
 for i in range(count):await process_frame;await RenderingServer.frame_post_draw
func capture(name: String):
 await frames(8);root.get_texture().get_image().save_png("res://qa/"+name+".png")
func run():
 game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
 game.set_process(false);game.set_physics_process(false);game.sound_enabled=false
 game.state="title";game.ui._front_update();await capture("rival-title-revised")
 game.campaign.start_tournament("ART REVIEW")
 for tier in range(4):
  game.campaign.rival_index=tier*12;game.campaign.wins=tier*12
  game.state="intro";game.ui.show_intro();await capture("rival-intro-"+str(tier))
  game.state="result";game.rules.winner=0;game.campaign.last_won=true;game.ui.show_result();await capture("rival-defeat-"+str(tier))
 var layer=CanvasLayer.new();layer.layer=100;root.add_child(layer)
 var panel=ColorRect.new();panel.color=Color("102329");panel.size=Vector2(1600,900);layer.add_child(panel)
 for rival in game.campaign.roster:
  var id=int(rival.id);var pos=Vector2(6+(id%8)*199,6+(id/8)*149)
  var face=TextureRect.new();face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  face.texture=game.ui._face(rival);face.position=pos+Vector2(47,0)
  face.size=Vector2(106,106);panel.add_child(face)
  var name_label=Label.new();name_label.text=rival.name;name_label.position=pos+Vector2(0,107)
  name_label.size=Vector2(196,36);name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  name_label.add_theme_font_size_override("font_size",16);panel.add_child(name_label)
 await capture("rival-faces-revised")
 print("ART REVIEW: 48 HUD faces, title, four introduction and four defeat cards rendered")
 await game.prepare_to_close();game.queue_free();await process_frame;quit()
