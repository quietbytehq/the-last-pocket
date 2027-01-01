extends SceneTree
## Guards the Microsoft Store package inputs: Partner Center identity, the
## capability list, the version rule and the tile images the manifest names.
const MANIFEST="res://packaging/msix/AppxManifest.xml"
const ASSETS="res://packaging/msix/Assets"
var checks=0
var failures=0
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func image_size(name: String) -> Vector2i:
 var image=Image.load_from_file(ProjectSettings.globalize_path(ASSETS).path_join(name))
 return Vector2i(image.get_width(),image.get_height()) if image!=null else Vector2i.ZERO
func _initialize():
 var identity={};var visual={};var tile={};var application={};var capabilities=[];var texts={};var family={}
 var parser=XMLParser.new()
 check(parser.open(ProjectSettings.globalize_path(MANIFEST))==OK,"Manifest opens")
 var element=""
 while parser.read()==OK:
  if parser.get_node_type()==XMLParser.NODE_ELEMENT:
   element=parser.get_node_name()
   var attributes={}
   for i in range(parser.get_attribute_count()):attributes[parser.get_attribute_name(i)]=parser.get_attribute_value(i)
   match element:
    "Identity":identity=attributes
    "uap:VisualElements":visual=attributes
    "uap:DefaultTile":tile=attributes
    "Application":application=attributes
    "TargetDeviceFamily":family=attributes
    "Capability","rescap:Capability","uap:Capability","DeviceCapability":capabilities.append(element+"="+attributes.get("Name",""))
  elif parser.get_node_type()==XMLParser.NODE_TEXT and not parser.get_node_data().strip_edges().is_empty():
   texts[element]=parser.get_node_data().strip_edges()
 check(identity.get("Name")=="QuietByteHQ.LastPocket","Identity name matches Partner Center")
 check(identity.get("Publisher")=="CN=68A22DCF-856A-47F9-BCC7-AE6402326712","Identity publisher matches Partner Center")
 check(identity.get("ProcessorArchitecture")=="x64","Package is x64 like the Windows export")
 check(identity.get("Version")=="0.0.0.0","Template keeps the version placeholder the build script replaces")
 check(texts.get("DisplayName")=="Last Pocket","Package display name matches the reserved Store game name")
 check(visual.get("DisplayName")=="The Last Pocket","Start-menu name keeps the in-game title")
 check(texts.get("PublisherDisplayName")=="QuietByteHQ","Publisher display name")
 check(application.get("Executable")=="TheLastPocket.exe" and application.get("EntryPoint")=="Windows.FullTrustApplication","Entry point is the game executable as a full-trust desktop app")
 check(family.get("Name")=="Windows.Desktop","Desktop only")
 capabilities.sort()
 check(capabilities==["Capability=internetClient","Capability=privateNetworkClientServer","rescap:Capability=runFullTrust"],"Exactly the three declared capabilities: "+str(capabilities))
 # Each declared network capability must still correspond to code that uses it.
 var online=FileAccess.get_file_as_string("res://scripts/online.gd")
 var session=FileAccess.get_file_as_string("res://scripts/lan/session.gd")
 var discovery=FileAccess.get_file_as_string("res://scripts/lan/discovery.gd")
 check("HTTPRequest" in online and "https://" in online,"internetClient: optional score submission exists")
 check("create_server" in session and "create_client" in session and "set_broadcast_enabled" in discovery,"privateNetworkClientServer: LAN host, join and discovery exist")
 var version=str(ProjectSettings.get_setting("application/config/version",""))
 var parts=version.split(".")
 check(parts.size()==3,"Game version has three parts so the package version is <version>.0")
 for part in parts:check(part.is_valid_int() and int(part)>=0 and int(part)<=65535,"Version part fits an MSIX version field")
 var presets=FileAccess.get_file_as_string("res://export_presets.cfg")
 check('application/product_version="%s.0"' % version in presets,"Windows export version matches the package version")
 check(texts.get("Logo")=="Assets\\StoreLogo.png","Store logo path")
 check(visual.get("Square150x150Logo")=="Assets\\Square150x150Logo.png" and visual.get("Square44x44Logo")=="Assets\\Square44x44Logo.png" and tile.get("Wide310x150Logo")=="Assets\\Wide310x150Logo.png","Tile paths")
 var expected={"StoreLogo.png":Vector2i(50,50),"StoreLogo.scale-200.png":Vector2i(100,100),"Square44x44Logo.png":Vector2i(44,44),"Square44x44Logo.scale-200.png":Vector2i(88,88),"Square150x150Logo.png":Vector2i(150,150),"Square150x150Logo.scale-200.png":Vector2i(300,300),"Wide310x150Logo.png":Vector2i(310,150),"Wide310x150Logo.scale-200.png":Vector2i(620,300)}
 for size in [16,24,32,48,256]:
  expected["Square44x44Logo.targetsize-%d.png" % size]=Vector2i(size,size)
  expected["Square44x44Logo.targetsize-%d_altform-unplated.png" % size]=Vector2i(size,size)
 for name in expected:check(image_size(name)==expected[name],"%s is %s" % [name,str(expected[name])])
 var listed=DirAccess.get_files_at(ProjectSettings.globalize_path(ASSETS))
 check(listed.size()==expected.size(),"No unexpected files among the tile images")
 check(FileAccess.file_exists("res://packaging/.gdignore"),"Packaging inputs stay out of the game's exported resources")
 print("MSIX PACKAGE: ",checks," checks, ",failures," failures")
 quit(0 if failures==0 else 1)
