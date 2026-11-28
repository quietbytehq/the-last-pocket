extends RefCounted
const VERSION=1
const AVATARS=12
const MAX_FILE_BYTES=5*1024*1024
const MAX_IMAGE_BYTES=65536
const PORTRAIT_SIZE=256
const PATH="user://profile/profile.json"
const ATLAS="res://assets/characters/players/avatars.png"
const EXTRA_ATLAS="res://assets/characters/players/avatars-muslim.png"
var nickname=""
var avatar_id=0
var custom=false
var picture=PackedByteArray()
var error=""
var revision=0

static func valid_name(value) -> bool:
 if not value is String:return false
 var text=value.strip_edges()
 if text.is_empty() or text.length()>18 or value!=text:return false
 for i in range(text.length()):
  var code=text.unicode_at(i)
  if code<32 or (code>=127 and code<=159) or code in [0x200b,0x200c,0x200d,0x200e,0x200f,0xfeff] or (code>=0x202a and code<=0x202e) or (code>=0x2066 and code<=0x2069):return false
 return true

static func clean_name(value: String) -> String:
 return value.strip_edges()

static func _be16(b: PackedByteArray,at: int) -> int:return int(b[at])*256+int(b[at+1])
static func _be32(b: PackedByteArray,at: int) -> int:return int(b[at])*16777216+int(b[at+1])*65536+int(b[at+2])*256+int(b[at+3])
static func dimensions(b: PackedByteArray) -> Vector2i:
 if b.size()>=24 and b.slice(0,8)==PackedByteArray([137,80,78,71,13,10,26,10]) and b.slice(12,16).get_string_from_ascii()=="IHDR":return Vector2i(_be32(b,16),_be32(b,20))
 if b.size()<4 or b[0]!=255 or b[1]!=216:return Vector2i.ZERO
 var at=2
 while at+3<b.size():
  if b[at]!=255:return Vector2i.ZERO
  while at<b.size() and b[at]==255:at+=1
  if at>=b.size():return Vector2i.ZERO
  var marker=int(b[at]);at+=1
  if marker in [0xd9,0xda]:break
  if marker==0x01 or (marker>=0xd0 and marker<=0xd7):continue
  if at+2>b.size():break
  var length=_be16(b,at)
  if length<2 or at+length>b.size():break
  if marker in [0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf] and length>=8:return Vector2i(_be16(b,at+5),_be16(b,at+3))
  at+=length
 return Vector2i.ZERO

static func decode(b: PackedByteArray,wire: bool=false) -> Image:
 if b.is_empty() or b.size()>(MAX_IMAGE_BYTES if wire else MAX_FILE_BYTES):return null
 var d=dimensions(b)
 var limit=PORTRAIT_SIZE if wire else 4096
 if d.x<1 or d.y<1 or d.x>limit or d.y>limit:return null
 if wire and d!=Vector2i(PORTRAIT_SIZE,PORTRAIT_SIZE):return null
 var im=Image.new()
 var status=im.load_png_from_buffer(b) if b[0]==137 else im.load_jpg_from_buffer(b)
 return im if status==OK and not im.is_empty() else null

func import_picture(path: String) -> bool:
 error=""
 if path.get_extension().to_lower() not in ["png","jpg","jpeg"]:error="Choose a PNG or JPEG picture.";return false
 var file=FileAccess.open(path,FileAccess.READ)
 if file==null:error="The picture could not be opened.";return false
 if file.get_length()>MAX_FILE_BYTES:error="Choose a picture smaller than 5 MB.";return false
 var image=decode(file.get_buffer(file.get_length()));file.close()
 if image==null:error="Invalid picture, or dimensions exceed 4096 × 4096.";return false
 var side=mini(image.get_width(),image.get_height())
 image=image.get_region(Rect2i((image.get_width()-side)/2,(image.get_height()-side)/2,side,side))
 image.resize(PORTRAIT_SIZE,PORTRAIT_SIZE,Image.INTERPOLATE_LANCZOS);image.convert(Image.FORMAT_RGB8)
 var encoded=image.save_jpg_to_buffer(0.87)
 if encoded.size()>MAX_IMAGE_BYTES:encoded=image.save_jpg_to_buffer(0.65)
 if encoded.size()>MAX_IMAGE_BYTES:error="This picture could not be reduced safely.";return false
 picture=encoded;custom=true;revision+=1
 return true

func wire_data() -> Dictionary:
 return {"name":nickname,"avatar":avatar_id,"picture":picture if custom else PackedByteArray()}

static func valid_wire(data) -> bool:
 if not data is Dictionary or data.size()!=3 or not valid_name(data.get("name")):return false
 if not data.get("avatar") is int or data.avatar<0 or data.avatar>=AVATARS:return false
 if not data.get("picture") is PackedByteArray:return false
 return data.picture.is_empty() or decode(data.picture,true)!=null

func apply_wire(data) -> bool:
 if not valid_wire(data):return false
 nickname=data.name;avatar_id=data.avatar;picture=data.picture.duplicate();custom=not picture.is_empty();revision+=1
 return true

func save_profile() -> bool:
 error=""
 if not valid_name(nickname):error="Enter a name with 1–18 visible characters.";return false
 if avatar_id<0 or avatar_id>=AVATARS:error="Choose an avatar.";return false
 if (custom or not picture.is_empty()) and decode(picture,true)==null:error="Choose a valid portrait.";return false
 var folder=ProjectSettings.globalize_path("user://profile")
 if DirAccess.make_dir_recursive_absolute(folder)!=OK:error="The profile folder could not be created.";return false
 var image_name=""
 if not picture.is_empty():
  image_name="avatar-"+picture.hex_encode().sha256_text()+".jpg"
  var image_file=FileAccess.open("user://profile/"+image_name,FileAccess.WRITE)
  if image_file==null:error="The picture could not be saved.";return false
  image_file.store_buffer(picture);image_file.flush();image_file.close()
 var config={"version":VERSION,"nickname":nickname,"avatar":avatar_id,"image":image_name,"custom":custom}
 var file=FileAccess.open(PATH+".tmp",FileAccess.WRITE)
 if file==null:error="The profile could not be saved.";return false
 file.store_string(JSON.stringify(config));file.flush();file.close()
 if DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH+".tmp"),ProjectSettings.globalize_path(PATH))!=OK:error="The existing profile was kept; saving failed.";return false
 # Only managed portraits are cleaned up, after the profile commits successfully.
 var dir=DirAccess.open(folder)
 if dir!=null:
  for name in dir.get_files():
   if name.length()==75 and name.begins_with("avatar-") and name.ends_with(".jpg") and name!=image_name and name.substr(7,64).is_valid_hex_number(false):dir.remove(name)
 return true

func load_profile() -> bool:
 if not FileAccess.file_exists(PATH):return false
 var f=FileAccess.open(PATH,FileAccess.READ)
 if f==null or f.get_length()>4096:return false
 var data=JSON.parse_string(f.get_as_text());f.close()
 if not data is Dictionary or data.get("version")!=VERSION or not valid_name(data.get("nickname")):return false
 if not data.get("avatar") is float and not data.get("avatar") is int:return false
 var id=int(data.avatar)
 if id<0 or id>=AVATARS or float(id)!=float(data.avatar):return false
 nickname=data.nickname;avatar_id=id;custom=false;picture=PackedByteArray()
 var name=data.get("image","")
 if name is String and name.length()==75 and name.begins_with("avatar-") and name.ends_with(".jpg") and name==name.get_file():
  var file=FileAccess.open("user://profile/"+name,FileAccess.READ)
  if file!=null and file.get_length()<=MAX_IMAGE_BYTES:
   var bytes=file.get_buffer(file.get_length())
   if decode(bytes,true)!=null:picture=bytes;custom=data.get("custom",true)==true
 revision+=1
 return true

func texture() -> Texture2D:
 if custom:
  var image=decode(picture,true)
  if image!=null:return ImageTexture.create_from_image(image)
 var path=ATLAS if avatar_id<8 else EXTRA_ATLAS
 if not ResourceLoader.exists(path):return null
 var atlas=load(path) as Texture2D
 var columns=4 if avatar_id<8 else 2
 var index=avatar_id if avatar_id<8 else avatar_id-8
 var cell=Vector2(atlas.get_width()/float(columns),atlas.get_height()/2.0)
 var side=minf(cell.x,cell.y)-4
 var result=AtlasTexture.new();result.atlas=atlas;result.filter_clip=true
 result.region=Rect2(Vector2(index%columns,index/columns)*cell+(cell-Vector2.ONE*side)*0.5,Vector2.ONE*side)
 return result
