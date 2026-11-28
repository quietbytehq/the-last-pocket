extends RefCounted
## Presentation masks leave the original artwork untouched. Ink contours protect
## light clothing while edge-connected flat/checker backgrounds become transparent.
const SHADER=preload("res://shaders/portrait_blend.gdshader")
const REVISION=1
const BANK_PATH="res://assets/characters/portrait_mattes.res"
var cache={}
var checked_sources={}
var bank=load(BANK_PATH) if ResourceLoader.exists(BANK_PATH) else null

static func key_for(portrait: AtlasTexture) -> String:
 return (portrait.atlas.resource_path if not portrait.atlas.resource_path.is_empty() else str(portrait.atlas.get_instance_id()))+str(portrait.region)

func material_for(portrait: AtlasTexture) -> ShaderMaterial:
 var key=key_for(portrait)
 if cache.has(key):return cache[key]
 var mask: Texture2D
 if _bank_matches(portrait.atlas.resource_path) and bank.masks.has(key):mask=bank.masks[key]
 else:mask=_make_mask(portrait)
 var material=ShaderMaterial.new();material.shader=SHADER
 material.set_shader_parameter("background_mask",mask)
 var size=portrait.atlas.get_size()
 material.set_shader_parameter("atlas_region",Vector4(portrait.region.position.x/size.x,portrait.region.position.y/size.y,portrait.region.size.x/size.x,portrait.region.size.y/size.y))
 cache[key]=material
 return material

func _bank_matches(path: String) -> bool:
 if bank==null or bank.revision!=REVISION or path.is_empty():return false
 if not OS.has_feature("editor"):return true
 if not checked_sources.has(path):checked_sources[path]=bank.source_hashes.get(path,"")==FileAccess.get_sha256(path)
 return checked_sources[path]

func _make_mask(portrait: AtlasTexture) -> Texture2D:
 var original=portrait.atlas.get_image()
 if original.is_compressed():original.decompress()
 var source=original.get_region(Rect2i(portrait.region))
 var width=source.get_width()
 var height=maxi(1,roundi(width*source.get_height()/float(source.get_width())))
 source.resize(width,height,Image.INTERPOLATE_NEAREST)
 var corner=source.get_pixel(0,0)
 var checker_background=corner.v>0.6 and maxf(corner.r,maxf(corner.g,corner.b))-minf(corner.r,minf(corner.g,corner.b))<0.025
 var eligible=PackedByteArray();eligible.resize(width*height)
 var contour=BitMap.new();contour.create(Vector2i(width,height))
 for y in range(height):
  for x in range(width):
   var c=source.get_pixel(x,y)
   var high=maxf(c.r,maxf(c.g,c.b));var low=minf(c.r,minf(c.g,c.b))
   var chroma=high-low
   # Dark ink and saturated skin/fabric are barriers, even beside pale backgrounds.
   var dark_teal=high>0.045 and high<0.24 and c.h>=0.34 and c.h<=0.56 and c.s<0.65
   eligible[y*width+x]=1 if c.a<0.1 or dark_teal or (high>0.16 and ((high<0.72 and chroma<0.45) or (high>0.48 and chroma<0.085))) else 0
   contour.set_bit(x,y,not eligible[y*width+x])
 # Close small gaps in printed ink before the flood; otherwise pale hair,
 # spectacle lenses and shirts can connect to the background through tiny gaps.
 var bounds=Rect2i(0,0,width,height)
 contour.grow_mask(2,bounds)
 for y in range(height):
  for x in range(width):eligible[y*width+x]=0 if contour.get_bit(x,y) else 1
 var cleared=PackedByteArray();cleared.resize(width*height)
 var queue=PackedInt32Array();queue.resize(width*height)
 var tail=0
 for fraction in [0.0,0.2,0.5,0.8]:
  var y=mini(height-1,int(fraction*height))
  for x in [0,width-1]:
   var index=y*width+x
   if eligible[index] and not cleared[index]:cleared[index]=1;queue[tail]=index;tail+=1
 # Printed checker patterns can also be enclosed between an arm and torso.
 # Seed only neutral, bright, varying patches without any dark ink or warm fabric.
 if checker_background:
  for y in range(3,height-3,6):
   for x in range(3,width-3,6):
    var index=y*width+x
    if not eligible[index] or cleared[index]:continue
    var low=1.0;var high=0.0;var neutral=true
    for dy in [-3,0,3]:
     for dx in [-3,0,3]:
      var c=source.get_pixel(x+dx,y+dy)
      var bright=maxf(c.r,maxf(c.g,c.b));var dark=minf(c.r,minf(c.g,c.b))
      low=minf(low,dark);high=maxf(high,bright)
      if bright-dark>0.025:neutral=false
    if neutral and low>0.45 and high-low>0.12:
     cleared[index]=1;queue[tail]=index;tail+=1
 var head=0
 while head<tail:
  var index=queue[head];head+=1
  var x=index%width;var y=index/width
  for next in [index-1 if x>0 else -1,index+1 if x<width-1 else -1,index-width if y>0 else -1,index+width if y<height-1 else -1]:
   if next>=0 and eligible[next] and not cleared[next]:
    cleared[next]=1;queue[tail]=next;tail+=1
 var silhouette=BitMap.new();silhouette.create(Vector2i(width,height))
 for y in range(height):
  for x in range(width):silhouette.set_bit(x,y,not cleared[y*width+x])
 silhouette.grow_mask(-2,bounds)
 _remove_small_islands(silhouette,width,height)
 return ImageTexture.create_from_image(silhouette.convert_to_image())

func _remove_small_islands(mask: BitMap,width: int,height: int):
 var seen=PackedByteArray();seen.resize(width*height)
 var queue=PackedInt32Array();queue.resize(width*height)
 for start in range(width*height):
  if seen[start] or not mask.get_bit(start%width,start/width):continue
  var head=0;var tail=1;queue[0]=start;seen[start]=1
  while head<tail:
   var index=queue[head];head+=1
   var x=index%width;var y=index/width
   for next in [index-1 if x>0 else -1,index+1 if x<width-1 else -1,index-width if y>0 else -1,index+width if y<height-1 else -1]:
    if next>=0 and not seen[next] and mask.get_bit(next%width,next/width):
     seen[next]=1;queue[tail]=next;tail+=1
  if tail<16:
   for index in range(tail):mask.set_bit(queue[index]%width,queue[index]/width,false)
