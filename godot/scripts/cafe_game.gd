extends Node2D

# Thorin Tactics — özgün, Ancient Empires Remake'den esinlenen sıra tabanlı taktik prototipi.
# 2D grid, dokunmatik seçim, hareket, saldırı, kale/çiftlik ekonomisi ve düşman turu.

const MAP_W := 10
const MAP_H := 10
const TILE := 62.0
const MAP_ORIGIN := Vector2(50.0, 270.0)
const TERRAIN := {
    "plain": {"name":"Ova","move":1,"def":0,"color":Color("#8BBF65")},
    "forest": {"name":"Orman","move":1,"def":2,"color":Color("#397B50")},
    "hill": {"name":"Tepe","move":2,"def":1,"color":Color("#B7A66B")},
    "mountain": {"name":"Dağ","move":99,"def":3,"color":Color("#858C91")},
    "water": {"name":"Su","move":99,"def":0,"color":Color("#4E9BC5")},
    "road": {"name":"Yol","move":1,"def":0,"color":Color("#C8AC7B")}
}
const UNIT := {
    "king":{"name":"Kral","hp":10,"move":3,"range":1,"damage":4,"cost":0,"color":Color("#F5D35B"),"role":"Lider"},
    "soldier":{"name":"Asker","hp":10,"move":3,"range":1,"damage":5,"cost":90,"color":Color("#5B91D0"),"role":"Yakın dövüş"},
    "archer":{"name":"Okçu","hp":8,"move":3,"range":2,"damage":4,"cost":110,"color":Color("#79B66B"),"role":"Menzil 2"},
    "lizard":{"name":"Kertenkele","hp":9,"move":4,"range":1,"damage":4,"cost":100,"color":Color("#55A99C"),"role":"Hızlı / suda"},
    "wizard":{"name":"Büyücü","hp":7,"move":3,"range":2,"damage":5,"cost":150,"color":Color("#A17BD0"),"role":"İskelet çağırır"},
    "wisp":{"name":"Işık Ruhu","hp":7,"move":4,"range":2,"damage":3,"cost":130,"color":Color("#D8F3F0"),"role":"Dostları güçlendirir"},
    "spider":{"name":"Örümcek","hp":8,"move":3,"range":1,"damage":4,"cost":100,"color":Color("#67536E"),"role":"Zehirli saldırı"},
    "golem":{"name":"Golem","hp":10,"move":2,"range":1,"damage":6,"cost":180,"color":Color("#B28A65"),"role":"Ağır zırh"},
    "catapult":{"name":"Mancınık","hp":7,"move":2,"range":4,"damage":6,"cost":170,"color":Color("#C28A4D"),"role":"Menzil 4"},
    "wyvern":{"name":"Wyvern","hp":9,"move":5,"range":1,"damage":5,"cost":190,"color":Color("#D66D62"),"role":"Uçar"}
}
const BUILDING_COLORS := {"castle":Color("#E8D6A7"),"farm":Color("#D6B36D")}
const PLAYER := 0
const ENEMY := 1

var _rng := RandomNumberGenerator.new()
var _terrain: Array = []
var _units: Array[Dictionary] = []
var _buildings: Array[Dictionary] = []
var _selected := -1
var _reachable: Dictionary = {}
var _gold := 520
var _turn := 1
var _active_side := PLAYER
var _game_over := false
var _message := "Mavi Muhafızlar! Kralını koru ve düşman kralını yen."
var _message_time := 5.0
var _round_income := 0
var _board: Control
var _hud: Control
var _gold_label: Label
var _turn_label: Label
var _detail_label: Label
var _message_label: Label
var _end_button: Button
var _recruit_button: Button
var _undo_button: Button
var _undo_snapshot: Dictionary = {}
var _last_move: Dictionary = {}

func _ready() -> void:
    _rng.randomize()
    _build_map()
    _build_buildings()
    _build_starting_armies()
    _build_ui()
    queue_redraw()
    _refresh_ui()
    print("ANCIENT_EMPIRES_SCENE_READY=true GRID_TILES=", MAP_W * MAP_H, " PLAYER_UNITS=", _count_side(PLAYER))

func _process(delta: float) -> void:
    _message_time = maxf(0.0, _message_time - delta)
    if _message_time <= 0.0 and not _game_over:
        _message_label.text = "Birliğini seç, mavi alanlarda ilerle, kırmızı alanlarda saldır."
    _board.queue_redraw()

func _build_map() -> void:
    _terrain.clear()
    for y in range(MAP_H):
        var row: Array[String] = []
        for x in range(MAP_W):
            var kind := "plain"
            if (x * 7 + y * 11) % 19 == 0:
                kind = "forest"
            elif (x * 3 + y * 5) % 23 == 0:
                kind = "hill"
            if (x == 4 and y in [2,3,4,5,6]) or (x == 5 and y in [5,6,7]):
                kind = "water"
            if (x == 2 and y == 6) or (x == 7 and y == 3):
                kind = "mountain"
            if x == 4 or y == 5:
                if kind == "plain":
                    kind = "road"
            row.append(kind)
        _terrain.append(row)
    # Keep both deployment zones accessible.
    for p in [Vector2i(1,1),Vector2i(1,2),Vector2i(2,1),Vector2i(2,2),Vector2i(8,7),Vector2i(8,8),Vector2i(7,8),Vector2i(7,7)]:
        _terrain[p.y][p.x] = "plain"
    _terrain[4][4] = "road"
    _terrain[4][5] = "road"

func _build_buildings() -> void:
    _buildings = [
        {"pos":Vector2i(1,1),"kind":"castle","owner":PLAYER,"name":"Mavi Kale"},
        {"pos":Vector2i(8,8),"kind":"castle","owner":ENEMY,"name":"Kara Kale"},
        {"pos":Vector2i(2,7),"kind":"farm","owner":-1,"name":"Batı Çiftliği"},
        {"pos":Vector2i(7,2),"kind":"farm","owner":-1,"name":"Doğu Çiftliği"}
    ]

func _add_unit(kind: String, side: int, pos: Vector2i) -> void:
    var data: Dictionary = UNIT[kind]
    _units.append({"kind":kind,"side":side,"pos":pos,"hp":int(data["hp"]),"max_hp":int(data["hp"]),
        "moved":false,"acted":false,"xp":0,"rank":0,"poison":0})

func _build_starting_armies() -> void:
    _units.clear()
    _add_unit("king",PLAYER,Vector2i(1,1))
    _add_unit("soldier",PLAYER,Vector2i(2,1))
    _add_unit("archer",PLAYER,Vector2i(1,2))
    _add_unit("soldier",PLAYER,Vector2i(2,2))
    _add_unit("king",ENEMY,Vector2i(8,8))
    _add_unit("soldier",ENEMY,Vector2i(7,8))
    _add_unit("archer",ENEMY,Vector2i(8,7))
    _add_unit("spider",ENEMY,Vector2i(7,7))

func _build_ui() -> void:
    _hud = Control.new()
    _hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _hud.mouse_filter = Control.MOUSE_FILTER_PASS
    add_child(_hud)
    _make_panel(Vector2(18,22),Vector2(684,112),Color("#243B54"))
    var title := _make_label("THORIN TACTICS",Vector2(38,36),Vector2(400,40),26,Color("#F5E8C9"))
    title.add_theme_font_size_override("font_size",26)
    _gold_label = _make_label("",Vector2(430,39),Vector2(245,34),22,Color("#F4D27A"))
    _turn_label = _make_label("",Vector2(40,91),Vector2(640,28),16,Color("#D4E1EB"))
    _make_panel(Vector2(18,158),Vector2(684,76),Color("#EDE2C7"))
    _message_label = _make_label(_message,Vector2(34,174),Vector2(650,44),16,Color("#35465A"))
    _make_panel(Vector2(18,925),Vector2(684,250),Color("#EDE2C7"))
    _detail_label = _make_label("Birlik seçilmedi.",Vector2(36,941),Vector2(648,54),17,Color("#35465A"))
    _make_label("HAMLELER",Vector2(36,1000),Vector2(180,24),14,Color("#64735E"))
    _end_button = _make_button("TURU BİTİR",Vector2(36,1040),Vector2(205,76),Color("#315F83"))
    _end_button.pressed.connect(_on_end_turn)
    _recruit_button = _make_button("ASKER AL",Vector2(257,1040),Vector2(205,76),Color("#8B6A3D"))
    _recruit_button.pressed.connect(_on_recruit)
    _undo_button = _make_button("GERİ AL",Vector2(478,1040),Vector2(205,76),Color("#65745C"))
    _undo_button.pressed.connect(_on_undo)
    _make_panel(Vector2(18,1135),Vector2(684,330),Color("#243B54"))
    _make_label("BİRLİK REHBERİ",Vector2(36,1152),Vector2(640,28),17,Color("#F5E8C9"))
    _make_label("ASKER  •  OKÇU  •  KERTENKELE  •  BÜYÜCÜ  •  IŞIK RUHU\nÖRÜMCEK  •  GOLEM  •  MANCINIK  •  WYVERN",Vector2(36,1190),Vector2(640,58),14,Color("#D7E2E8"))
    _make_label("Kale ve çiftlikleri ele geçirerek altın kazan.\nKendi binalarında tur başına 2 can yenile. Kralını kaybetme!",Vector2(36,1260),Vector2(640,62),14,Color("#E8D7B2"))
    _make_label("MAVİ: hareket alanı     KIRMIZI: saldırı menzili     SARI: seçili birlik",Vector2(36,1340),Vector2(640,54),13,Color("#F5E8C9"))

func _make_panel(pos: Vector2, size: Vector2, color: Color) -> Panel:
    var panel := Panel.new()
    panel.position = pos
    panel.size = size
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 18
    style.corner_radius_top_right = 18
    style.corner_radius_bottom_left = 18
    style.corner_radius_bottom_right = 18
    style.border_width_left = 2
    style.border_width_top = 2
    style.border_width_right = 2
    style.border_width_bottom = 2
    style.border_color = color.lightened(0.16)
    panel.add_theme_stylebox_override("panel",style)
    _hud.add_child(panel)
    return panel

func _make_label(text_value: String, pos: Vector2, size: Vector2, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text_value
    label.position = pos
    label.size = size
    label.add_theme_font_size_override("font_size",font_size)
    label.add_theme_color_override("font_color",color)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _hud.add_child(label)
    return label

func _make_button(text_value: String, pos: Vector2, size: Vector2, color: Color) -> Button:
    var button := Button.new()
    button.text = text_value
    button.position = pos
    button.size = size
    button.add_theme_font_size_override("font_size",18)
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.corner_radius_top_left = 14
    style.corner_radius_top_right = 14
    style.corner_radius_bottom_left = 14
    style.corner_radius_bottom_right = 14
    button.add_theme_stylebox_override("normal",style)
    var hover := style.duplicate()
    hover.bg_color = color.lightened(0.15)
    button.add_theme_stylebox_override("hover",hover)
    button.add_theme_color_override("font_color",Color.WHITE)
    _hud.add_child(button)
    return button

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,Vector2(720,1600)),Color("#172B40"))
    # Decorative stone frame around the battlefield.
    draw_rect(Rect2(37,257,646,646),Color("#C5B28B"))
    for y in range(MAP_H):
        for x in range(MAP_W):
            var pos := MAP_ORIGIN + Vector2(x*TILE,y*TILE)
            var kind: String = _terrain[y][x]
            var info: Dictionary = TERRAIN[kind]
            var rect := Rect2(pos,Vector2(TILE-2,TILE-2))
            draw_rect(rect,info["color"])
            _draw_terrain_detail(kind,rect,x,y)
            draw_rect(rect,Color("#263A36",0.42),false,1.4)
    for building in _buildings:
        _draw_building(building)
    if _selected >= 0 and _selected < _units.size():
        for key in _reachable.keys():
            var p: Vector2i = key
            var rect := Rect2(MAP_ORIGIN+Vector2(p.x*TILE,p.y*TILE),Vector2(TILE-2,TILE-2))
            draw_rect(rect,Color("#4DA9F0",0.42))
        var u: Dictionary = _units[_selected]
        var up: Vector2i = u["pos"]
        draw_rect(Rect2(MAP_ORIGIN+Vector2(up.x*TILE,up.y*TILE),Vector2(TILE-2,TILE-2)),Color("#F6D75B",0.48),false,4.0)
        for enemy in _units:
            if enemy["side"] != PLAYER and _distance(up,enemy["pos"]) <= int(UNIT[u["kind"]]["range"]):
                var ep: Vector2i = enemy["pos"]
                draw_rect(Rect2(MAP_ORIGIN+Vector2(ep.x*TILE,ep.y*TILE),Vector2(TILE-2,TILE-2)),Color("#E75D55",0.42))
    for i in range(_units.size()):
        _draw_unit(_units[i],i==_selected)
    # Map coordinates.
    for x in range(MAP_W):
        draw_string(ThemeDB.fallback_font,MAP_ORIGIN+Vector2(x*TILE+23,-8),str(x+1),HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("#E7D9B8"))
    for y in range(MAP_H):
        draw_string(ThemeDB.fallback_font,MAP_ORIGIN+Vector2(-17,y*TILE+36),String.chr(65+y),HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("#E7D9B8"))

func _draw_terrain_detail(kind: String, rect: Rect2, x: int, y: int) -> void:
    var center := rect.position + rect.size*0.5
    if kind == "forest":
        for i in range(3):
            var offset := Vector2(float((i*13+x*7)%38)-19,float((i*17+y*9)%34)-17)
            draw_colored_polygon(PackedVector2Array([center+offset+Vector2(0,-18),center+offset+Vector2(-13,8),center+offset+Vector2(13,8)]),Color("#28613F"))
            draw_rect(Rect2(center+offset+Vector2(-2,6),Vector2(4,10)),Color("#765238"))
    elif kind == "hill":
        draw_colored_polygon(PackedVector2Array([center+Vector2(-22,13),center+Vector2(-8,-13),center+Vector2(22,13)]),Color("#D0BD7D"))
        draw_line(center+Vector2(-8,-13),center+Vector2(22,13),Color("#8E835D"),2)
    elif kind == "mountain":
        draw_colored_polygon(PackedVector2Array([center+Vector2(-24,19),center+Vector2(0,-24),center+Vector2(24,19)]),Color("#B8C0C4"))
        draw_colored_polygon(PackedVector2Array([center+Vector2(-8,-8),center+Vector2(0,-24),center+Vector2(10,-7)]),Color("#F2F1E8"))
    elif kind == "water":
        for i in range(3):
            var yy := center.y-13+i*13
            draw_line(Vector2(rect.position.x+10,yy),Vector2(rect.end.x-10,yy),Color("#B7E4E9",0.72),2)
    elif kind == "road":
        draw_line(Vector2(center.x,rect.position.y+5),Vector2(center.x,rect.end.y-5),Color("#E6D2A8"),4)

func _draw_building(building: Dictionary) -> void:
    var p: Vector2i = building["pos"]
    var center := MAP_ORIGIN+Vector2(p.x*TILE+TILE*0.5,p.y*TILE+TILE*0.5)
    if building["kind"] == "castle":
        var wall := Color("#D6D1C0") if building["owner"] == PLAYER else Color("#665C68")
        draw_rect(Rect2(center+Vector2(-20,-14),Vector2(40,31)),wall)
        draw_rect(Rect2(center+Vector2(-25,-23),Vector2(12,15)),wall.lightened(0.1))
        draw_rect(Rect2(center+Vector2(13,-23),Vector2(12,15)),wall.lightened(0.1))
        draw_rect(Rect2(center+Vector2(-5,0),Vector2(10,17)),Color("#704C3D"))
        draw_line(center+Vector2(0,-34),center+Vector2(0,-20),Color("#E8E1CF"),2)
        draw_colored_polygon(PackedVector2Array([center+Vector2(1,-34),center+Vector2(18,-29),center+Vector2(1,-23)]),Color("#4F8BCB") if building["owner"]==PLAYER else Color("#C65C57"))
    else:
        draw_rect(Rect2(center+Vector2(-21,-11),Vector2(42,27)),Color("#9A6A45"))
        draw_colored_polygon(PackedVector2Array([center+Vector2(-25,-10),center+Vector2(0,-27),center+Vector2(25,-10)]),Color("#D5B66E"))
        draw_line(center+Vector2(-14,0),center+Vector2(14,0),Color("#F1DDA5"),3)
        draw_line(center+Vector2(-14,8),center+Vector2(14,8),Color("#F1DDA5"),3)
    if building["owner"] == PLAYER:
        draw_circle(center+Vector2(23,-22),6,Color("#4F9FE2"))
    elif building["owner"] == ENEMY:
        draw_circle(center+Vector2(23,-22),6,Color("#D65D58"))

func _draw_unit(u: Dictionary, selected: bool) -> void:
    var p: Vector2i = u["pos"]
    var center := MAP_ORIGIN+Vector2(p.x*TILE+TILE*0.5,p.y*TILE+TILE*0.5)
    var team_color := Color("#4C8FD0") if u["side"]==PLAYER else Color("#C75D57")
    var info: Dictionary = UNIT[u["kind"]]
    draw_ellipse(center+Vector2(0,20),Vector2(19,7),Color("#1D2B2B",0.35))
    if selected:
        draw_arc(center,25,0,TAU,32,Color("#FFE36C"),3.5)
    draw_circle(center+Vector2(0,-3),18,Color("#263447"))
    draw_circle(center+Vector2(0,-5),15,team_color)
    # Pixel-like unit silhouettes differ by class.
    match u["kind"]:
        "king":
            draw_rect(Rect2(center+Vector2(-10,-15),Vector2(20,18)),Color("#E9D8A5"))
            draw_colored_polygon(PackedVector2Array([center+Vector2(-12,-17),center+Vector2(-8,-28),center+Vector2(-2,-20),center+Vector2(3,-29),center+Vector2(8,-18),center+Vector2(13,-24),center+Vector2(11,-13)]),Color("#F2CE52"))
            draw_circle(center+Vector2(0,-5),5,team_color)
        "archer":
            draw_line(center+Vector2(-10,-15),center+Vector2(10,12),Color("#E9D5A5"),3)
            draw_arc(center+Vector2(5,-2),15,-1.0,1.1,16,Color("#F0E4C6"),2)
            draw_line(center+Vector2(-4,-8),center+Vector2(11,7),Color("#E7C97E"),2)
        "wizard":
            draw_colored_polygon(PackedVector2Array([center+Vector2(-15,-4),center+Vector2(0,-29),center+Vector2(15,-4)]),Color("#654D9A"))
            draw_circle(center+Vector2(0,-5),8,Color("#E6C39C"))
            draw_line(center+Vector2(14,-5),center+Vector2(20,-25),Color("#A77BD5"),3)
        "lizard","wyvern":
            draw_colored_polygon(PackedVector2Array([center+Vector2(-16,1),center+Vector2(-2,-11),center+Vector2(15,-2),center+Vector2(4,10)]),Color("#75BFA7"))
            draw_circle(center+Vector2(9,-10),5,Color("#E8D6A5"))
            if u["kind"]=="wyvern":
                draw_colored_polygon(PackedVector2Array([center+Vector2(-3,-5),center+Vector2(-20,-22),center+Vector2(2,-14)]),Color("#E69A85"))
                draw_colored_polygon(PackedVector2Array([center+Vector2(2,-5),center+Vector2(20,-22),center+Vector2(8,-11)]),Color("#E69A85"))
        "spider":
            for a in range(4):
                draw_line(center+Vector2(-6,-3+a*3),center+Vector2(-20,-13+a*9),Color("#29242E"),3)
                draw_line(center+Vector2(6,-3+a*3),center+Vector2(20,-13+a*9),Color("#29242E"),3)
            draw_circle(center,9,Color("#342B3B"))
        "golem":
            draw_rect(Rect2(center+Vector2(-12,-17),Vector2(24,27)),Color("#B28A65"))
            draw_rect(Rect2(center+Vector2(-9,-25),Vector2(18,13)),Color("#C4A17E"))
        "catapult":
            draw_line(center+Vector2(-14,9),center+Vector2(14,9),Color("#704C34"),4)
            draw_line(center+Vector2(0,8),center+Vector2(0,-19),Color("#A77848"),4)
            draw_circle(center+Vector2(0,-20),5,Color("#33363C"))
        _:
            draw_circle(center+Vector2(0,-10),8,Color("#E4C19C"))
            draw_rect(Rect2(center+Vector2(-9,-3),Vector2(18,17)),info["color"])
    # Team pennant.
    draw_line(center+Vector2(15,-13),center+Vector2(15,-31),Color("#E6D8B5"),2)
    draw_colored_polygon(PackedVector2Array([center+Vector2(16,-30),center+Vector2(28,-26),center+Vector2(16,-21)]),team_color)
    # Health pips.
    for h in range(int(u["hp"])):
        draw_rect(Rect2(center+Vector2(-15+h*3.2,23),Vector2(2.5,4)),Color("#7DE08B"))

func _input(event: InputEvent) -> void:
    if _game_over or _active_side != PLAYER:
        return
    if event is InputEventScreenTouch and event.pressed:
        _handle_board_tap(event.position)
    elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
        _handle_board_tap(event.position)

func _handle_board_tap(screen_pos: Vector2) -> void:
    var local := screen_pos - MAP_ORIGIN
    var x := int(floor(local.x/TILE))
    var y := int(floor(local.y/TILE))
    if x<0 or y<0 or x>=MAP_W or y>=MAP_H:
        return
    var cell := Vector2i(x,y)
    var occupant := _unit_at(cell)
    if _selected >= 0 and _selected < _units.size():
        var selected_unit: Dictionary = _units[_selected]
        if occupant>=0 and _units[occupant]["side"] != PLAYER:
            if _can_attack(_selected,occupant):
                _save_undo()
                _attack(_selected,occupant)
                return
        if occupant<0 and _reachable.has(cell):
            _save_undo()
            selected_unit["pos"] = cell
            selected_unit["moved"] = true
            _units[_selected] = selected_unit
            _capture_building(_selected)
            _reachable.clear()
            _refresh_ui()
            queue_redraw()
            return
    if occupant>=0 and _units[occupant]["side"]==PLAYER:
        _selected=occupant
        _calculate_reachable(_selected)
        _refresh_ui()
        queue_redraw()
    else:
        _selected=-1
        _reachable.clear()
        _refresh_ui()
        queue_redraw()

func _calculate_reachable(index: int) -> void:
    _reachable.clear()
    if index<0 or index>=_units.size():
        return
    var unit: Dictionary = _units[index]
    if unit["moved"] or unit["side"] != PLAYER:
        return
    var max_move:int=UNIT[unit["kind"]]["move"]
    var start:Vector2i=unit["pos"]
    var queue:Array[Vector2i]=[start]
    var costs:Dictionary={start:0}
    while not queue.is_empty():
        var current:Vector2i=queue.pop_front()
        var current_cost:int=costs[current]
        for direction in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
            var next:Vector2i=current+direction
            if not _inside(next) or _unit_at(next)>=0:
                continue
            var terrain_name:String=_terrain[next.y][next.x]
            if terrain_name=="mountain":
                continue
            if terrain_name=="water" and unit["kind"] not in ["lizard","wyvern"]:
                continue
            var step_cost:int=2 if terrain_name=="hill" else 1
            var total:int=current_cost+step_cost
            if total>max_move:
                continue
            if not costs.has(next) or total<int(costs[next]):
                costs[next]=total
                queue.append(next)
    for cell in costs.keys():
        if cell!=start:
            _reachable[cell]=true

func _can_attack(attacker_index: int, defender_index: int) -> bool:
    var attacker:Dictionary=_units[attacker_index]
    var defender:Dictionary=_units[defender_index]
    if attacker["side"]!=PLAYER or attacker["acted"]:
        return false
    var distance:int=_distance(attacker["pos"],defender["pos"])
    return distance>=int(UNIT[attacker["kind"]]["range"]) and distance<=int(UNIT[attacker["kind"]]["range"]) if int(UNIT[attacker["kind"]]["range"])>1 else distance==1

func _attack(attacker_index: int, defender_index: int) -> void:
    if attacker_index>=_units.size() or defender_index>=_units.size():
        return
    var attacker:Dictionary=_units[attacker_index]
    var defender:Dictionary=_units[defender_index]
    var distance:int=_distance(attacker["pos"],defender["pos"])
    var range_value:int=UNIT[attacker["kind"]]["range"]
    if distance>range_value or (range_value==1 and distance!=1):
        _set_message("Bu birlik bu mesafeden saldıramaz.")
        return
    var damage:=_damage(attacker,defender)
    defender["hp"]=maxi(0,int(defender["hp"])-damage)
    attacker["acted"]=true
    attacker["xp"]=int(attacker["xp"])+1
    if attacker["kind"]=="spider" and defender["hp"]>0:
        defender["poison"]=2
    _units[defender_index]=defender
    _units[attacker_index]=attacker
    _set_message("%s saldırdı: %d hasar!"%[UNIT[attacker["kind"]]["name"],damage])
    if int(defender["hp"])<=0:
        var dead_kind:String=defender["kind"]
        var dead_side:int=defender["side"]
        _units.remove_at(defender_index)
        if defender_index<attacker_index:
            attacker_index-=1
        _rank_up(attacker_index)
        if dead_kind=="king":
            _finish_game(PLAYER if dead_side==ENEMY else ENEMY)
            return
        if dead_side==ENEMY and attacker["kind"]=="wizard":
            _add_unit("skeleton",PLAYER,Vector2i(-1,-1)) if false else null
    else:
        # Counterattack only when the defender can strike back at this distance.
        var counter_range:int=UNIT[defender["kind"]]["range"]
        if distance<=counter_range and (counter_range>1 or distance==1) and defender["kind"] not in ["catapult"]:
            var counter_damage:=maxi(1,int(float(_damage(defender,attacker))*0.65))
            attacker["hp"]=maxi(0,int(attacker["hp"])-counter_damage)
            _units[attacker_index]=attacker
            _set_message("Karşı saldırı! %d hasar aldın."%counter_damage)
            if int(attacker["hp"])<=0:
                if attacker["kind"]=="king":
                    _finish_game(ENEMY)
                    return
                _units.remove_at(attacker_index)
    _selected=-1
    _reachable.clear()
    _check_victory()
    _refresh_ui()
    queue_redraw()

func _damage(attacker: Dictionary, defender: Dictionary) -> int:
    var base:int=UNIT[attacker["kind"]]["damage"]
    var hp_factor:float=float(attacker["hp"])/float(attacker["max_hp"])
    var rank_bonus:int=int(attacker["rank"])
    var terrain_name:String=_terrain[defender["pos"].y][defender["pos"].x]
    var defense:int=int(TERRAIN[terrain_name]["def"])
    if defender["kind"]=="golem":
        defense+=1
    return clampi(int(round(float(base)*hp_factor))+rank_bonus-defense,1,8)

func _rank_up(index: int) -> void:
    if index<0 or index>=_units.size():
        return
    if int(_units[index]["xp"])>=3:
        _units[index]["xp"]=0
        _units[index]["rank"]=mini(3,int(_units[index]["rank"])+1)
        _set_message("Birliğin rütbe atladı!")

func _capture_building(unit_index: int) -> void:
    var unit:Dictionary=_units[unit_index]
    for i in range(_buildings.size()):
        if _buildings[i]["pos"]==unit["pos"] and int(_buildings[i]["owner"])!=int(unit["side"]):
            _buildings[i]["owner"]=unit["side"]
            _set_message("%s ele geçirildi!"%_buildings[i]["name"])
    queue_redraw()

func _on_recruit() -> void:
    if _game_over or _active_side!=PLAYER:
        return
    var king_index:=-1
    for i in range(_units.size()):
        if _units[i]["kind"]=="king" and _units[i]["side"]==PLAYER:
            king_index=i
            break
    if king_index<0:
        return
    var king_pos:Vector2i=_units[king_index]["pos"]
    var at_castle:=false
    for building in _buildings:
        if building["kind"]=="castle" and building["owner"]==PLAYER and building["pos"]==king_pos:
            at_castle=true
    if not at_castle:
        _set_message("Asker almak için kralın kendi kalende durmalı.")
        return
    var spawn_pos:=Vector2i(-1,-1)
    for direction in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i(1,1),Vector2i(-1,1)]:
        var candidate:=king_pos+direction
        if _inside(candidate) and _unit_at(candidate)<0 and _terrain[candidate.y][candidate.x] not in ["water","mountain"]:
            spawn_pos=candidate
            break
    if spawn_pos.x<0:
        _set_message("Kalede asker için boş yer yok.")
        return
    var kinds:=["soldier","archer","lizard","wizard","wisp","spider","golem","catapult","wyvern"]
    var cost_sum:=0
    for kind in kinds:
        cost_sum+=int(UNIT[kind]["cost"])
    var chosen:String="soldier"
    # Simple recruit menu cycle: button buys the next affordable unit type.
    for kind in kinds:
        if int(UNIT[kind]["cost"])<=_gold:
            chosen=kind
            break
    var cost:int=UNIT[chosen]["cost"]
    if _gold<cost:
        _set_message("Yeterli altın yok.")
        return
    _gold-=cost
    _add_unit(chosen,PLAYER,spawn_pos)
    _units[-1]["moved"]=true
    _units[-1]["acted"]=true
    _set_message("%s birliği kaleye katıldı. (-%d altın)"%[UNIT[chosen]["name"],cost])
    _refresh_ui()
    queue_redraw()

func _on_undo() -> void:
    if _undo_snapshot.is_empty():
        _set_message("Geri alınacak hamle yok.")
        return
    _units=_undo_snapshot["units"].duplicate(true)
    _buildings=_undo_snapshot["buildings"].duplicate(true)
    _gold=int(_undo_snapshot["gold"])
    _undo_snapshot.clear()
    _selected=-1
    _reachable.clear()
    _set_message("Son hamle geri alındı.")
    _refresh_ui()
    queue_redraw()

func _save_undo() -> void:
    _undo_snapshot={"units":_units.duplicate(true),"buildings":_buildings.duplicate(true),"gold":_gold}

func _on_end_turn() -> void:
    if _game_over or _active_side!=PLAYER:
        return
    _active_side=ENEMY
    _selected=-1
    _reachable.clear()
    _apply_income_and_healing(PLAYER)
    _refresh_ui()
    queue_redraw()
    await get_tree().create_timer(0.45).timeout
    _enemy_turn()
    if not _game_over:
        _turn+=1
        _active_side=PLAYER
        for i in range(_units.size()):
            if _units[i]["side"]==PLAYER:
                _units[i]["moved"]=false
                _units[i]["acted"]=false
                if int(_units[i]["poison"])>0:
                    _units[i]["hp"]=maxi(0,int(_units[i]["hp"])-1)
                    _units[i]["poison"]=int(_units[i]["poison"])-1
        _apply_income_and_healing(ENEMY)
        _set_message("Sıra sende! Tur %d"%_turn)
        _refresh_ui()
        queue_redraw()

func _enemy_turn() -> void:
    var enemy_indices:Array[int]=[]
    for i in range(_units.size()):
        if _units[i]["side"]==ENEMY:
            enemy_indices.append(i)
    for original_index in enemy_indices:
        if original_index>=_units.size() or _game_over:
            continue
        var idx:=_find_unit_by_uid(_units[original_index])
        if idx<0:
            continue
        var enemy:Dictionary=_units[idx]
        enemy["moved"]=false
        enemy["acted"]=false
        var target_index:=_nearest_enemy(idx)
        if target_index<0:
            continue
        var target:Dictionary=_units[target_index]
        var attack_range:int=UNIT[enemy["kind"]]["range"]
        if _distance(enemy["pos"],target["pos"])<=attack_range and (attack_range>1 or _distance(enemy["pos"],target["pos"])==1):
            _attack_enemy(idx,target_index)
        else:
            var best_pos:Vector2i=enemy["pos"]
            var best_dist:int=_distance(best_pos,target["pos"])
            for direction in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
                var candidate:Vector2i=enemy["pos"]+direction
                if not _inside(candidate) or _unit_at(candidate)>=0:
                    continue
                var terrain_name:String=_terrain[candidate.y][candidate.x]
                if terrain_name in ["water","mountain"] and enemy["kind"] not in ["lizard","wyvern"]:
                    continue
                var d:=_distance(candidate,target["pos"])
                if d<best_dist:
                    best_dist=d
                    best_pos=candidate
            enemy["pos"]=best_pos
            enemy["moved"]=true
            _units[idx]=enemy
            _capture_building(idx)
            var refreshed_target:=_nearest_enemy(idx)
            if refreshed_target>=0 and _distance(_units[idx]["pos"],_units[refreshed_target]["pos"])<=attack_range and (attack_range>1 or _distance(_units[idx]["pos"],_units[refreshed_target]["pos"])==1):
                _attack_enemy(idx,refreshed_target)
        await get_tree().create_timer(0.16).timeout
        queue_redraw()
    _apply_income_and_healing(ENEMY)

func _attack_enemy(attacker_index: int, defender_index: int) -> void:
    if attacker_index>=_units.size() or defender_index>=_units.size():
        return
    var attacker:Dictionary=_units[attacker_index]
    var defender:Dictionary=_units[defender_index]
    var damage:=_damage(attacker,defender)
    defender["hp"]=maxi(0,int(defender["hp"])-damage)
    _units[defender_index]=defender
    _units[attacker_index]["acted"]=true
    if int(defender["hp"])<=0:
        var dead_kind:String=defender["kind"]
        var dead_side:int=defender["side"]
        _units.remove_at(defender_index)
        if dead_kind=="king":
            _finish_game(PLAYER)
            return
        if defender_index<attacker_index:
            attacker_index-=1
        _rank_up(attacker_index)
    else:
        var counter_range:int=UNIT[defender["kind"]]["range"]
        if _distance(attacker["pos"],defender["pos"])<=counter_range and (counter_range>1 or _distance(attacker["pos"],defender["pos"])==1):
            var counter:=maxi(1,int(float(_damage(defender,attacker))*0.55))
            _units[attacker_index]["hp"]=maxi(0,int(_units[attacker_index]["hp"])-counter)
            if int(_units[attacker_index]["hp"])<=0:
                if _units[attacker_index]["kind"]=="king":
                    _finish_game(PLAYER)
                    return
                _units.remove_at(attacker_index)
    _selected=-1
    _reachable.clear()
    _refresh_ui()

func _nearest_enemy(index: int) -> int:
    if index<0 or index>=_units.size():
        return -1
    var side:int=_units[index]["side"]
    var best:=-1
    var best_distance:=999
    for i in range(_units.size()):
        if _units[i]["side"]==side:
            continue
        var d:=_distance(_units[index]["pos"],_units[i]["pos"])
        if d<best_distance:
            best_distance=d
            best=i
    return best

func _find_unit_by_uid(unit_copy: Dictionary) -> int:
    for i in range(_units.size()):
        if _units[i].get("kind","")==unit_copy.get("kind","") and _units[i].get("side",-1)==unit_copy.get("side",-2) and _units[i].get("pos",Vector2i(-99,-99))==unit_copy.get("pos",Vector2i(-98,-98)):
            return i
    return -1

func _apply_income_and_healing(side: int) -> void:
    var income:=0
    for building in _buildings:
        if int(building["owner"])==side:
            income+=100 if building["kind"]=="castle" else 50
            for i in range(_units.size()):
                if _units[i]["side"]==side and _units[i]["pos"]==building["pos"]:
                    _units[i]["hp"]=mini(int(_units[i]["max_hp"]),int(_units[i]["hp"])+2)
    if side==PLAYER:
        _gold+=income
        _round_income=income

func _check_victory() -> void:
    var player_king:=false
    var enemy_king:=false
    for u in _units:
        if u["kind"]=="king" and u["side"]==PLAYER:
            player_king=true
        if u["kind"]=="king" and u["side"]==ENEMY:
            enemy_king=true
    if not enemy_king:
        _finish_game(PLAYER)
    elif not player_king:
        _finish_game(ENEMY)

func _finish_game(winner: int) -> void:
    _game_over=true
    _message="ZAFER! Thorin Krallığı kurtarıldı." if winner==PLAYER else "YENİLGİ! Kralın düştü."
    _message_time=999.0
    _end_button.text="YENİDEN BAŞLAT"
    _end_button.pressed.disconnect(_on_end_turn)
    _end_button.pressed.connect(_restart_game)
    _recruit_button.disabled=true
    _undo_button.disabled=true
    _refresh_ui()

func _restart_game() -> void:
    get_tree().reload_current_scene()

func _refresh_ui() -> void:
    if not is_instance_valid(_gold_label):
        return
    _gold_label.text="ALTIN  %d G"%_gold
    _turn_label.text="TUR %d   •   %s   •   GELİR +%d G"%[_turn,"SENİN SIRAN" if _active_side==PLAYER else "DÜŞMAN SIRASI",_round_income]
    _message_label.text=_message
    _end_button.disabled=_active_side!=PLAYER and not _game_over
    _recruit_button.disabled=_active_side!=PLAYER or _game_over
    _undo_button.disabled=_undo_snapshot.is_empty() or _game_over
    if _selected>=0 and _selected<_units.size():
        var u:Dictionary=_units[_selected]
        var info:Dictionary=UNIT[u["kind"]]
        _detail_label.text="%s  •  CAN %d/%d  •  %s\n%s  •  HAREKET %s  •  SALDIRI %s  •  RÜTBE %d"%[
            info["name"],u["hp"],u["max_hp"],"MAVİ MUHAFIZ" if u["side"]==PLAYER else "DÜŞMAN",
            info["role"],"YAPILDI" if u["moved"] else "HAZIR","YAPILDI" if u["acted"] else "HAZIR",u["rank"]]
    else:
        _detail_label.text="Birlik seçilmedi. Mavi birliklerinden birine dokun."
    if _game_over:
        _message_label.text=_message

func _set_message(value: String) -> void:
    _message=value
    _message_time=4.0
    if is_instance_valid(_message_label):
        _message_label.text=value

func _unit_at(pos: Vector2i) -> int:
    for i in range(_units.size()):
        if _units[i]["pos"]==pos:
            return i
    return -1

func _inside(pos: Vector2i) -> bool:
    return pos.x>=0 and pos.y>=0 and pos.x<MAP_W and pos.y<MAP_H

func _distance(a: Vector2i,b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

func _count_side(side: int) -> int:
    var count:=0
    for unit in _units:
        if unit["side"]==side:
            count+=1
    return count

func _draw_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
    var points:=PackedVector2Array()
    for i in range(24):
        var angle:=TAU*float(i)/24.0
        points.append(center+Vector2(cos(angle)*radii.x,sin(angle)*radii.y))
    draw_colored_polygon(points,color)
