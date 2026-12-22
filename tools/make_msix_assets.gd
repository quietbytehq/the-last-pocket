extends SceneTree
## Regenerates the Microsoft Store tile images in packaging/msix/Assets from
## the chosen app icon. Run: godot --headless --path . --script tools/make_msix_assets.gd
const SOURCE="res://assets/ui/icon.png"
const OUT="res://packaging/msix/Assets"
const SQUARE={
 "StoreLogo.png":50,"StoreLogo.scale-200.png":100,
 "Square44x44Logo.png":44,"Square44x44Logo.scale-200.png":88,
 "Square150x150Logo.png":150,"Square150x150Logo.scale-200.png":300,
}
const TARGET_SIZES=[16,24,32,48,256]
const WIDE={"Wide310x150Logo.png":Vector2i(310,150),"Wide310x150Logo.scale-200.png":Vector2i(620,300)}
func scaled(icon: Image,size: int) -> Image:
 var copy: Image=icon.duplicate();copy.resize(size,size,Image.INTERPOLATE_LANCZOS);return copy
func save(image: Image,name: String):
 var path=ProjectSettings.globalize_path(OUT).path_join(name)
 if image.save_png(path)!=OK:push_error("Could not write "+path);quit(1)
 print(name," ",image.get_width(),"x",image.get_height())
func _initialize():
 var icon=Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
 if icon==null or icon.get_width()!=icon.get_height():push_error("Square source icon missing");quit(1);return
 icon.convert(Image.FORMAT_RGBA8)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
 for name in SQUARE:save(scaled(icon,SQUARE[name]),name)
 for size in TARGET_SIZES:
  save(scaled(icon,size),"Square44x44Logo.targetsize-%d.png" % size)
  save(scaled(icon,size),"Square44x44Logo.targetsize-%d_altform-unplated.png" % size)
 # Wide tile: the square icon centred on the icon's own border colour.
 var edge: Color=icon.get_pixel(4,4)
 for name in WIDE:
  var size: Vector2i=WIDE[name]
  var canvas=Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8);canvas.fill(edge)
  var art=scaled(icon,size.y)
  canvas.blit_rect(art,Rect2i(0,0,size.y,size.y),Vector2i((size.x-size.y)/2,0))
  save(canvas,name)
 quit(0)
