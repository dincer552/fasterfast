extends Node3D
# Original grid-based fantasy tactics game inspired by classic turn-based mobile strategy.
const W=9
const H=10
const D={"king":{"n":"Kral","s":"KR","hp":24,"atk":5,"mv":1,"rng":1,"cost":0},"swordsman":{"n":"Kılıçlı","s":"KL","hp":16,"atk":6,"mv":3,"rng":1,"cost":120},"archer":{"n":"Okçu","s":"OK","hp":11,"atk":5,"mv":2,"rng":2,"cost":150},"cavalry":{"n":"Süvari","s":"SV","hp":18,"atk":7,"mv":4,"rng":1,"cost":230},"mage":{"n":"Büyücü","s":"BY","hp":10,"atk":8,"mv":2,"rng":2,"cost":260},"spearman":{"n":"Mızrakçı","s":"MZ","hp":17,"atk":6,"mv":2,"rng":1,"cost":145},"golem":{"n":"Golem","s":"GL","hp":28,"atk":9,"mv":1,"rng":1,"cost":340}}
const TC={"G":Color("#8CBF73"),"F":Color("#438454"),"W":Color("#63B8D0"),"M":Color("#96999C")}
const DEF={"G":0,"F":2,"W":0,"M":3}
var terrain=[]
var army:Array[Dictionary]=[]
var sites={}
var tiles: Array[Button] = []
var chosen=-1
var uid=1
var gold=900
var turn=1
var enemy_turn=false
var ended=false
var note="Mavi birliğini seç. Yeşil kareye ilerle veya menzildeki düşmana saldır."
var gold_ui:Label
var turn_ui:Label
var note_ui:Label
var unit_ui:Label
var finish_ui:Button
var buy_ui:Array[Button]=[]

func _ready():
    _map()
    _armies()
    sites={"1,8":{"kind":"castle","owner":"blue","name":"Mavi Kale"},"7,1":{"kind":"castle","owner":"red","name":"Kızıl Kale"},"4,2":{"kind":"farm","owner":"neutral","name":"Kuzey Çiftliği"},"4,7":{"kind":"farm","owner":"neutral","name":"Güney Çiftliği"}}
    _ui()
    _draw_board()
    print("ANCIENT_EMPIRES_SCENE_READY=true GRID_TILES=90 PLAYER_UNITS=4")

func _map():
    terrain=["GGGGGGGGG".split(""),"GGFFGFFGG".split(""),"GWGFGFGWG".split(""),"GGGGGGGGG".split(""),"GFMMGMMFG".split(""),"GGGGGGGGG".split(""),"GWGFGFGWG".split(""),"GGFFGFFGG".split(""),"GGGGGGGGG".split(""),"GGGGGGGGG".split("")]
func _armies():
    army.clear()
    _add("blue","king",1,8); _add("blue","swordsman",2,8); _add("blue","archer",1,7); _add("blue","cavalry",2,9)
    _add("red","king",7,1); _add("red","swordsman",6,1); _add("red","archer",7,2); _add("red","cavalry",6,2); _add("red","spearman",5,2)
func _add(team,kind,x,y):
    army.append({"id":uid,"team":team,"kind":kind,"x":x,"y":y,"hp":D[kind].hp,"moved":false,"acted":false}); uid+=1

func _ui():
    var layer=CanvasLayer.new(); add_child(layer)
    var root=Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); layer.add_child(root)
    var bg=ColorRect.new(); bg.color=Color("#24364A"); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.add_child(bg)
    var head=_panel(root,Vector2(14,16),Vector2(692,82),Color("#172638"))
    var title=_label(head,"ANCIENT EMPIRES",23,Color("#F5D47B")); title.position=Vector2(14,5); title.size=Vector2(390,34)
    turn_ui=_label(head,"1. TUR • MAVİ ORDU",14,Color("#D4E0EA")); turn_ui.position=Vector2(15,43); turn_ui.size=Vector2(320,25)
    gold_ui=_label(head,"ALTIN 900",19,Color("#F5D47B")); gold_ui.position=Vector2(480,20); gold_ui.size=Vector2(190,38); gold_ui.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    var info=_panel(root,Vector2(14,108),Vector2(692,104),Color("#E9D7AE"))
    var mission=_label(info,"KAMPANYA 01 • SINIR KALESİ",17,Color("#493B2B")); mission.position=Vector2(12,5); mission.size=Vector2(660,28)
    note_ui=_label(info,note,13,Color("#554A3B")); note_ui.position=Vector2(12,37); note_ui.size=Vector2(660,55); note_ui.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    var panel=_panel(root,Vector2(14,226),Vector2(692,790),Color("#D7C69F"))
    var grid=GridContainer.new(); grid.columns=W; grid.add_theme_constant_override("h_separation",3); grid.add_theme_constant_override("v_separation",3); grid.position=Vector2(8,8); grid.size=Vector2(676,774); panel.add_child(grid)
    for y in range(H):
        for x in range(W):
            var b=Button.new(); b.custom_minimum_size=Vector2(72,74); b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; b.size_flags_vertical=Control.SIZE_EXPAND_FILL
            b.add_theme_font_size_override("font_size",14); b.add_theme_color_override("font_color",Color("#172333")); b.pressed.connect(_tap.bind(x,y)); grid.add_child(b); tiles.append(b)
    var stat=_panel(root,Vector2(14,1030),Vector2(692,130),Color("#E9D7AE"))
    unit_ui=_label(stat,"BİRLİK SEÇİLMEDİ",16,Color("#493B2B")); unit_ui.position=Vector2(12,5); unit_ui.size=Vector2(660,32)
    var hint=_label(stat,"Yeşil: hareket • Kırmızı: saldırı • Orman: +2 savunma • Su/dağ: geçilmez",12,Color("#665744")); hint.position=Vector2(12,40); hint.size=Vector2(660,28)
    var actions=_panel(root,Vector2(14,1170),Vector2(692,190),Color("#E9D7AE"))
    var caption=_label(actions,"KALEDE ASKER ÜRET",14,Color("#493B2B")); caption.position=Vector2(12,4); caption.size=Vector2(650,24)
    var row=HBoxContainer.new(); row.position=Vector2(8,30); row.size=Vector2(676,55); row.add_theme_constant_override("separation",5); actions.add_child(row)
    for item in [["swordsman","KILIÇLI"],["archer","OKÇU"],["cavalry","SÜVARİ"],["mage","BÜYÜCÜ"]]:
        var kind=item[0]; var b=_action("%s\n$%d"%[item[1],D[kind].cost],Color("#526C58")); b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; b.pressed.connect(_recruit.bind(kind)); row.add_child(b); buy_ui.append(b)
    finish_ui=_action("TURU BİTİR → DÜŞMAN HAMLESİ",Color("#A34F43")); finish_ui.position=Vector2(10,99); finish_ui.size=Vector2(672,55); actions.add_child(finish_ui); finish_ui.pressed.connect(_finish_turn)
    var footer=_label(root,"AMAÇ: Kızıl kralı yen • Kaleleri ve çiftlikleri ele geçir • Altın kazan",12,Color("#DCE6E8")); footer.position=Vector2(18,1370); footer.size=Vector2(684,42); footer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _panel(parent,pos,size,color):
    var p=Panel.new(); p.position=pos; p.size=size
    var s=StyleBoxFlat.new(); s.bg_color=color; s.corner_radius_top_left=14; s.corner_radius_top_right=14; s.corner_radius_bottom_left=14; s.corner_radius_bottom_right=14
    s.content_margin_left=5; s.content_margin_right=5; s.content_margin_top=5; s.content_margin_bottom=5; p.add_theme_stylebox_override("panel",s); parent.add_child(p); return p
func _label(parent,text,size,color):
    var l=Label.new(); l.text=text; l.add_theme_font_size_override("font_size",size); l.add_theme_color_override("font_color",color); parent.add_child(l); return l
func _action(text,color):
    var b=Button.new(); b.text=text; b.custom_minimum_size=Vector2(0,48); b.add_theme_font_size_override("font_size",13); b.add_theme_color_override("font_color",Color("#FFF7E8"))
    b.add_theme_stylebox_override("normal",_tile_style(color)); return b
func _tile_style(color):
    var s=StyleBoxFlat.new(); s.bg_color=color; s.corner_radius_top_left=5; s.corner_radius_top_right=5; s.corner_radius_bottom_left=5; s.corner_radius_bottom_right=5; s.border_width_bottom=2; s.border_color=color.darkened(0.22); return s

func _at(x,y):
    for i in range(army.size()):
        if army[i].x==x and army[i].y==y: return i
    return -1
func _by_id(id):
    for i in range(army.size()):
        if army[i].id==id: return i
    return -1
func _tap(x,y):
    if ended or enemy_turn: return
    var target=_at(x,y)
    if chosen<0:
        if target>=0 and army[target].team=="blue": _select(army[target].id)
        return
    var si=_by_id(chosen)
    if si<0: chosen=-1; _draw_board(); return
    if target>=0:
        if army[target].team=="blue": _select(army[target].id)
        else: _attack(chosen,army[target].id)
        _draw_board(); return
    var u=army[si]
    if _can_move(u,x,y):
        army[si].x=x; army[si].y=y; army[si].moved=true; army[si].acted=true; _capture(x,y,"blue"); note="%s ilerledi."%D[u.kind].n
    else: note="Bu kareye gidemezsin. Yeşil kareleri kullan."
    _draw_board()
func _select(id):
    chosen=id; var i=_by_id(id)
    if i>=0: note="%s seçildi. Hareket %d • Menzil %d"%[D[army[i].kind].n,D[army[i].kind].mv,D[army[i].kind].rng]
    _draw_board()
func _can_move(u,x,y):
    if x<0 or x>=W or y<0 or y>=H or terrain[y][x]=="W" or terrain[y][x]=="M" or _at(x,y)>=0: return false
    return abs(x-u.x)+abs(y-u.y)<=D[u.kind].mv and not u.moved
func _attack(aid,tid):
    var ai=_by_id(aid); var ti=_by_id(tid)
    if ai<0 or ti<0: return
    var a=army[ai]; var t=army[ti]
    if a.team!="blue" or a.acted: note="Bu birlik saldırısını kullandı."; return
    if abs(a.x-t.x)+abs(a.y-t.y)>D[a.kind].rng: note="Hedef saldırı menzilinin dışında."; return
    _combat(aid,tid); chosen=-1
func _combat(aid,tid):
    var ai=_by_id(aid); var ti=_by_id(tid)
    if ai<0 or ti<0: return
    var a=army[ai]; var t=army[ti]
    var dmg=maxi(1,D[a.kind].atk-DEF[terrain[t.y][t.x]])
    army[ti].hp-=dmg; army[ai].acted=true; army[ai].moved=true; note="%s saldırdı: %d hasar."%[D[a.kind].n,dmg]
    if army[ti].hp<=0: _remove(tid); note+=" Düşman yok edildi!"; return
    ai=_by_id(aid); ti=_by_id(tid)
    if ai>=0 and ti>=0:
        a=army[ai]; t=army[ti]
        if abs(a.x-t.x)+abs(a.y-t.y)<=1 and D[t.kind].rng==1:
            var counter=maxi(1,D[t.kind].atk-DEF[terrain[a.y][a.x]])
            army[ai].hp-=counter; note+=" Karşı saldırı: %d."%counter
            if army[ai].hp<=0: _remove(aid)
func _remove(id):
    var i=_by_id(id)
    if i<0: return
    var king=army[i].kind=="king"; var team=army[i].team; army.remove_at(i)
    if king: ended=true; note="ZAFER! Kızıl kralı yendin." if team=="red" else "YENİLGİ! Kralın düştü."
    if chosen==id: chosen=-1
func _capture(x,y,team):
    var key="%d,%d"%[x,y]
    if sites.has(key) and sites[key].owner!=team:
        sites[key].owner=team; note="%s ele geçirildi!"%sites[key].name
func _recruit(kind):
    var i=_by_id(chosen)
    if i<0: note="Önce kendi kalendeki birliği seç."; _draw_board(); return
    var u=army[i]; var key="%d,%d"%[u.x,u.y]
    if not sites.has(key) or sites[key].kind!="castle" or sites[key].owner!="blue": note="Asker üretmek için kendi kalendeki birliği seç."; _draw_board(); return
    var cost=D[kind].cost
    if gold<cost: note="Yeterli altın yok."; _draw_board(); return
    var pos=_spawn(u.x,u.y)
    if pos.x<0: note="Kale çevresi dolu."; _draw_board(); return
    gold-=cost; _add("blue",kind,pos.x,pos.y); note="%s üretildi."%D[kind].n; _draw_board()
func _spawn(x,y):
    for o in [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1)]:
        var nx=x+o.x; var ny=y+o.y
        if nx>=0 and nx<W and ny>=0 and ny<H and terrain[ny][nx]!="W" and terrain[ny][nx]!="M" and _at(nx,ny)<0: return Vector2i(nx,ny)
    return Vector2i(-1,-1)
func _finish_turn():
    if ended or enemy_turn: return
    enemy_turn=true; chosen=-1; note="Kızıl ordu hamle yapıyor..."; _draw_board()
    await get_tree().create_timer(0.25).timeout
    await _ai_turn()
    if ended: _draw_board(); return
    turn+=1; enemy_turn=false; var income=100
    for key in sites:
        if sites[key].owner=="blue": income+=100 if sites[key].kind=="castle" else 75
    gold+=income
    for u in army: u.moved=false; u.acted=false
    note="Yeni tur! +%d altın gelir."%income; _draw_board()
func _ai_turn():
    var ids=[]
    for u in army:
        if u.team=="red": ids.append(u.id)
    for id in ids:
        if ended: return
        var ei=_by_id(id)
        if ei<0: continue
        var e=army[ei]; var tid=_nearest(e.x,e.y,"blue"); var ti=_by_id(tid)
        if ti<0: continue
        var t=army[ti]; var dist=abs(e.x-t.x)+abs(e.y-t.y)
        if dist<=D[e.kind].rng: _enemy_attack(id,tid)
        else:
            var pos=Vector2i(e.x,e.y)
            for step in range(D[e.kind].mv):
                var nxt=_step(pos,t.x,t.y)
                if nxt==pos: break
                pos=nxt
            ei=_by_id(id)
            if ei>=0: army[ei].x=pos.x; army[ei].y=pos.y; _capture(pos.x,pos.y,"red")
            ei=_by_id(id); ti=_by_id(tid)
            if ei>=0 and ti>=0:
                e=army[ei]; t=army[ti]
                if abs(e.x-t.x)+abs(e.y-t.y)<=D[e.kind].rng: _enemy_attack(id,tid)
        _draw_board(); await get_tree().create_timer(0.1).timeout
func _step(pos,tx,ty):
    var best=pos; var score=abs(pos.x-tx)+abs(pos.y-ty)
    for o in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
        var nx=pos.x+o.x; var ny=pos.y+o.y
        if nx<0 or nx>=W or ny<0 or ny>=H or terrain[ny][nx]=="W" or terrain[ny][nx]=="M" or _at(nx,ny)>=0: continue
        var d=abs(nx-tx)+abs(ny-ty)
        if d<score: score=d; best=Vector2i(nx,ny)
    return best
func _enemy_attack(aid,tid):
    var ai=_by_id(aid); var ti=_by_id(tid)
    if ai<0 or ti<0: return
    var a=army[ai]; var t=army[ti]; var dmg=maxi(1,D[a.kind].atk-DEF[terrain[t.y][t.x]])
    army[ti].hp-=dmg; note="Düşman %s saldırdı: %d hasar!"%[D[a.kind].n,dmg]
    if army[ti].hp<=0: _remove(tid)
func _nearest(x,y,team):
    var id=-1; var best=999
    for u in army:
        if u.team!=team: continue
        var d=abs(x-u.x)+abs(y-u.y)
        if d<best: best=d; id=u.id
    return id

func _draw_board():
    if tiles.is_empty(): return
    var si=_by_id(chosen); var sel={}
    if si>=0: sel=army[si]
    for y in range(H):
        for x in range(W):
            var b=tiles[y*W+x]; var t=terrain[y][x]; var color=TC[t]
            var text={"G":"OVA","F":"ORMAN","W":"SU","M":"DAĞ"}[t]; var key="%d,%d"%[x,y]
            if sites.has(key):
                text="KALE" if sites[key].kind=="castle" else "ÇİFTLİK"
                color=Color("#D7B96C") if sites[key].owner=="neutral" else (Color("#7EA8D7") if sites[key].owner=="blue" else Color("#D98276"))
            var i=_at(x,y)
            if i>=0:
                var u=army[i]; text="%s\n%s\n%d HP"%[D[u.kind].s,"MAVİ" if u.team=="blue" else "KIZIL",u.hp]
                color=Color("#4C83C5") if u.team=="blue" else Color("#B6534D")
            if not sel.is_empty() and x==sel.x and y==sel.y: color=Color("#F2D76C")
            elif not sel.is_empty() and i<0 and _can_move(sel,x,y): color=Color("#8CCB9C")
            elif not sel.is_empty() and i>=0 and army[i].team=="red" and not sel.acted and abs(x-sel.x)+abs(y-sel.y)<=D[sel.kind].rng: color=Color("#E69B83")
            b.text=text; b.add_theme_stylebox_override("normal",_tile_style(color)); b.add_theme_stylebox_override("pressed",_tile_style(color.darkened(0.15)))
    gold_ui.text="ALTIN %d"%gold; turn_ui.text="%d. TUR • %s"%[turn,"KIZIL ORDU" if enemy_turn else "MAVİ ORDU"]; note_ui.text=note
    var i=_by_id(chosen)
    if i>=0:
        var u=army[i]; unit_ui.text="%s • CAN %d/%d • HAREKET %s • SALDIRI %s"%[D[u.kind].n,u.hp,D[u.kind].hp,"KULLANILDI" if u.moved else "HAZIR","KULLANILDI" if u.acted else "HAZIR"]
    else: unit_ui.text="BİRLİK SEÇİLMEDİ"
    finish_ui.disabled=ended or enemy_turn
    for b in buy_ui: b.disabled=ended or enemy_turn
