extends RefCounted
const Physics=preload("res://scripts/physics.gd")
const Rules=preload("res://scripts/rules.gd")
const MAGIC=0x544c5031
const MAX_PACKET=1200
const FIELDS=["mode","player","names","scores","groups","winner","ball_in_hand","baulk_only","free_shot","break_shot","phase","nominated","clearance","called_ball","called_pocket","target","message","match_over","consecutive_fouls"]
var frames=[]

static func capture(game,epoch: int,sequence: int,turn: int) -> Dictionary:
 var rule_data={}
 for field in FIELDS:
  var value=game.rules.get(field);rule_data[field]=value.duplicate(true) if value is Array else value
 return {"epoch":epoch,"sequence":sequence,"turn":turn,"state":game.state,"pause_origin":game.pause_origin,"rules":rule_data,"balls":game.sim.balls.duplicate(true),"collected":game.pocketed_by.duplicate(true),"view":{"aim":game.aim,"power":game.power,"spin":game.spin,"placement":game.placements,"locked":game.aim_locked}}

static func valid_view(data) -> bool:
 if not data is Dictionary or data.size()!=5:return false
 for field in ["aim","spin","placement"]:
  if not data.get(field) is Vector2 or not data[field].is_finite():return false
 return data.aim.length()>0.9 and data.aim.length()<1.1 and data.spin.length()<=1.001 and data.placement.length()<4 and (data.get("power") is float or data.get("power") is int) and is_finite(data.power) and data.power>=0 and data.power<=1 and data.get("locked") is bool

static func valid_ball(ball,sim) -> bool:
 if not ball is Dictionary or not ball.get("id") is int or sim.ball(ball.get("id",-1)).is_empty():return false
 for field in ["p","v","spin"]:
  if not ball.get(field) is Vector2 or not ball[field].is_finite():return false
 if absf(ball.p.x)>sim.half_size.x+0.2 or absf(ball.p.y)>sim.half_size.y+0.2 or ball.v.length()>12 or ball.spin.length()>1.5:return false
 return ball.get("q") is Quaternion and ball.q.is_finite() and absf(ball.q.length_squared()-1.0)<0.01 and ball.get("active") is bool and ball.get("pocket") is int and ball.pocket>=-1 and ball.pocket<=5 and (ball.get("fall") is float or ball.get("fall") is int) and is_finite(ball.fall) and ball.fall>=0 and ball.fall<=1

static func valid_snapshot(data) -> bool:
 if not data is Dictionary:return false
 for field in ["epoch","sequence","turn"]:
  if not data.get(field) is int or data[field]<0 or data[field]>0xffffffff:return false
 if data.get("state") not in ["aim","rolling","paused","result"] or data.get("pause_origin") not in ["aim","rolling"]:return false
 var rules=data.get("rules")
 if not rules is Dictionary or rules.size()!=FIELDS.size():return false
 if not rules.get("mode") is int or rules.mode<0 or rules.mode>8:return false
 var sim=Physics.new();var referee=Rules.new();referee.configure(rules.mode,sim)
 if rules.get("player") not in [0,1] or rules.get("winner") not in [-1,0,1]:return false
 for field in ["names","scores","groups","consecutive_fouls"]:
  if not rules.get(field) is Array or rules[field].size()!=2:return false
 for i in range(2):
  if not preload("res://scripts/player_profile.gd").valid_name(rules.names[i]):return false
  if not rules.scores[i] is int or absi(rules.scores[i])>100000:return false
  if not rules.groups[i] is int or rules.groups[i] not in [-1,0,1]:return false
  if not rules.consecutive_fouls[i] is int or rules.consecutive_fouls[i]<0 or rules.consecutive_fouls[i]>3:return false
 for field in ["ball_in_hand","baulk_only","free_shot","break_shot","match_over"]:
  if not rules.get(field) is bool:return false
 for field in ["nominated","clearance","called_ball","called_pocket","target"]:
  if not rules.get(field) is int:return false
 if rules.nominated<2 or rules.nominated>7 or rules.clearance<2 or rules.clearance>8 or rules.called_ball< -1 or rules.called_ball>115 or rules.called_pocket< -1 or rules.called_pocket>5 or rules.target<1 or rules.target>1000:return false
 if rules.get("phase") not in ["red","colour","clearance"] or not rules.get("message") is String or rules.message.length()>500:return false
 if not data.get("balls") is Array or data.balls.size()!=sim.balls.size():return false
 var seen=[]
 for ball in data.balls:
  if not valid_ball(ball,sim) or ball.id in seen:return false
  seen.append(ball.id)
 if not data.get("collected") is Array or data.collected.size()!=2:return false
 for ledger in data.collected:
  if not ledger is Array or ledger.size()>512:return false
  for id in ledger:
   if not id is int or id<1 or id>115:return false
 return valid_view(data.get("view"))

static func pack_balls(sim,epoch: int,sequence: int) -> PackedByteArray:
 var stream=StreamPeerBuffer.new();stream.big_endian=false
 stream.put_u32(MAGIC);stream.put_u32(epoch);stream.put_u32(sequence);stream.put_u8(sim.balls.size())
 for ball in sim.balls:
  stream.put_u16(ball.id)
  for value in [ball.p.x,ball.p.y,ball.v.x,ball.v.y,ball.q.x,ball.q.y,ball.q.z,ball.q.w,ball.spin.x,ball.spin.y]:stream.put_float(value)
  stream.put_u8(1 if ball.active else 0);stream.put_u8(ball.pocket+1);stream.put_float(ball.fall)
 return stream.data_array

static func unpack_balls(bytes: PackedByteArray,sim,epoch: int) -> Dictionary:
 if bytes.size()<13 or bytes.size()>MAX_PACKET:return {}
 var stream=StreamPeerBuffer.new();stream.big_endian=false;stream.data_array=bytes
 if stream.get_u32()!=MAGIC or stream.get_u32()!=epoch:return {}
 var sequence=stream.get_u32();var count=stream.get_u8()
 if count!=sim.balls.size() or bytes.size()!=13+count*48:return {}
 var balls=[];var seen=[]
 for i in range(count):
  var ball={"id":stream.get_u16(),"p":Vector2(stream.get_float(),stream.get_float()),"v":Vector2(stream.get_float(),stream.get_float()),"q":Quaternion(stream.get_float(),stream.get_float(),stream.get_float(),stream.get_float()),"spin":Vector2(stream.get_float(),stream.get_float())}
  var active=stream.get_u8()
  if active>1:return {}
  ball.active=active==1;ball.pocket=stream.get_u8()-1;ball.fall=stream.get_float()
  if not valid_ball(ball,sim) or ball.id in seen:return {}
  ball.q=ball.q.normalized();seen.append(ball.id);balls.append(ball)
 return {"sequence":sequence,"balls":balls}

func clear():frames.clear()
func push(balls: Array):
 frames.append({"at":Time.get_ticks_msec()/1000.0,"balls":balls.duplicate(true)})
 while frames.size()>8:frames.pop_front()

func interpolate(sim):
 if frames.is_empty():return
 var target=Time.get_ticks_msec()/1000.0-0.10
 while frames.size()>2 and frames[1].at<=target:frames.pop_front()
 var a=frames[0];var b=frames[1] if frames.size()>1 else a
 var weight=clampf((target-a.at)/maxf(b.at-a.at,0.001),0.0,1.0)
 sim.balls.assign(b.balls.duplicate(true))
 for i in range(sim.balls.size()):
  var old=a.balls[i];var next=b.balls[i];var ball=sim.balls[i]
  # Pots, respots and placements are authoritative transitions, not interpolated teleports.
  if old.id!=next.id or old.active!=next.active or old.pocket!=next.pocket:continue
  ball.p=old.p.lerp(next.p,weight);ball.q=old.q.slerp(next.q,weight);ball.fall=lerpf(old.fall,next.fall,weight)
