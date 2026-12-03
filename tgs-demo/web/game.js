/* Browser-owned rules: every backend replica is interchangeable. */
(function(root){
'use strict';
const LIMIT=60000,SPEED=155,RANGE=83;
const wells=[{x:190,y:270},{x:360,y:440}],valves=[{x:550,y:335},{x:770,y:335}];
const clamp=(n,a,b)=>Math.max(a,Math.min(b,n));
function create(gasWell=0){return {schema:2,mode:'idle',x:100,y:390,gasWell:gasWell===1?1:0,explored:[false,false],gasFound:false,opened:0,startedAt:0,finishedAt:0};}
function start(s,now){if(s.mode==='idle'){s.mode='running';s.startedAt=now;}return s;}
function tick(s,now){if(s.mode==='running'&&now-s.startedAt>=LIMIT){s.mode='timeout';s.finishedAt=s.startedAt+LIMIT;}return s;}
function remaining(s,now){return s.mode==='idle'?60:Math.max(0,Math.ceil((LIMIT-((s.finishedAt||now)-s.startedAt))/1000));}
function move(s,dx,dy,dt,now){tick(s,now);if(s.mode!=='running'||![dx,dy,dt].every(Number.isFinite)||dt<=0)return s;const length=Math.hypot(dx,dy);if(length){const step=SPEED*Math.min(dt,.05)/Math.max(1,length);s.x=clamp(s.x+dx*step,40,960);s.y=clamp(s.y+dy*step,170,510);}return s;}
function nearby(s){const items=!s.gasFound?wells.map((p,i)=>({...p,type:'well',index:i})).filter(p=>!s.explored[p.index]):s.opened<2?[{...valves[s.opened],type:'valve',index:s.opened}]:[];return items.find(p=>Math.hypot(p.x-s.x,p.y-s.y)<=RANGE)||null;}
function interact(s,now){tick(s,now);if(s.mode!=='running')return '';const t=nearby(s);if(!t)return 'Acercate al punto señalado para interactuar.';if(t.type==='well'){s.explored[t.index]=true;if(t.index===s.gasWell){s.gasFound=true;return '¡Encontraste gas! Ahora abrí la primera válvula.';}return 'Este pozo está vacío. Probá con el otro.';}s.opened++;if(s.opened===2){s.mode='won';s.finishedAt=now;return '¡Misión cumplida! El gas llegó a hogares y fábricas.';}return '¡Primera válvula abierta! Seguí hasta la segunda.';}
function restore(raw,now){const valid=raw&&raw.schema===2&&['idle','running','won','timeout'].includes(raw.mode)&&[raw.x,raw.y,raw.startedAt,raw.finishedAt].every(Number.isFinite)&&[0,1].includes(raw.gasWell)&&[0,1,2].includes(raw.opened)&&typeof raw.gasFound==='boolean'&&Array.isArray(raw.explored)&&raw.explored.length===2&&raw.explored.every(v=>typeof v==='boolean')&&raw.startedAt>=0&&raw.startedAt<=now&&raw.finishedAt>=0&&raw.finishedAt<=now&&(!raw.opened||raw.gasFound)&&(!raw.gasFound||raw.explored[raw.gasWell])&&(raw.mode!=='won'||raw.opened===2);if(!valid)return create();return tick({...create(raw.gasWell),...raw,explored:[...raw.explored],x:clamp(raw.x,40,960),y:clamp(raw.y,170,510)},now);}
const api={LIMIT,SPEED,RANGE,wells,valves,create,start,tick,remaining,move,nearby,interact,restore};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.GasGame=api;
})(globalThis);
