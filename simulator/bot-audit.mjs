import {spawn} from 'node:child_process'
import {createInterface} from 'node:readline'
import {writeFileSync,readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const seed=Number(process.argv[2]||12345)
const n=Number(process.argv[3]||100)
const groups=[]
const jobs=[]
for(const b of [1,9])for(const tier of ['Base','Rare','Legendary'])
 for(const mode of b===1?['control','tune','restore']:['control','tune','extended','shop','sustain']){
 const group={b,tier,mode,data:[]}
 groups.push(group);jobs.push(group)
}
async function worker(){
 while(jobs.length){
 const {b,tier,mode,data}=jobs.shift()
 const p=spawn('lune',['run','simulator/run.luau',b,tier,n,seed,1800,120,0,'lab',100,100,mode].map(String),{windowsHide:true,stdio:['ignore','pipe','inherit']})
 const done=new Promise(r=>p.on('close',r))
 for await(const line of createInterface({input:p.stdout}))data.push(JSON.parse(line))
 assert.equal(await done,0)
 assert.equal(data.length,n)
 }
}
await Promise.all(Array.from({length:6},worker))
const base=seed===12345?JSON.parse(readFileSync('reports/MonsterRuns.json')).rows:null
const rows=['build,tier,mode,seed,clear,lastRound,reached,firstWin,seconds,damage,attackers,spellsLit,spellsDead,duplicateLinks,casts,cause,heartsBefore,core,locket']
for(const {b,tier,mode,data} of groups){
 const ref=groups.find(x=>x.mode==='control'&&x.b===b&&x.tier===tier).data
 let reach=0,first=0,won=0,better=0,worse=0,lit=0,dead=0,dup=0,hits=0,cast=0,both=0,fail={}
 for(const [i,x] of data.entries()){
 const r=ref[i]
 assert.equal(x.seed,seed+i)
 assert.equal(x.gold_left,8+x.sell_gold+x.round_gold-x.spent-x.reroll)
 if(mode==='control'&&base){
 const old=base.find(y=>y.tier===tier&&y.index===b&&y.seed===x.seed)
 assert.deepEqual(x.stages,old.stages)
 }
 const y=x.probes?.[0],z=x.stages.find(v=>v.round===(b===1?9:10))
 if(!['shop','sustain'].includes(mode)){
 assert.deepEqual(y?.inventory,r.probes?.[0].inventory)
 assert.equal(y?.seed,r.probes?.[0].seed)
 assert.deepEqual(x.stages.slice(0,x.stages.indexOf(z)<0?x.stages.length:x.stages.indexOf(z)),r.stages.slice(0,x.stages.indexOf(z)<0?x.stages.length:x.stages.indexOf(z)))
 }
 if(x.clear)won++;if(x.clear&&!r.clear)better++;if(!x.clear&&r.clear)worse++
 if(y){
 reach++;first+=Number(z.win);lit+=y.lit;dead+=y.dead;dup+=y.rod;hits+=y.attackers;cast+=z.player.casts;both+=Number(y.lit>=2)
 if(!z.win)fail[z.cause]=(fail[z.cause]||0)+1
 }
 rows.push([b,tier,mode,x.seed,+x.clear,x.round,+!!z,z?+z.win:'',z?.seconds,z?.player.damage,y?.attackers,y?.lit,y?.dead,y?.rod,z?.player.casts,z?.cause,z?.hearts,z?.active,+!!y?.heal].join(','))
 }
 console.log(b,tier,mode,'clear',won,'+',better,'-',worse,'first',first,reach,'atk',hits,'2lit',both,'dead',dead,'dup',dup,'cast',cast,JSON.stringify(fail))
}
writeFileSync('reports/BotAudit-'+seed+'.csv',rows.join('\n')+'\n')
