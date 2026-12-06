import {useEffect,useRef,useState} from 'react';
import {Room,RoomEvent,Track,type RemoteTrack} from 'livekit-client';
import {db,err} from './api';
export type MediaState='idle'|'connecting'|'connected'|'reconnecting'|'ended'|'error';
// Only use after the server enables verified media capability and authenticates session membership.
export async function connectMedia(sessionId:string,remote:HTMLElement,onState:(s:MediaState)=>void){
 if(!db)throw new Error('Banco ALTER não conectado.');
 const {data,error}=await db.functions.invoke('alter-media-token',{body:{sessionId}});
 if(error)throw error;
 if(!data||typeof data.token!=='string'||typeof data.url!=='string'||!data.url.startsWith('wss://'))throw new Error('Resposta de mídia inválida.');
 const room=new Room({adaptiveStream:true,dynacast:true});
 const elements=new Map<RemoteTrack,HTMLMediaElement>();
 const detach=(track:RemoteTrack)=>{const element=elements.get(track);if(element){track.detach(element);element.remove();elements.delete(track)}};
 room.on(RoomEvent.TrackSubscribed,(track)=>{if(elements.has(track))return;const el=track.attach();el.autoplay=true;if(el instanceof HTMLVideoElement)el.playsInline=true;remote.append(el);elements.set(track,el)});
 room.on(RoomEvent.TrackUnsubscribed,detach);
 room.on(RoomEvent.Reconnecting,()=>onState('reconnecting'));room.on(RoomEvent.Reconnected,()=>onState('connected'));
 room.on(RoomEvent.Disconnected,()=>{for(const t of elements.keys())detach(t);onState('ended')});
 onState('connecting');
 try{await room.connect(data.url,data.token);onState('connected')}catch(e){await room.disconnect();onState('error');throw e}
 return {room,microphone:(enabled:boolean)=>room.localParticipant.setMicrophoneEnabled(enabled),camera:(enabled:boolean)=>room.localParticipant.setCameraEnabled(enabled),switchCamera:(id:string)=>room.switchActiveDevice('videoinput',id),startAudio:()=>room.startAudio(),disconnect:async()=>{await room.disconnect();for(const t of elements.keys())detach(t);room.removeAllListeners()}};
}
export function CameraPreflight({close}:{close:()=>void}){
 const video=useRef<HTMLVideoElement>(null),stream=useRef<MediaStream|null>(null),request=useRef(0);
 const [state,setState]=useState<'idle'|'asking'|'ready'|'error'>('idle'),[error,setError]=useState(''),[mic,setMic]=useState(false);
 const stop=()=>{request.current++;stream.current?.getTracks().forEach(t=>t.stop());stream.current=null;if(video.current)video.current.srcObject=null};
 useEffect(()=>()=>{stop()},[]);
 async function start(){stop();const n=request.current;setState('asking');setError('');try{if(!navigator.mediaDevices?.getUserMedia)throw new Error('Câmera exige HTTPS e navegador compatível.');const s=await navigator.mediaDevices.getUserMedia({video:{facingMode:'user',width:{ideal:720}},audio:mic});if(n!==request.current){s.getTracks().forEach(t=>t.stop());return}stream.current=s;if(video.current){video.current.srcObject=s;await video.current.play().catch(()=>{})}setState('ready')}catch(e){if(n===request.current){setError(err(e));setState('error')}}}
 return <section className="sheet form" role="dialog" aria-modal="true" aria-label="Teste de câmera"><div className="row between"><h2>Preparar sua câmera</h2><button type="button" onClick={close}>Fechar</button></div><p>Teste local. Nenhuma imagem ou áudio é enviado a outra pessoa.</p><video className="camera-preview" ref={video} autoPlay muted playsInline/><label className="row"><input type="checkbox" checked={mic} onChange={e=>{stop();setState('idle');setMic(e.target.checked)}}/>Incluir teste de permissão do microfone</label>{error&&<p role="alert" className="notice error">{error}</p>}{state==='ready'?<button onClick={()=>{stop();setState('idle')}}>Desligar câmera</button>:<button className="metal" disabled={state==='asking'} onClick={start}>{state==='asking'?'Solicitando permissão…':'Testar câmera'}</button>}</section>
}
