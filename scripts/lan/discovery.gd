extends Node
signal changed
const MAGIC="quietbyte-last-pocket-lan"
const DEFAULT_PORT=28773
const MAX_PACKET=1200
var socket: PacketPeerUDP
var interface_sockets=[]
var port=DEFAULT_PORT
var advertising={}
var sessions={}
var error=""
var broadcast_address="255.255.255.255"
var clock=0.0
var reply_at={}

func start(discovery_port: int=DEFAULT_PORT,hosting: bool=false) -> bool:
 stop();error=""
 if discovery_port<1024 or discovery_port>65535:error="Choose a discovery port between 1024 and 65535.";return false
 port=discovery_port;socket=PacketPeerUDP.new()
 var code=socket.bind(port if hosting else 0,"*",65536)
 if code!=OK:
  error="Automatic discovery is unavailable. Use the host's IP address instead."
  socket.close();socket=null;return false
 socket.set_broadcast_enabled(true)
 if not hosting and broadcast_address=="255.255.255.255":
  for ip in IP.get_local_addresses():
   if interface_sockets.size()>=8:break
   if not ip.is_valid_ip_address() or ":" in ip or ip.begins_with("127."):continue
   var extra=PacketPeerUDP.new()
   if extra.bind(0,ip,65536)==OK:
    extra.set_broadcast_enabled(true);interface_sockets.append(extra)
   else:extra.close()
 refresh();return true

func stop():
 if socket!=null:socket.close()
 for extra in interface_sockets:extra.close()
 interface_sockets.clear()
 socket=null;advertising={};sessions.clear();reply_at.clear();clock=0

func advertise(info: Dictionary):
 advertising=info.duplicate(true)
 advertising.magic=MAGIC;advertising.kind="session"
 clock=2.0

func refresh():
 sessions.clear();changed.emit()
 _send({"magic":MAGIC,"kind":"query"},broadcast_address,port)

func _send(data: Dictionary,address: String,target: int):
 if socket==null:return
 var packet=JSON.stringify(data).to_utf8_buffer()
 if packet.size()>MAX_PACKET:return
 socket.set_dest_address(address,target);socket.put_packet(packet)
 if data.get("kind")=="query" and address==broadcast_address:
  for extra in interface_sockets:
   extra.set_dest_address(address,target);extra.put_packet(packet)

func _process(dt: float):
 if socket==null:return
 clock+=dt
 if clock>=1.0:
  clock=0
  if not advertising.is_empty():_send(advertising,broadcast_address,port)
  else:_send({"magic":MAGIC,"kind":"query"},broadcast_address,port)
 var now=Time.get_ticks_msec()
 var count=0
 for receiver in [socket]+interface_sockets:
  while receiver.get_available_packet_count()>0 and count<32:
   count+=1
   var bytes=receiver.get_packet();var address=receiver.get_packet_ip();var source_port=receiver.get_packet_port()
   if bytes.size()>MAX_PACKET:continue
   var data=JSON.parse_string(bytes.get_string_from_utf8())
   if not data is Dictionary or data.get("magic")!=MAGIC:continue
   if data.get("kind")=="query":
    if not advertising.is_empty() and now-int(reply_at.get(address,0))>300:
     if reply_at.size()>64:reply_at.clear()
     reply_at[address]=now;_send(advertising,address,source_port)
    continue
   if not valid_advert(data):continue
   if data.id==advertising.get("id",""):continue
   var key=address+":"+str(int(data.port))
   if sessions.size()>=64 and not sessions.has(key):continue
   data.address=address;data.port=int(data.port);data.avatar=int(data.avatar);data.seen=now
   sessions[key]=data;changed.emit()
 var stale=[]
 for key in sessions:
  if now-int(sessions[key].seen)>4500:stale.append(key)
 for key in stale:sessions.erase(key)
 if not stale.is_empty():changed.emit()

static func valid_advert(data) -> bool:
 if not data is Dictionary:return false
 for field in ["id","name","host","version","thumb"]:
  if not data.get(field) is String:return false
 if data.id.length()!=32 or data.name.is_empty() or data.name.length()>32 or not preload("res://scripts/player_profile.gd").valid_name(data.host):return false
 if data.version.length()>24 or data.thumb.length()>936 or not data.get("full") is bool:return false
 for field in ["port","avatar","protocol"]:
  if not (data.get(field) is int or data.get(field) is float) or not is_finite(data[field]) or float(int(data[field]))!=float(data[field]):return false
 return data.port>=1024 and data.port<=65535 and data.avatar>=0 and data.avatar<preload("res://scripts/player_profile.gd").AVATARS and data.protocol==1

static func thumbnail(profile) -> String:
 if not profile.custom:return ""
 var image=preload("res://scripts/player_profile.gd").decode(profile.picture,true)
 if image==null:return ""
 image.resize(24,24,Image.INTERPOLATE_BILINEAR)
 var bytes=image.save_jpg_to_buffer(0.35)
 return Marshalls.raw_to_base64(bytes) if bytes.size()<=700 else ""

static func texture(data: Dictionary) -> Texture2D:
 var Profile=preload("res://scripts/player_profile.gd")
 if data.get("thumb","") is String and data.thumb.length()<=936 and not data.thumb.is_empty():
  var bytes=Marshalls.base64_to_raw(data.thumb)
  var size=Profile.dimensions(bytes)
  if bytes.size()<=700 and size.x>0 and size.y>0 and size.x<=48 and size.y<=48:
   var image=Profile.decode(bytes)
   if image!=null:return ImageTexture.create_from_image(image)
 var profile=Profile.new();profile.avatar_id=int(data.get("avatar",0));return profile.texture()

func _exit_tree():stop()
