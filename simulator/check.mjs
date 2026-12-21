// Run against the local server with node simulator/check.mjs
import assert from 'node:assert/strict'
const base='http://127.0.0.1:18765'
async function request(build,tier,inspect=0) {
 const res=await fetch(base+'/run?'+new URLSearchParams({build,tier,inspect,runs:1,seed:12345,hp:1800,atk:120}),{headers:{'X-Run':'deck96'}})
 assert.equal(res.status,200)
 return (await res.text()).trim().split('\n').map(s=>JSON.parse(s))
}
const data=await request(0,'All')
assert.equal(data.length,27)
const combatSeeds=new Map()
for(const row of data){
 const [{history,...result}]=await request(row.index,row.tier,1)
 assert.deepEqual(result,row)
 assert.equal(history.length,row.fights)
 assert.equal(row.hero_passive,false)
 assert.equal(row.gold_left,8+row.round_gold+row.sell_gold-row.spent-row.reroll)
 assert.equal(row.gold_left,history.at(-1).gold)
 assert.equal(row.sell_gold,history.reduce((n,h)=>n+h.sell_gold,0))
 assert.equal(history.reduce((sum,h)=>sum+h.links,0),row.links)
 assert.ok((row.lit||0)<=(row.spells||0))
 let stage=1,hearts=3
 const attempts={}
 for(const h of history){
  const key=stage+'-'+(attempts[stage]=(attempts[stage]||0)+1)
  if(combatSeeds.has(key))assert.equal(h.combat_seed,combatSeeds.get(key))
  combatSeeds.set(key,h.combat_seed)
  assert.equal(h.gold,h.opening_gold+h.sell_gold-h.buy_gold-h.reroll_gold)
  const active=h.bag.filter(v=>Object.keys(v.cells).length).map(v=>v.name)
  for(const line of h.log.filter(t=>t.startsWith('Place '))){
   const id=active.indexOf(line.slice(6,line.lastIndexOf(' at ')))
   assert.notEqual(id,-1)
   active.splice(id,1)
  }
  assert.equal(h.round,stage)
  assert.equal(h.log.some(line=>line.startsWith('All-in')),stage===12)
  assert.equal(h.log.some(line=>line.startsWith('Survival')),hearts===1&&stage<12)
  if(stage===12||hearts===1)assert.ok(!h.log.some(line=>line.startsWith('Lock ')))
  if(h.win)stage++;else hearts--
  assert.equal(h.hearts,hearts)
  const cells=h.bag.flatMap(v=>Object.values(v.cells))
  assert.equal(h.log.filter(s=>/^(BuffSelf|BuffTarget|ActivateTarget|ListenHit) · /.test(s)).length,h.links)
  for(const slot of cells){
   const x=(slot-1)%8,y=Math.floor((slot-1)/8)
   assert.ok(slot>=1&&slot<=48)
   if(row.tier==='Base')assert.ok(x>=1&&x<=6&&y>=1&&y<=4)
   if(row.tier==='Rare')assert.ok((y>=1&&y<=4)||x===3||x===4)
  }
  assert.equal(new Set(cells).size,cells.length)
  assert.ok(h.gold>=0)
 }
 assert.equal(row.clear,stage===13)
 assert.ok(row.clear||hearts===0)
}
console.log('27 deterministic replays passed')
