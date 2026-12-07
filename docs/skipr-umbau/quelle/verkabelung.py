import sys
# Verkabelungsplan MKS SKIPR, Lage der Anschluesse grob wie auf dem Board (Pinout Makerbase V1.0_002)
BG='#0b1226'; CARD='#121d3a'; LINE='#26386b'; TXT='#e8edf9'; MUT='#9aa8cc'; ACC='#2f6bff'; OK='#5fd08f'; WARN='#f2c26b'
def box(x,y,w,h,label,pin,use,col):
    on = use is not None
    bc = col if on else LINE; bg = '#16264d' if on else CARD
    return f'''<div class="c" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;border-color:{bc};background:{bg}">
<b style="color:{col if on else MUT}">{label}</b><span>{pin}</span>{f'<i>{use}</i>' if on else ''}</div>''' , (x,y,w,h,use,col) if on else None
def page(title, sub, items, legend):
    boxes=[]; uses=[]
    for it in items:
        h,u = box(*it); boxes.append(h)
        if u: uses.append(u)
    return f'''<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body{{margin:0;background:{BG};color:{TXT};font:15px/1.35 -apple-system,"Segoe UI",Roboto,sans-serif}}
.wrap{{padding:22px 26px;width:1348px}}
h1{{font-size:24px;margin:0 0 4px}} .sub{{color:{MUT};margin:0 0 16px}}
.board{{position:relative;width:1340px;height:560px;border:2px solid {LINE};border-radius:18px;background:#0d1a36}}
.c{{position:absolute;border:2px solid;border-radius:8px;box-sizing:border-box;padding:4px 6px;text-align:center;display:flex;flex-direction:column;justify-content:center}}
.c b{{font-size:14px}} .c span{{font-size:12px;color:{MUT}}} .c i{{font-size:11.5px;font-style:normal;color:{TXT};line-height:1.15;margin-top:2px}}
.name{{position:absolute;left:560px;top:400px;font-size:30px;font-weight:700;color:{ACC}}}
.name small{{display:block;font-size:15px;color:{MUT};font-weight:400}}
table{{border-collapse:collapse;margin-top:18px;width:1340px}} td,th{{border-bottom:1px solid {LINE};padding:7px 10px;text-align:left;vertical-align:top}}
th{{color:{MUT};font-weight:600}} td.k b{{font-size:15px}} .dot{{display:inline-block;width:12px;height:12px;border-radius:3px;margin-right:8px;vertical-align:-1px}}
.foot{{color:{MUT};font-size:13px;margin-top:12px}}
</style></head><body><div class="wrap"><h1>{title}</h1><p class="sub">{sub}</p>
<div class="board">{''.join(boxes)}<div class="name">MKS SKIPR V1.0<small>Sicht von oben, Anschlüsse wie auf dem Board beschriftet</small></div></div>
<table><tr><th style="width:190px">Anschluss</th><th style="width:150px">Pin (Klipper)</th><th>Was wird angeschlossen</th></tr>
{''.join(f'<tr><td class="k"><span class="dot" style="background:{c}"></span><b>{l}</b></td><td>{p}</td><td>{u}</td></tr>' for (l,p,u,c) in legend)}
</table><p class="foot">{FOOT}</p></div></body></html>'''
FOOT='Pinout: Makerbase MKS SKIPR V1.0_002 (github.com/makerbase-mks/MKS-SKIPR). Pins wie in der printer.cfg aus dem Config Creator / 3D-Artmaker Installer. Ohne Gewähr: vor dem Einschalten jede Leitung prüfen, Board stromlos stecken.'
def items(v):
    two = v=='2in1'
    M=ACC; H='#e58a5b'; F=OK; S=WARN; P='#b58cff'
    it = [
      # Lueftersockel oben links
      (40,20,80,78,'VOUT0','Dauer-V',None,M),(126,20,80,78,'VOUT1','Dauer-V',None,M),(212,20,80,78,'VOUT2','Dauer-V',None,M),
      (298,20,80,78,'FAN0','PA2','Hotend-Kühler',F),
      (384,20,80,78,'FAN1','PA1', None if two else 'Bauteillüfter',F),
      (470,20,80,78,'FAN2','PA0','Treiberlüfter',F),
      # Treiberreihe
      (580,20,92,78,'X','X-MOTOR','Motor X',M),(678,20,92,78,'Y','Y-MOTOR','Motor Y',M),
      (776,20,92,78,'Z1','Z1-MOTOR1','Motor Z',M),(874,20,92,78,'Z1','Z1-MOTOR2',None,M),
      (972,20,92,78,'E0','E0-MOTOR','BMG links (T0)' if two else 'BMG',M),
      (1070,20,92,78,'Z2','Z2-MOTOR','BMG rechts (T1)' if two else None,M),
      (1168,20,72,78,'Z3','',None,M),(1246,20,72,78,'Z4','',None,M),
      # Heizungen links
      (20,120,120,62,'HE2','PA3',None,H),(20,192,120,62,'HE1','PB0','Bauteillüfter (VIN)' if two else None,F if two else H),
      (20,264,120,62,'HE0','PB1','Heizpatrone',H),(20,340,120,90,'HOT-BED','PD12','Heizbett',H),(20,442,120,90,'POWER','DC 24 V','Netzteil',H),
      # Thermistoren
      (420,170,80,78,'TB','PC0','Bett-Fühler',H),(506,170,80,78,'TH2','PC3',None,H),(592,170,80,78,'TH1','PC2',None,H),(678,170,80,78,'TH0','PC1','Hotend-Fühler',H),
      # Endstops und Co.
      (780,170,74,78,'X-','PA14','Endschalter X',S),(860,170,74,78,'Y-','PA15','Endschalter Y',S),(940,170,74,78,'Z-','PB15','Endschalter Z',S),
      (1020,170,80,78,'MTDET','PA13','DMS / ADS-EMU',P),(1106,170,80,78,'NpixL','PC5','LED-Streifen',P),(1192,170,74,78,'Z+','PB14','Z max (opt.)',S),
      # EXP1 und 3D Touch
      (1060,300,130,96,'EXP1','D6 PE15 / D4 PD9','Filamentschalter' if two else None,S),
      (1210,300,110,96,'3D TOUCH','PA8','Reset ADS-EMU',P),
    ]
    return it
def legend(v):
    two = v=='2in1'
    M=ACC; H='#e58a5b'; F=OK; S=WARN; P='#b58cff'
    L=[('X-MOTOR','PC14 / CS PE6','Schrittmotor X',M),('Y-MOTOR','PE5 / CS PE3','Schrittmotor Y',M),('Z1-MOTOR1','PE1 / CS PB7','Schrittmotor Z',M)]
    if two:
        L+= [('E0-MOTOR','PB5 / CS PB3','BMG links (T0, extruder), 415 Steps/mm',M),('Z2-MOTOR','PD6 / CS PD4','BMG rechts (T1, extruder_stepper extruder1), 415 Steps/mm',M)]
    else:
        L+= [('E0-MOTOR','PB5 / CS PB3','BMG-Extruder (extruder), 415 Steps/mm',M)]
    L+= [('HE0','PB1','Heizpatrone des Hotends',H),('TH0','PC1','Thermistor des Hotends (NTC 100K)',H),('HOT-BED','PD12','Heizbett',H),('TB','PC0','Thermistor des Heizbetts (EPCOS 100K)',H)]
    if two:
        L+= [('HE1','PB0','Bauteillüfter: drei Radiallüfter für die Netzteilspannung (Heizausgang, immer VIN, verträgt mehr Strom als FAN1)',F)]
    else:
        L+= [('FAN1','PA1','Bauteillüfter (Radiallüfter). Spannung mit dem Jumper F1PWR wählen: VIN (24 V), 12 V oder 5 V wie der Lüfter',F)]
    L+= [('FAN0','PA2','Kühlkörper-Lüfter des Hotends (läuft ab 50 °C). Jumper F0PWR wie der Lüfter',F),('FAN2','PA0','Lüfter der Schrittmotortreiber. Jumper F2PWR wie der Lüfter',F),
         ('X- / Y- / Z-','PA14 / PA15 / PB15','Endschalter X, Y und Z (unten)',S)]
    if two: L+= [('EXP1','D6 = PE15, D4 = PD9','Filamentschalter links (T0) an D6, rechts (T1) an D4, dazu GND',S)]
    L+= [('MTDET','PA13','Sonde: DMS über den ADS-EMU (Signal)',P),('3D TOUCH','PA8','Reset des ADS-EMU (probe_reset)',P),('NpixL','PC5','LED-Streifen (Neopixel, 10 LEDs), optional',P),('Z+','PB14','Z-Max-Schalter (RF2000 / v2), optional, in der Config auskommentiert',S)]
    return L
v=sys.argv[1]
if v=='2in1':
    t='Verkabelung MKS SKIPR: 2in1-Hotend mit zwei BMG'; s='Zwei BMG-Extruder fördern in eine Düse (z. B. BIQU ZSYong 2in1), drei Radiallüfter als Bauteillüfter.'
else:
    t='Verkabelung MKS SKIPR: ein BMG-Extruder (Single)'; s='Ein BMG-Extruder, ein Hotend, ein Radiallüfter als Bauteillüfter. Gilt für RF1000, RF2000 und RF2000 v2.'
open(f'{v}.html','w').write(page(t,s,items(v),legend(v)))
