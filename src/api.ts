import {createClient} from '@supabase/supabase-js';
const url=import.meta.env.VITE_ALTER_SUPABASE_URL?.trim(),key=import.meta.env.VITE_ALTER_SUPABASE_PUBLISHABLE_KEY?.trim();
export const db=url&&key&&key.startsWith('sb_publishable_')?createClient(url,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true,storageKey:'alter-auth-v1'}}):null;
export const redirect=()=>new URL(import.meta.env.BASE_URL,window.location.href).href.split('#')[0].split('?')[0];
export async function rpc<T>(name:string,args:Record<string,unknown>={}):Promise<T>{if(!db)throw new Error('Banco exclusivo ALTER não conectado.');const {data,error}=await db.rpc(name,args);if(error)throw new Error(error.message);return data as T}
export const err=(e:unknown)=>e instanceof Error?e.message:'Não foi possível concluir.';
