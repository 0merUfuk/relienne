import sys
D=sys.argv[1]
exec(open(D+'/gen.py').read().split("S={}")[0].replace("D=sys.argv[1]","D='"+D+"'"))
css='''<style>.sheet{position:absolute;inset:0;background:var(--wall);color:var(--l1);padding:34px 40px;display:grid;grid-template-columns:1fr 1fr 1fr;gap:28px}
.blk h5{font-size:11px;font-weight:600;color:var(--l3);text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px}
.blk{display:flex;flex-direction:column;gap:10px}.sw{display:flex;gap:8px;flex-wrap:wrap}.sw div{width:86px}.sw i{display:block;height:44px;border-radius:8px;border:.5px solid var(--edge)}.sw b{display:block;font-size:11px;margin-top:4px}.sw small{font-size:10px;color:var(--l3)}
.ty div{display:flex;align-items:baseline;gap:12px;border-bottom:.5px solid var(--sep);padding:6px 0}.ty small{width:120px;color:var(--l3);font-size:10.5px;flex:none}
.cmp{display:flex;gap:10px;align-items:center;flex-wrap:wrap}.lab{font-size:10.5px;color:var(--l3);margin-top:2px}
.side.mini{margin:0;width:240px}.print.mini img{height:96px}.print.mini{width:170px}.print.mini .ql{top:66px}
</style>'''
def sheet(theme):
    sw=[('Wall','var(--wall)','60% · background'),('Card','var(--card)','30% · surfaces'),('Sidebar','var(--side)','30% · glass'),('Fill','var(--fill)','30% · groups'),('Ink','var(--l1)','text 88%'),('Ink 2','var(--l2)','text 56%'),('Ink 3','var(--l3)','text 36%'),('Vermilion','var(--acc)','10% · signature')]
    s=''.join(f'<div><i style="background:{c}"></i><b>{n}</b><small>{d}</small></div>' for n,c,d in sw)
    ty=[('Display · New York 30','<span class="serif" style="font-size:30px;font-weight:500">Hang your first game</span>'),('Section · New York 22','<span class="serif" style="font-size:22px;font-weight:500">Environment</span>'),('Label · New York 15','<span class="serif" style="font-size:15px;font-weight:500">Sunset light</span>'),('Title · SF Pro 15 bold','<b style="font-size:15px">Skyscraper Cleaners</b>'),('Body · SF Pro 13','<span>The slice session asks what’s missing.</span>'),('Caption · SF Pro 11','<span style="font-size:11px;color:var(--l2)">4 locked · 2 chosen</span>'),('Facts · SF Mono 11','<span class="mono" style="font-size:11px;color:var(--l3)">iter-101 · 29 Nov · $0.42</span>')]
    t=''.join(f'<div><small>{a}</small>{b}</div>' for a,b in ty)
    icons=''.join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:4px;width:118px;color:var(--l1);text-align:center">{ic(k,18)}<span class="lab">{n}</span></div>' for k,n in [('need','exclamationmark.circle'),('all','square.grid.2x2'),('sun','sun.max'),('tower','building'),('tool','wrench'),('ui','macwindow'),('char','person'),('game','gamecontroller'),('search','magnifyingglass'),('insp','sidebar.right'),('branch','arrow.triangle.branch'),('folder','folder')])
    body=f'''<div class="sheet">
<div class="blk"><h5>Palette · {"Light" if theme=="light" else "Dark"}</h5><div class="sw">{s}</div>
<h5 style="margin-top:12px">Type</h5><div class="ty">{t}</div>
<h5 style="margin-top:12px">Shape and spacing</h5><div style="font-size:12px;color:var(--l2);line-height:1.7">4-pt grid · gutters 22 / 26 / 30<br>Radii: prints 6 · rows 7 · groups 10 · sidebar 12 · cards 14 · window 16 · controls capsule<br>Shadow: prints and cards only, never chrome</div></div>
<div class="blk"><h5>Sidebar</h5>{side()}<h5>Icons · SF Symbols</h5><div class="cmp" style="gap:4px">{icons}</div></div>
<div class="blk"><h5>Toolbar controls</h5><div class="cmp"><div class="seg"><span class="on">Now</span><span>Timeline</span></div><div class="tbtn">{ic("search")}<span>Search</span></div><div class="tbtn on">{ic("insp")}</div></div><div class="cmp"><div class="tbtn searchf">{ic("search")}<span>sunset</span></div></div>
<h5>Buttons and marks</h5><div class="cmp"><span class="btnp">Open Page</span><span class="btns">Choose Folder…</span><span class="badge" style="margin:0">1</span></div><div class="cmp"><span class="pin"><i></i>Locked</span><span class="pin ch"><i></i>Chosen</span><span class="pin cd"><i></i>Candidate</span><span class="kick">Needs you</span></div>
<h5>Print states</h5><div class="cmp">{card("noon","Default","iter-101","L","mini")}{card("sunset","Selected","iter-101","L","mini sel")}</div><div class="cmp">{card("morning","Hover","iter-100","L","mini hov")}{card("haze","New","just now","L","mini new")}</div>
<h5>Feedback</h5><div class="infobar" style="margin:0">{ic("branch")}<p><b>Info bar.</b> Calm, inline, one action.</p></div>
<div class="ev you" style="border:0"><i></i><div><b>You</b> locked the four light sets<small>Activity row · 19:05</small></div></div></div>
</div>'''
    return f'<link rel="stylesheet" href="ds.css">{css}<body class="{theme}" style="width:1600px;height:1000px">{body}</body>'
for th in ['light','dark']: open(f'{D}/01-system-{th}.html','w').write(sheet(th))
