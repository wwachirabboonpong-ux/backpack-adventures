import assert from 'node:assert/strict'
import {readFileSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
const builds=execFileSync('lune',['run','simulator/run.luau','list']).toString().trim().split(/\r?\n/).map(x=>JSON.parse(x))
const keys=['BotControl','AdaptiveRuns','BotControlKO','AdaptiveRunsKO']
const sets=keys.map(k=>JSON.parse(readFileSync('reports/'+k+'.json')))
const table=['build,tier,runs,old_clears,new_clears,delta_pp,gained,lost,old_ko_only,new_ko_only,old_r9_timeout,new_r9_timeout,old_r9_no_damage,new_r9_no_damage']
const raw=['build,tier,seed,old_clear,new_clear,old_final_round,new_final_round,old_ko_only,new_ko_only,old_r9_result,new_r9_result']
const total=Array(11).fill(0)
for(const s of sets){
 assert.deepEqual(s.config,sets[0].config)
 assert.equal(s.rows.length,2700)
}
for(const build of builds)for(const t of ['Base','Rare','Legendary']){
 const groups=sets.map(s=>s.rows.filter(x=>x.tier===t&&x.index===build.index).sort((a,b)=>a.seed-b.seed))
 const sums=Array(11).fill(0)
 for(const g of groups)assert.equal(g.length,100)
 for(let i=0;i<100;i++){
  const [a,b,c,d]=groups.map((g,j)=>{
   const x=g[i]
   assert.equal(x.seed,12345+i)
   assert.equal(x.gold_left,8+x.sell_gold+x.round_gold-x.spent-x.reroll)
   assert.equal(x.hearts,3-x.stages.filter(y=>!y.win).length)
   assert.equal(x.clear,x.stages.at(-1).win)
   if(j>=2)assert.ok(x.stages.every(y=>!y.win||y.reason==='KO'))
   return x
  })
  const [r,s]=[a,b].map(x=>x.stages.find(y=>y.round===9&&y.win))
  const vals=[+a.clear,+b.clear,b.clear-a.clear,+(!a.clear&&b.clear),+(a.clear&&!b.clear),+c.clear,+d.clear,+(r?.reason==='SurviveToWin'),+(s?.reason==='SurviveToWin'),+(r?.player.damage===0),+(s?.player.damage===0)]
  vals.forEach((x,j)=>{sums[j]+=x;total[j]+=x})
  raw.push([build.name,t,a.seed,+a.clear,+b.clear,a.round,b.round,+c.clear,+d.clear,r?.reason,s?.reason].join(','))
 }
 console.log(build.index,t,...sums.slice(0,7))
 table.push([build.name,t,100,...sums].join(','))
}
console.log('totals',total)
writeFileSync('reports/AdaptiveComparison.csv','\ufeff'+table.join('\n')+'\n')
writeFileSync('reports/AdaptiveSeeds.csv','\ufeff'+raw.join('\n')+'\n')
