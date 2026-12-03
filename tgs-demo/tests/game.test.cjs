const assert=require('node:assert/strict');
const test=require('node:test');
const game=require('../web/game.js');
const epoch=1700000000000;
function at(s,p){s.x=p.x;s.y=p.y;}
test('either well choice allows victory only after finding gas and opening both valves in order',()=>{
 for(const gasWell of [0,1]){const s=game.create(gasWell);game.start(s,epoch);at(s,game.wells[1-gasWell]);game.interact(s,epoch+1000);assert.equal(s.gasFound,false);at(s,game.valves[0]);game.interact(s,epoch+2000);assert.equal(s.opened,0);at(s,game.wells[gasWell]);game.interact(s,epoch+3000);assert.equal(s.gasFound,true);at(s,game.valves[1]);game.interact(s,epoch+4000);assert.equal(s.opened,0);at(s,game.valves[0]);game.interact(s,epoch+5000);assert.equal(s.opened,1);game.interact(s,epoch+5100);assert.equal(s.opened,1);at(s,game.valves[1]);game.interact(s,epoch+6000);assert.equal(s.mode,'won');assert.equal(s.finishedAt,epoch+6000);game.tick(s,epoch+90000);assert.equal(s.mode,'won');}
});
test('the sixty-second deadline takes precedence over opening the final valve',()=>{const s=game.create();game.start(s,epoch);s.gasFound=true;s.explored[0]=true;s.opened=1;at(s,game.valves[1]);game.interact(s,epoch+60000);assert.equal(s.mode,'timeout');assert.equal(s.opened,1);assert.equal(game.remaining(s,epoch+60001),0);});
test('reload and background-tab suspension do not extend the mission',()=>{const s=game.create(1);game.start(s,epoch);at(s,game.wells[1]);game.interact(s,epoch+4000);const restored=game.restore(JSON.parse(JSON.stringify(s)),epoch+20000);assert.equal(restored.gasFound,true);assert.equal(game.remaining(restored,epoch+20000),40);const expired=game.restore(restored,epoch+90000);assert.equal(expired.mode,'timeout');assert.equal(expired.finishedAt,epoch+60000);});
test('movement is bounded and diagonal movement does not increase speed',()=>{const s=game.create();game.move(s,1,0,.05,epoch);assert.equal(s.x,100);game.start(s,epoch);const before={x:s.x,y:s.y};game.move(s,1,1,.05,epoch+50);assert.ok(Math.abs(Math.hypot(s.x-before.x,s.y-before.y)-game.SPEED*.05)<.001);for(let i=0;i<500;i++)game.move(s,1,1,.05,epoch+100);assert.equal(s.x,960);assert.equal(s.y,510);});
test('corrupt storage falls back safely',()=>{for(const raw of [null,{}, {schema:1}, {...game.create(),opened:2}, {...game.create(),x:NaN}])assert.deepEqual(game.restore(raw,epoch),game.create());});
test('even exploring the empty well first leaves ample time to finish',()=>{
 for(const gasWell of [0,1]){const s=game.create(gasWell);game.start(s,epoch);let elapsed=0;for(const p of [game.wells[1-gasWell],game.wells[gasWell],...game.valves]){while(Math.hypot(s.x-p.x,s.y-p.y)>10){const length=Math.hypot(p.x-s.x,p.y-s.y);elapsed+=50;game.move(s,(p.x-s.x)/length,(p.y-s.y)/length,.05,epoch+elapsed);assert.ok(elapsed<50000);}elapsed+=1500;game.interact(s,epoch+elapsed);}assert.equal(s.mode,'won');assert.ok(elapsed<30000);}
});
