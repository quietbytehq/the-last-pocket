extends SceneTree
func _initialize():call_deferred("run")
func run():
 var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
 game.set_process(false);game.set_physics_process(false);game.sound_enabled=false
 var viewport=SubViewport.new();viewport.size=Vector2i(2048,2048);viewport.transparent_bg=false;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
 var background=ColorRect.new();background.size=Vector2(2048,2048);background.color=Color("100e0a");viewport.add_child(background)
 for outcome in ["","win","loss"]:
  var cells=[]
  for rival in game.campaign.roster:
   var id=int(rival.id);var origin=Vector2((id%8)*256,(id/8)*341)
   var picture=TextureRect.new();picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.position=origin+Vector2(8,5);picture.size=Vector2(240,306);picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
   picture.texture=game.ui._portrait(rival,outcome);picture.material=game.ui.portrait_blend.material_for(picture.texture);viewport.add_child(picture);cells.append(picture)
   var label=Label.new();label.text=rival.name;label.position=origin+Vector2(2,313);label.size=Vector2(252,25);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.add_theme_font_size_override("font_size",15);viewport.add_child(label);cells.append(label)
  for i in range(5):await process_frame;await RenderingServer.frame_post_draw
  viewport.get_texture().get_image().save_png("res://qa/portrait-blend-"+(outcome if not outcome.is_empty() else "intro")+".png")
  for cell in cells:cell.queue_free()
  await process_frame
 print("PORTRAIT GALLERY: rendered all 144 introduction/win/loss portraits")
 await game.prepare_to_close();game.queue_free();await process_frame;quit()
