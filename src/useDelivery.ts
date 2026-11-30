import {useCallback,useEffect,useRef,useState} from 'react';
import {deliveryApi,deliveryDate,deliveryMode,type DeliveryArea,type DeliverySelection,type DeliverySlot,type Verification,type VerifiedAddress} from './services/delivery';
import type {Catalog} from './types';

export default function useDelivery(catalog:Catalog|null,address:string,open:boolean,online:boolean,preferredArea=''){
  const mode=deliveryMode(catalog);
  const [areas,setAreas]=useState<DeliveryArea[]>([]);
  const [areaId,setArea]=useState('');
  const [date,setDate]=useState(()=>deliveryDate());
  const [slots,setSlots]=useState<DeliverySlot[]>([]);
  const [slotId,setSlot]=useState('');
  const [verification,setVerification]=useState<{key:string;value:Verification}|null>(null);
  const [accepted,setAccepted]=useState<{key:string;value:VerifiedAddress}|null>(null);
  const [error,setError]=useState('');
  const [busy,setBusy]=useState(false);
  const [slotsLoading,setSlotsLoading]=useState(false);
  const [areasLoading,setAreasLoading]=useState(false);
  const [tick,setTick]=useState(0);
  const [now,setNow]=useState(Date.now);
  const key=JSON.stringify([mode,areaId,address.trim()]);
  const identity=useRef(key);identity.current=key;
  const verifyRequest=useRef(0);
  const locked=useRef(false);
  useEffect(()=>{verifyRequest.current++;locked.current=false;setBusy(false);setVerification(null);setAccepted(null);setSlot('');setError('');},[key]);
  useEffect(()=>{
    if(!open||mode!=='v1')return;
    let active=true;setAreasLoading(true);
    deliveryApi.areas().then(data=>{if(active){setAreas(data.areas.filter(a=>a.active));setArea(current=>current||data.areas.find(a=>a.active&&a.name===preferredArea)?.id||'');setError('');}}).catch(e=>{if(active){setAreas([]);setError(e.message);}}).finally(()=>{if(active)setAreasLoading(false);});
    return()=>{active=false;};
  },[mode,open,tick,online,preferredArea]);
  const verified=accepted?.key===key&&Date.parse(accepted.value.expiresAt)>now&&accepted.value.areaId===areaId?accepted.value:null;
  const area=areas.find(a=>a.id===areaId);
  const verifiedId=verified?.verificationId;
  useEffect(()=>{
    setSlots([]);setSlotsLoading(false);
    if(!open||mode!=='v1'||!areaId||!verifiedId)return;
    let active=true;setSlotsLoading(true);
    deliveryApi.slots(areaId,date).then(data=>{if(active){setSlots(data.slots);setError('');}}).catch(e=>{if(active)setError(e.message);}).finally(()=>{if(active)setSlotsLoading(false);});
    return()=>{active=false;};
  },[mode,open,areaId,date,verifiedId,tick,online]);
  useEffect(()=>{
    if(!open||mode!=='v1')return;
    const refresh=()=>{setNow(Date.now());if(document.visibilityState==='visible'&&navigator.onLine)setTick(n=>n+1);};
    const timer=setInterval(()=>setNow(Date.now()),1000);
    window.addEventListener('online',refresh);document.addEventListener('visibilitychange',refresh);
    return()=>{clearInterval(timer);window.removeEventListener('online',refresh);document.removeEventListener('visibilitychange',refresh);};
  },[mode,open]);
  const slot=slots.find(s=>s.id===slotId&&s.available&&Date.parse(s.cutoffAt)>now&&Date.parse(s.startsAt)>now&&Date.parse(s.endsAt)>Date.parse(s.startsAt)&&deliveryDate(new Date(s.startsAt))===date);
  const selection:DeliverySelection|null=mode==='v1'&&area&&verified&&slot?{areaId,slotId,verificationId:verified.verificationId,expiresAt:verified.expiresAt}:null;
  const verify=async(candidateId?:string)=>{
    if(locked.current||!online||!area||address.trim().length<10)return;
    locked.current=true;const generation=++verifyRequest.current;const current=key;setBusy(true);setError('');setAccepted(null);setVerification(null);
    try{
      const result=await deliveryApi.verify(areaId,address.trim(),candidateId);
      if(identity.current!==current||generation!==verifyRequest.current)return;
      if(result.status==='verified'&&(result.areaId!==areaId||Date.parse(result.expiresAt)<=Date.now()))throw new Error('Kết quả xác minh đã hết hạn hoặc khác khu vực. Vui lòng kiểm tra lại.');
      setVerification({key:current,value:result});
    }catch(e){if(identity.current===current&&generation===verifyRequest.current)setError((e as Error).message);}
    finally{if(generation===verifyRequest.current){locked.current=false;setBusy(false);}}
  };
  const invalidate=useCallback((code:string)=>{
    code=typeof code==='string'?code:'';
    if(code.startsWith('ADDRESS_')||code==='AREA_UNAVAILABLE'){setAccepted(null);setVerification(null);setSlot('');}
    if(code.startsWith('SLOT_'))setSlot('');
    setNow(Date.now());if(code.startsWith('ADDRESS_')||code.startsWith('SLOT_')||code==='AREA_UNAVAILABLE')setTick(n=>n+1);
  },[]);
  const candidate=verification?.key===key?verification.value:null;
  return {mode,areas,areaId,setArea,date,setDate:(value:string)=>{setSlot('');setDate(value);},slots,slotId,setSlot,selection,verified,candidate,verify,busy,error,areasLoading,slotsLoading,now,
    accept:()=>{if(candidate?.status==='verified'&&candidate.areaId===areaId&&Date.parse(candidate.expiresAt)>Date.now())setAccepted({key,value:candidate});},
    expired:!!accepted&&accepted.key===key&&!verified||candidate?.status==='verified'&&Date.parse(candidate.expiresAt)<=now,
    retry:()=>{setError('');setTick(n=>n+1);},invalidate,
  };
}
