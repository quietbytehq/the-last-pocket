extends Node
const Profile=preload("res://scripts/player_profile.gd")
var game
var ui
var panel: Panel
var name_field: LineEdit
var preview: TextureRect
var status: Label
var save_button: Button
var back_button: Button
var custom_button: Button
var buttons=[]
var draft
var required=false
var dialog: FileDialog
var return_page="hub"

func _ready():
 panel=ui._page_panel(Vector2(280,44),Vector2(1040,810));panel.visible=false
 ui._label("YOUR PLAYER PROFILE",Vector2(34,24),32,panel,ui.GOLD)
 ui._wrapped("Stored on this computer. Hosting makes your name and portrait visible to nearby LAN players.",Vector2(36,75),Vector2(945,50),18,panel,ui.DIM)
 ui._label("NICKNAME",Vector2(36,140),15,panel,ui.GOLD)
 name_field=LineEdit.new();name_field.position=Vector2(34,170);name_field.size=Vector2(610,50);name_field.max_length=18;panel.add_child(name_field)
 preview=ui._art(Vector2(760,135),Vector2(210,210),panel)
 ui._label("CHOOSE YOUR PORTRAIT",Vector2(36,250),15,panel,ui.GOLD)
 for id in range(Profile.AVATARS):
  var index=id
  var p=Profile.new();p.avatar_id=id
  var button=ui._button("",Vector2(36+(id%6)*106,282+(id/6)*153),Vector2(100,132),func():select_builtin(index),panel)
  button.icon=p.texture();button.expand_icon=true;button.add_theme_constant_override("icon_max_width",92);button.tooltip_text="Portrait %d" % (id+1)
  buttons.append(button)
 ui._icon_button(" UPLOAD CUSTOM PICTURE","players",Vector2(722,385),Vector2(280,58),choose_picture,panel)
 ui._wrapped("PNG or JPEG · Up to 5 MB\nCropped to a square copy.\nYour original is never changed.",Vector2(730,459),Vector2(265,90),17,panel,ui.DIM)
 custom_button=ui._icon_button(" USE MY PHOTO","players",Vector2(722,560),Vector2(280,44),func():draft.custom=true;_refresh(),panel)
 status=ui._wrapped("",Vector2(36,620),Vector2(965,70),18,panel,ui.GOLD)
 save_button=ui._icon_button(" SAVE PROFILE","save",Vector2(36,717),Vector2(600,55),save,panel)
 back_button=ui._icon_button(" CANCEL","back",Vector2(664,717),Vector2(338,55),cancel,panel)
 dialog=FileDialog.new();dialog.title="Choose your player portrait";dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;dialog.access=FileDialog.ACCESS_FILESYSTEM
 dialog.filters=PackedStringArray(["*.png ; PNG images","*.jpg, *.jpeg ; JPEG images"]);dialog.use_native_dialog=true;dialog.file_selected.connect(import_picture);ui.add_child(dialog)

func open(first_time: bool=false):
 if game.lan!=null and game.lan.phase not in ["idle","disconnected"]:return
 required=first_time;return_page=ui.menu_page if ui.menu_page!="profile" else "hub"
 draft=Profile.new();draft.nickname=game.profile.nickname;draft.avatar_id=game.profile.avatar_id;draft.picture=game.profile.picture.duplicate();draft.custom=game.profile.custom
 name_field.text=draft.nickname;status.text="Choose a nickname and portrait to begin." if required else "Update your name or portrait."
 back_button.text="QUIT" if required else "CANCEL";game.state="menu";ui.menu_page="profile";_refresh();name_field.grab_focus()

func _refresh():
 preview.texture=draft.texture()
 custom_button.disabled=draft.picture.is_empty()
 for id in range(buttons.size()):
  buttons[id].add_theme_stylebox_override("normal",ui._style(Color("234c50") if id==draft.avatar_id and not draft.custom else Color("122b30"),ui.GOLD if id==draft.avatar_id and not draft.custom else Color("426369"),12))

func select_builtin(id: int):
 draft.avatar_id=id;draft.custom=false;draft.revision+=1;status.text="Portrait selected.";_refresh()

func choose_picture():dialog.popup_centered_ratio(0.75)
func import_picture(path: String):
 if draft.import_picture(path):status.text="Your picture is ready. Save Profile to keep this copy.";_refresh()
 else:status.text=draft.error

func save():
 draft.nickname=Profile.clean_name(name_field.text)
 if not draft.save_profile():status.text=draft.error;return
 game.profile.nickname=draft.nickname;game.profile.avatar_id=draft.avatar_id;game.profile.custom=draft.custom;game.profile.picture=draft.picture.duplicate();game.profile.revision+=1
 ui.name_one.text=game.profile.nickname;ui.ai_name.text=game.profile.nickname
 game._play_sound("ui_confirm",0.4);required=false;ui.menu_page=return_page;ui.profile_stamp=""

func cancel():
 if required:game.quit_game()
 else:ui.menu_page=return_page

func handle_back():cancel()
func _process(_dt: float):
 panel.visible=game.state=="menu" and ui.menu_page=="profile"
 if panel.visible:ui.front.move_child(panel,ui.front.get_child_count()-1)
