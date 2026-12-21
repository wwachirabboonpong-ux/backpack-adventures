export function summarize(config,rows){
 return config.map(c=>{
 const f=rows.flatMap(r=>r.stages.filter(x=>x.round===c.round))
 const n=f.length
 if(!n)return {round:c.round,name:c.name,fights:0}
 const time=f.map(x=>x.seconds).sort((a,b)=>a-b)
 const sum=fn=>f.reduce((a,x)=>a+Number(fn(x)),0)
 const avg=fn=>+(sum(fn)/n).toFixed(2)
 const pct=fn=>+(100*sum(fn)/n).toFixed(1)
 const causes={}
 for(const x of f)if(!x.win){const key=x.cause||x.reason;causes[key]=(causes[key]||0)+1}
 const {low,high}=c.stats
 const result={round:c.round,name:c.name,fights:n,reached:sum(x=>x.win||x.hearts===1),wins:sum(x=>x.win),winPct:pct(x=>x.win),mean:avg(x=>x.seconds),median:(time[Math.floor((n-1)/2)]+time[n>>1])/2,low,high,inRange:pct(x=>x.seconds>=low&&x.seconds<=high),hp:f[0].hp,atk:f[0].atk,drPct:+(100*f[0].dr).toFixed(2),heartsLost:sum(x=>!x.win),berserkPct:pct(x=>x.berserk),timeouts:sum(x=>x.reason==='TimeoutLoss'),targets:avg(x=>x.active),links:avg(x=>x.links)}
 for(const side of ['player','enemy']){
 result[side+'Dps']=+(sum(x=>x[side].damage)/sum(x=>x.seconds)).toFixed(1)
 for(const key of ['ehp','fires','casts','reactions'])result[side+'_'+key]=avg(x=>x[side][key])
 }
 result.losses=Object.entries(causes).sort((a,b)=>b[1]-a[1]).map(([k,v])=>k+' × '+v).join(' / ')
 return result
 })
}
export function csv(data){
 const fields=Object.keys(data.find(r=>r.fights)||data[0])
 return [fields.join(','),...data.map(r=>fields.map(k=>'"'+String(r[k]??'').replaceAll('"','""')+'"').join(','))].join('\r\n')
}
