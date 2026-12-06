export type Mode='text'|'video';
export type Scope='live'|'discover';
export type Filters={minAge:number;maxAge:number;gender:string;language:string};
export const defaultFilters:Filters={minAge:18,maxAge:90,gender:'',language:''};
export function validFilters(f:Filters){return Number.isInteger(f.minAge)&&Number.isInteger(f.maxAge)&&f.minAge>=18&&f.maxAge<=90&&f.minAge<=f.maxAge&&['','woman','man','other'].includes(f.gender)&&f.language.length<=40}
export type Preferences={revision:number;filters:Filters};
export function acceptRevision(old:Preferences,next:Preferences){return next.revision>=old.revision?next:old}
export type LiveStatus='idle'|'queued'|'active'|'decision'|'continued'|'ended';
export type Snapshot={state:LiveStatus;id?:string;name?:string;peer?:string;endsAt?:string;serverAt?:string;accepted?:boolean;conversationId?:string};
export const active=(s:Snapshot)=>s.state==='active'||s.state==='decision';
export const remaining=(ends:string,now=Date.now())=>Math.max(0,Math.ceil((Date.parse(ends)-now)/1000));
export const clock=(n:number)=>Math.floor(n/60).toString().padStart(2,'0')+':'+(n%60).toString().padStart(2,'0');
export const retryDelay=(attempt:number)=>Math.min(15000,500*2**Math.min(attempt,5));
export function adult(date:string,now=new Date()){const d=new Date(date+'T00:00:00Z');if(!Number.isFinite(+d))return false;let y=now.getUTCFullYear()-d.getUTCFullYear();if(now.getUTCMonth()<d.getUTCMonth()||(now.getUTCMonth()===d.getUTCMonth()&&now.getUTCDate()<d.getUTCDate()))y--;return y>=18&&y<=90}
export type Sound='nav'|'match'|'send'|'receive'|'continue'|'end';
const notes:Record<Sound,number[]>={nav:[440],match:[440,660,880],send:[660],receive:[520,660],continue:[392,587,784],end:[440,330]};
let audio:AudioContext|undefined;
export function sound(type:Sound,volume:number,enabled:boolean){if(!enabled||volume<=0||typeof AudioContext==='undefined')return;try{audio??=new AudioContext();const ctx=audio;const emit=()=>notes[type].forEach((hz,i)=>{const o=ctx.createOscillator(),g=ctx.createGain(),t=ctx.currentTime+i*.075;o.type='sine';o.frequency.value=hz;g.gain.setValueAtTime(.001,t);g.gain.exponentialRampToValueAtTime(Math.max(.002,Math.min(volume,.8)*.13),t+.012);g.gain.exponentialRampToValueAtTime(.001,t+.12);o.connect(g).connect(ctx.destination);o.start(t);o.stop(t+.13);o.onended=()=>{o.disconnect();g.disconnect()}});if(ctx.state==='running')emit();else void ctx.resume().then(()=>{if(ctx.state==='running')emit()}).catch(()=>{})}catch{}}
