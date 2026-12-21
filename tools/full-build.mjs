import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const {builds}=JSON.parse(readFileSync('reports/FullBuild.json','utf8'))
const notes=[
['รับแล้วสวน','Juggernaut Plate เปิดด้วย Block ส่วน Briar Fang ให้ Spike ตั้งแต่เริ่ม Spiral Lance แทง 210% ATK และเติม Spike อีก 4 สแต็ก พร้อม Spiked Targe ที่เติมทั้ง Block และ Spike','เด่นเมื่อคู่ต่อสู้ตีถี่ หุ่นไม่โจมตีจึงไม่เห็นดาเมจสวน ระวังอาวุธเจาะ Block'],
['แทงทะลุแนวรับ','Runic Excalibur 250% และ Phantom Rapier 170% ATK โจมตีโดนแน่นอนและทะลุ Block ทั้งคู่ Banner ช่วยเพิ่มดาเมจ ส่วน Titan’s Bulwark เติม Block 600% ATK ต่อครั้ง','ลด HP บอสเฉลี่ยมากที่สุด แม้ DPS หุ่นอยู่กลางกลุ่ม ต้องอยู่ถึงรอบโล่แรกซึ่งมีคูลดาวน์พื้นฐาน 2.6 วินาที'],
['เผาและฟื้นตัวระยะประชิด','Sunfire Core เปิด Burn 6 สแต็ก แล้ว Bloodletter Dirk ตีถี่เพื่อกระตุ้นไฟ Molten Warhammer ตี 225% พร้อม Stun ส่วน Crimson Executioner ตี 275% และเสริม Vamp กับ Bleed','ใช้พื้นที่น้อย แต่ค้อนและขวานมีคูลดาวน์พื้นฐานเกิน 2 วินาทีทั้งคู่ ถ้าถูกเร่งดาเมจช่วงเปิดอาจฟื้นตัวไม่ทัน'],
['สะสมพิษและลดการฟื้นเลือด','Snare Net เปิด Poison 6 พร้อม Freeze และ Bleed จากนั้น Greatbow และ Cobra เติมพิษครั้งละ 5 สแต็ก ส่วน Stiletto เติมอีก 3 ธนูช่วยลดการรักษา','พิษคิดทุก 2 วินาที จึงต้องรอดให้ทันหลายรอบ เหมาะกับไฟต์ยาวที่ศัตรูพึ่งการรักษา'],
['ยิงเร็วและแม่นยำ','Gale Sovereign Bow 205% และ Starshot Recurve 240% ATK ยิงโดนแน่นอนทั้งคู่ Starshot เจาะ Block ได้ด้วย ใช้ Quiver, Signet และ Prism ช่วยเร่งรอบยิงตาม Socket','ดาเมจเปิด 5 วินาทีและ DPS หุ่นสูงสุด แต่ไม่มีชิ้นให้ Block โดยตรง จึงเสี่ยงเมื่อเจอศัตรูที่สวนแรง'],
['ยิงเจาะและหลบหลีก','Solar Arbalest ยิง 215% ทะลุ Block พร้อม Burn และ Bleed ส่วน Stiletto สะสมพิษ Phantom Shroud เปิด Block และให้ Dodge กับ Agility ขณะที่ Halo เพิ่มพลังให้เป้าหมายในช่องกลาง','มีทั้งการป้องกันและดาเมจหลายทาง แต่เสียพื้นที่ 8 ช่องให้ Halo จึงควรตรวจว่า Socket ตรงกับอาวุธหลัก'],
['เวทระเบิดทะลุ Block','Staff และ Inferno Codex เป็นตัวเรียกเวท Singularity Core ตี 480% ATK โดนแน่นอน เจาะ Block พร้อม Burn 10 และ Stun','แรงต่อครั้งมาก แต่ Core ไม่มีคูลดาวน์ของตัวเอง ต้องเชื่อมช่อง ActivateTarget ของตัวเรียกเวท การวางผิดทำให้เสียพื้นที่ 9 ช่อง'],
['โล่ควบคู่เวทเจาะ','Grand Arcane Sanctum ให้ Block 380% ATK และเรียกเวท ร่วมกับ Permafrost Rod ที่เติม Freeze ตัวหลักคือ Astral Nova 275% ATK ซึ่งโจมตีโดนแน่นอนและเจาะ Block ส่วน Rime เสริม Freeze','ใช้เพียง 19 ช่องและเปิดเกมแรง เป็นชุดเดียวที่ชนะบอสได้ในตัวอย่างนี้ 2 ครั้งจาก 100 ครั้ง ยังสรุปความเหนือกว่าจากจำนวนชนะอย่างเดียวไม่ได้'],
['เร่งไฟและคุมจังหวะ','Sunfire Core ปู Burn ก่อน Pyromancer Grand Rod เรียก Meteor 310% ATK พร้อม Burn 8 หรือ Blizzard 220% พร้อม Freeze, Seal และ Stun ส่วน Vestments ให้ Block และ Regen ตั้งแต่เปิด','ดาเมจหุ่นสูง แต่เวททั้งสองต้องพึ่งช่องเรียกของ Rod และไม่มีตัวเจาะ Block โดยตรง']
]
const num=x=>Math.round(x).toLocaleString('en-US')
const colors=['#a8e4cb','#ffce80','#a9cdff','#f1abc4','#cbb6ff','#dedc95']
let rows='',cards=''
for(const [i,b] of builds.entries()){
 const r=b.results,[role,how,tip]=notes[i],dps=r.dummy/1000, dmg=r.direct+r.proc+r.poison
 assert.equal(b.grid.length,48)
 let items='',grid=''
 for(const [j,c] of b.details.entries()){
 assert.equal(b.grid.filter(x=>x===c.id).length,c.footprint.length)
 items+='<div><b style="background:'+colors[j]+'">'+(j+1)+'</b> '+c.name+' <small>· '+c.footprint.length+' ช่อง</small></div>'
 }
 for(const x of b.grid){
 const j=b.details.findIndex(c=>c.id===x)
 grid+='<b style="background:'+(colors[j]|| (x==='-'?'transparent':'#e9edee'))+'">'+(j<0?'':j+1)+'</b>'
 }
 rows+='<tr><td><a href="#b'+i+'">'+b.name+'</a></td>'+[b.cells,num(r.early/100),num(dps),num(dmg/100),num(r.lost/100),(r.ticks/2000).toFixed(2),r.wins].map(v=>'<td>'+v+'</td>').join('')+'</tr>'
 cards+='<article id="b'+i+'"><small>0'+(i+1)+' &nbsp; '+b.class+' / '+b.tier+' · ใช้ '+b.cells+' ช่อง</small><h2>'+b.name+'</h2><strong>'+role+'</strong><p>'+how+'</p><section><aside>'+grid+'</aside><div>'+items+'</div></section><p>'+tip+'</p><footer>บอสต่อไฟต์เฉลี่ย · ตีตรง '+num(r.direct/100)+' · พิษ '+num(r.poison/100)+' · ไฟและหนามรวม '+num(r.proc/100)+' · HP บอสที่ลดสุทธิ '+num(r.lost/100)+'</footer></article>'
}
writeFileSync('reports/FullBuild.html',`<!doctype html><html lang="th"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Full Build · 9 ชุด</title><style>
body{background:#f1f5f5;color:#153446;font:16px/1.65 'Segoe UI',Tahoma,sans-serif;max-width:990px;margin:4% auto;padding:0 14px}h1,h2{line-height:1.2;margin:.4em 0}small,footer,strong,a{color:#096d65}article,header{background:white;border:1px solid #d6e1e2;padding:3%;border-radius:16px;margin:20px 0;break-inside:avoid}section{display:flex;align-items:center;gap:5%;flex-wrap:wrap;background:#f8fafb;padding:12px;border-radius:12px}aside{display:grid;grid-template-columns:repeat(8,1fr);gap:2px;width:min(100%,258px)}b{display:inline-grid;place-content:center;aspect-ratio:1;border-radius:4px;font-size:14px}div b{width:23px}table{width:100%;font-size:14px;border-collapse:collapse}th,td{text-align:right;white-space:nowrap;padding:7px;border-bottom:1px solid #d6e1e2}td:first-child,th:first-child{text-align:left}footer{border-top:1px solid #dae3e4;padding-top:10px;font-size:14px}@media print{body{font-size:12px;margin:0}table{font-size:10px}*{print-color-adjust:exact}aside{width:165px}article{padding:12px}}
</style><header><small>OVERGEARED HERO &nbsp; / &nbsp; COMBAT LAB</small><h1>Full Build ทั้ง 9 ชุด</h1>วัดพลังเมื่อมีของครบตาม BuildTargets โดยใช้ผังเดียวต่อชุด ไม่มีของเสริม Pet, Gear หรือ Hero Passive ใช้ HP 1,800 · ATK 120 · Block 150 · Crit 8% ทุกชุด ทดสอบชุดละ 100 Seed ต่อเป้าหมาย รวม 1,800 ไฟต์
<p>Gale ทำดาเมจต่อวินาทีสูงสุดกับหุ่นฝึก ส่วน Colossus ลด HP บอสได้มากที่สุดเฉลี่ยต่อไฟต์ อาวุธทั้งคู่ของ Colossus เจาะ Block ได้</p>
<div style="overflow:auto"><table><tr><th>เลือกดูผัง</th><th>ช่อง</th><th>หุ่น 5 วิ</th><th>DPS 10 วิ</th><th>ตีบอส</th><th>HP ลด</th><th>วิ/ไฟต์</th><th>ชนะ %</th></tr>${rows}</table></div>
<p>หุ่นฝึกไม่มี Block ไม่โจมตี วัดดาเมจสะสม 5 วินาทีและเฉลี่ยต่อวินาทีใน 10 วินาทีแรก บอส R12 Ancient Treant Lord มี HP 6,864 · Block 537 · ATK 507 คอลัมน์ตีบอสนับดาเมจจาก Replay ก่อนหักโล่ ส่วน HP ลดวัดเลือดที่หายสุทธิเมื่อจบไฟต์ ค่าทั้งคู่เฉลี่ยต่อครั้ง</p>
<p>เริ่มที่บอสทันที จึงใช้ประเมินการต่อสู้เมื่อของครบเท่านั้น โอกาสผ่าน 12 ด่านและความยากในการซื้อของต้องวัดแยก ผังใช้ Rare 36 หรือ Legendary 48 ตามตัวอย่างที่ตรวจตำแหน่งแล้ว จำนวนช่องรวมอย่างเดียวบอกไม่ได้ว่าจัดลงกระเป๋าเล็กสุดใบไหน</p>
<small>เลขในผังตรงกับรายการของ สีเทาคือช่องว่าง เปอร์เซ็นต์โจมตีอิง ATK ก่อนบัฟและการป้องกัน ชื่อไอเทมใช้ตามเกม</small></header>${cards}
<article><h2>วิธีอ่านดาเมจสถานะ</h2>Burn มีโอกาส 50% ทำดาเมจเพิ่มเมื่อโจมตีโดน ส่วน Spike มีโอกาส 50% สวนเมื่อโดนตี สูงสุด 5 ครั้งต่อ 2 วินาที Poison ทำงานทุก 2 วินาที ทั้งสามเริ่มที่ 10% ATK ต่อสแต็กต่อครั้ง ก่อนตัวคูณ Berserk ส่วน Bleed จำกัดเพดานการฟื้น HP หลังเสียเลือด<br>ข้อมูลจาก BuildTargets, ItemCatalog และ CombatSimulator · Seed 12345–12444 ผ่าน Trial.seed รอบ 12 ครั้งที่ 1 ใช้ชุดเดียวกันทุก Build</article></html>`)
