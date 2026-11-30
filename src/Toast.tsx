import { useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { CheckCircle, X } from '@phosphor-icons/react';

export default function Toast({ message, action, onClose }: {
  message: string; action?: {label:string;run:()=>void}|null; onClose:()=>void;
}) {
  const [host,setHost]=useState<HTMLDivElement|null>(null);
  const element=useRef<HTMLDivElement>(null);
  const supportsPopover=typeof HTMLElement.prototype.showPopover==='function';
  useLayoutEffect(()=>{
    let mounted=true;
    const container=document.createElement('div');container.className='toast-host';
    const attach=()=>{
      const dialogs=document.querySelectorAll<HTMLDialogElement>('dialog[open]');
      const owner=dialogs[dialogs.length-1]||document.body;
      if(container.parentElement!==owner){owner.prepend(container);setHost(null);queueMicrotask(()=>{if(mounted)setHost(container);});}
    };
    attach();
    const observer=new MutationObserver(attach);
    observer.observe(document.body,{subtree:true,childList:true,attributes:true,attributeFilter:['open']});
    return()=>{mounted=false;observer.disconnect();container.remove();};
  },[]);
  useLayoutEffect(()=>{
    const toast=element.current;
    if(!toast||!supportsPopover)return;
    // Native modal dialogs are in the browser's top layer. A z-index cannot pass
    // their backdrop; a manual popover promoted after the dialog can.
    toast.showPopover();
    return()=>{if(toast.matches(':popover-open'))toast.hidePopover();};
  },[host,message,supportsPopover]);
  if(!host)return null;
  return createPortal(<div ref={element} popover={supportsPopover?'manual':undefined} className={`toast${supportsPopover?'':' toast--fallback'}`} role="status">
    <CheckCircle size={20}/><span>{message}</span>
    {action&&<button className="toast-action" onClick={()=>{action.run();onClose();}}>{action.label}</button>}
    <button aria-label="Đóng thông báo" onClick={onClose}><X size={16}/></button>
  </div>,host);
}
