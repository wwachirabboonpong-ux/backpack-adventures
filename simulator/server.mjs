import {createServer} from 'node:http'
import {readFileSync} from 'node:fs'
import {spawn,execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
const cwd=fileURLToPath(new URL('../',import.meta.url))
const port=18765,host='127.0.0.1:'+port,base='http://'+host
const opts={cwd,windowsHide:true}
const cmd=['run','simulator/run.luau']
const list=execFileSync('lune',[...cmd,'list'],opts).toString().trim().split(/\r?\n/).map(x=>JSON.parse(x))
const open=()=>{if(process.argv.includes('--open')) spawn('rundll32.exe',['url.dll,FileProtocolHandler',base],opts).unref()}
let busy=false
const server=createServer((req,res)=>{
 res.setHeader('Cache-Control','no-store')
 res.setHeader('X-Frame-Options','DENY')
 res.setHeader('Cross-Origin-Resource-Policy','same-origin')
 const fail=(code,t)=>{res.writeHead(code);res.end(t)}
 if(req.headers.host!==host||req.method!=='GET')return fail(403,'Local only')
 const u=new URL(req.url,base)
 if(u.pathname==='/monsters'){res.setHeader('Content-Type','text/html; charset=utf-8');return res.end(readFileSync(new URL('monsters.html',import.meta.url)))}
 if(u.pathname==='/monster-stats.mjs'){res.setHeader('Content-Type','text/javascript');return res.end(readFileSync(new URL('monster-stats.mjs',import.meta.url)))}
 if(u.pathname==='/benchmark'){
  try{const data=readFileSync(new URL(u.searchParams.get('policy')==='control'?'../reports/Control35Runs.json':'../reports/Adaptive35Runs.json',import.meta.url));res.setHeader('Content-Type','application/json');return res.end(data)}
  catch{return fail(404,'No benchmark')}
 }
 if(u.pathname==='/stages'){
  try{const stages=execFileSync('lune',[...cmd,'monsters'],opts).toString().trim().split(/\r?\n/).map(x=>JSON.parse(x));return res.end(JSON.stringify(stages))}
  catch{return fail(500,'Stage config error')}
 }
 if(u.pathname==='/'){res.setHeader('Content-Type','text/html; charset=utf-8');return res.end(readFileSync(new URL('index.html',import.meta.url)))}
 if(u.pathname==='/builds')return res.end(JSON.stringify(list))
 if(u.pathname!=='/run'||req.headers['x-run']!=='deck96')return fail(404,'Not found')
 const q=u.searchParams
 const num=(k,min,max)=>{const n=Number(q.get(k));return q.has(k)&&Number.isInteger(n)&&n>=min&&n<=max?n:null}
 const b=num('build',0,list.length),tier=q.get('tier'),runs=num('runs',1,1000),seed=num('seed',1,2147483647),hp=num('hp',100,100000),atk=num('atk',10,10000),inspect=q.get('inspect')==='1'
 if(b===null||!['All','Base','Rare','Legendary'].includes(tier)||!runs||!seed||!hp||!atk||seed+runs-1>2147483647||(inspect&&(!b||tier==='All'||runs!==1)))return fail(400,'Invalid simulation settings')
 const lab=q.get('mode')==='lab'
 const scales=lab?[num('monsterHp',25,300),num('monsterAtk',25,300)]:[]
 if(lab&&(inspect||scales.includes(null)))return fail(400,'Invalid monster settings')
 if(busy)return fail(409,'Simulation running. Wait for it to finish.')
 busy=true
 const child=spawn('lune',[...cmd,b,tier,runs,seed,hp,atk,inspect?1:0,...(lab?['lab',...scales]:[])].map(String),opts)
 let error=''
 child.stderr.on('data',s=>error+=s)
 child.on('error',e=>error=e.message)
 res.setHeader('Content-Type','application/x-ndjson')
 child.stdout.pipe(res,{end:false})
 res.on('close',()=>{if(child.exitCode===null&&!res.writableEnded)child.kill()})
 child.on('close',code=>{busy=false;if(!res.writableEnded&&!res.destroyed)res.end(code?JSON.stringify({error:error.slice(0,400)||'Runner stopped'})+'\n':'')})
})
server.on('error',async e=>{
 if(e.code==='EADDRINUSE'&&await fetch(base+'/builds').then(r=>r.text()).catch(()=>null)===JSON.stringify(list))open()
 else throw e
})
server.listen(port,'127.0.0.1',()=>{console.log('Backpack Run Lab · '+base+' · Ctrl+C to stop');open()})
