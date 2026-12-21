import {spawn,execFileSync} from 'node:child_process'
import {writeFileSync} from 'node:fs'
import {createInterface} from 'node:readline'
import assert from 'node:assert/strict'
const n=Number(process.argv[2]||100)
const seed=Number(process.argv[3]||12345)
const ko=process.argv[5]==='ko'
const policy=process.argv[4]||'adaptive'
assert.ok(['control','adaptive'].includes(policy))
assert.ok(Number.isInteger(n)&&n>=1&&n<=1000)
assert.ok(Number.isInteger(seed)&&seed>=1&&seed+n-1<=2147483647)
const config=execFileSync('lune',['run','simulator/run.luau','monsters']).toString().trim().split(/\r?\n/).map(x=>JSON.parse(x))
let jobs=Array.from({length:9},(_,i)=>i+1),rows=[]
async function worker(){
while(jobs.length){
const b=jobs.shift()
const p=spawn('lune',['run','simulator/run.luau',String(b),'All',String(n),String(seed),'1800','120','0','lab','100','100',policy,ko?'ko':'normal'],{windowsHide:true,stdio:['ignore','pipe','inherit']})
const done=new Promise(r=>p.on('close',r))
for await(const line of createInterface({input:p.stdout}))rows.push(JSON.parse(line))
assert.equal(await done,0)
}}
await Promise.all(Array.from({length:5},worker))
assert.equal(rows.length,n*27)
rows.sort((a,b)=>a.index-b.index||a.tier.localeCompare(b.tier)||a.seed-b.seed)
let all=rows.flatMap(r=>r.stages)
for(const c of config){
let f=all.filter(y=>y.round===c.round),t=f.map(x=>x.seconds).sort((a,b)=>a-b)
if(f.length)console.log(c.round,f.length,Math.round(100*f.filter(x=>x.win).length/t.length), (t.reduce((a,b)=>a+b)/t.length).toFixed(2),t[t.length>>1],f[0].hp,f[0].atk)
}
console.log('clears',rows.filter(x=>x.clear).length)
if(n===100&&seed===12345)writeFileSync('reports/'+(policy==='control'?'Control35Runs':'Adaptive35Runs')+(ko?'KO':'')+'.json',JSON.stringify({config,rows}))
