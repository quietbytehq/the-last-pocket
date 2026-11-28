extends RefCounted
## Host-only adapter. All physical and referee behaviour stays in existing systems.
static func apply(game,kind: String,data: Dictionary) -> bool:
 var lan=game.lan;var sim=game.sim;var rules=game.rules
 if not lan.is_host or not lan.applying or game.state!="aim":return false
 if kind=="place":
  if data.size()!=1 or not data.get("point") is Vector2 or not data.point.is_finite() or not rules.ball_in_hand or not rules.is_placement_legal(data.point,sim):return false
  sim.place(rules.cue_id(),data.point);rules.ball_in_hand=false;rules.baulk_only=false;rules.message="Cue ball placed · aim, set power, then shoot.";return true
 if kind=="pocket":
  if data.size()!=1 or not data.get("id") is int or data.id<0 or data.id>5 or not sim.pocketed_table:return false
  rules.called_pocket=data.id;return true
 if kind=="ball":
  if data.size()!=1 or not data.get("id") is int:return false
  if rules.is_snooker():
   if rules.phase!="colour" or data.id<2 or data.id>7:return false
   rules.nominated=data.id;return true
  if rules.mode not in [2,3] or sim.ball(data.id).is_empty() or data.id==rules.cue_id() or not sim.ball(data.id).active:return false
  rules.called_ball=data.id;return true
 if kind!="shoot" or data.size()!=4 or not lan.Sync.valid_view(data.get("view")) or rules.ball_in_hand or rules.match_over:return false
 for field in ["ball","pocket","colour"]:
  if not data.get(field) is int:return false
 if data.ball< -1 or data.ball>115 or data.pocket< -1 or data.pocket>5 or data.colour<2 or data.colour>7:return false
 if rules.mode in [2,3] and data.ball!=-1:
  if sim.ball(data.ball).is_empty() or data.ball==rules.cue_id() or not sim.ball(data.ball).active:return false
 var old=[rules.called_ball,rules.called_pocket,rules.nominated]
 rules.called_ball=data.ball;rules.called_pocket=data.pocket;rules.nominated=data.colour
 if not game.shot_call_prompt().is_empty():
  rules.called_ball=old[0];rules.called_pocket=old[1];rules.nominated=old[2];return false
 game.aim=data.view.aim.normalized();game.power=float(data.view.power);game.spin=data.view.spin;game.aim_locked=true
 game.strike(true);return game.state=="rolling"

