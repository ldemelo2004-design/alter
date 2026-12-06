import {createClient} from '@supabase/supabase-js';
// Dedicated ALTER project; public publishable key, not a server secret.
const url="https://gyewvmhzcymoisaggqij.supabase.co",key="sb_publishable_DDgGhvGhNPAbB0Th-c9Yhw_Dvws5an-";
export const db=createClient(url,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true,storageKey:'alter-auth-v1'}});
export const redirect=()=>new URL(import.meta.env.BASE_URL,window.location.href).href.split('#')[0].split('?')[0];
export async function rpc<T>(name:string,args:Record<string,unknown>={}):Promise<T>{if(!db)throw new Error('Banco exclusivo ALTER não conectado.');const {data,error}=await db.rpc(name,args);if(error)throw new Error(error.message);return data as T}
export const err=(e:unknown)=>e instanceof Error?e.message:'Não foi possível concluir.';
