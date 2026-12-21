import {summarize,csv} from './monster-stats.mjs'
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const prefix=process.argv.includes('--control')?'Control35':'Adaptive35'
const {config,rows}=JSON.parse(readFileSync('reports/'+prefix+'Runs.json'))
const stages=summarize(config,rows)
assert.equal(rows.length,2700)
for(const x of rows){
 assert.equal(x.fights,x.stages.length)
 assert.equal(x.stages.filter(s=>!s.win).length,3-x.hearts)
 assert.equal(x.clear,x.stages.at(-1).win)
 for(const s of x.stages){
 const c=config[s.round-1].stats
  assert.equal(config[s.round-1].policy,'DefeatAt35s')
 assert.ok(s.seconds<=35 && (s.reason==='KO'||(s.reason==='TimeoutLoss'&&!s.win&&s.seconds===35)))
 assert.equal(c.atk,s.atk)
 assert.equal(c.hp,s.hp)
 assert.equal(c.dr,s.dr)
 }
}
for(const s of stages){
 assert.equal(rows.filter(x=>x.round>=s.round).length,s.reached)
 console.log(s.round,s.inRange,s.winPct,s.heartsLost,s.losses.slice(0,70),s.enemy_reactions)
}
writeFileSync('reports/'+prefix+'Stages.csv','\ufeff'+csv(stages))
const names=Array.from(readFileSync('tools/BuildTargets.luau','utf8').matchAll(/name\s*=\s*"([^"]+)"/g),m=>m[1])
assert.equal(names.length,9)
const groups=[]
for(let i=1;i<=9;i++){
 let counts=[]
 for(const tier of ['Base','Rare','Legendary']){
 const selected=rows.filter(x=>x.index===i&&x.tier===tier)
 assert.equal(selected.length,100)
 assert.equal(new Set(selected.map(x=>x.seed)).size,100)
 counts.push(selected.filter(x=>x.clear).length)
 groups.push(...summarize(config,selected).map(s=>({build:i,buildName:names[i-1],tier,...s})))
 }
 console.log(i,counts.join('/'))
}
console.log(stages[11])
writeFileSync('reports/'+prefix+'Groups.csv','\ufeff'+csv(groups))
