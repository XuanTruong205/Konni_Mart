import { useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { CheckCircle, X } from '@phosphor-icons/react';

export default function Toast({ message, action, onClose, onPause }: {
  message: string; action?: {label:string;run:()=>void}|null; onClose:()=>void;onPause?:(paused:boolean)=>void;
}) {
  const [host,setHost]=useState<HTMLDivElement|null>(null);
  const element=useRef<HTMLDivElement>(null);
  const supportsPopover=typeof HTMLElement.prototype.showPopover==='function';
  useLayoutEffect(()=>{
    let mounted=true;
    const container=document.createElement('div');container.className='toast-host';
    const position=()=>{
      const owner=container.parentElement;
      const dialog=owner instanceof HTMLDialogElement?owner:null;
      const space=document.querySelector<HTMLElement>('.storefront-feedback-space');
      if(space&&!dialog)space.style.height=`${(element.current?.getBoundingClientRect().height||60)+16}px`;
      const anchor=dialog?.querySelector('.modal-heading')||space||document.querySelector('.header');
      const viewport=window.visualViewport;const offset=viewport?.offsetTop||0;const height=viewport?.height||window.innerHeight;
      const edge=anchor===space?space?.getBoundingClientRect().top:anchor?.getBoundingClientRect().bottom;
      const top=Math.max(offset+12,Math.min((edge??offset+4)+8,offset+height*.32));
      container.style.setProperty('--toast-mobile-top',`${Math.round(top)}px`);
      container.style.setProperty('--toast-fallback-top',`${dialog?Math.max(12,Math.min(top-dialog.getBoundingClientRect().top,100)):12}px`);
    };
    const attach=()=>{
      const dialogs=document.querySelectorAll<HTMLDialogElement>('dialog[open]');
      const owner=dialogs[dialogs.length-1]||document.body;
      if(container.parentElement!==owner){owner.prepend(container);setHost(null);queueMicrotask(()=>{if(mounted)setHost(container);});}
      position();
    };
    attach();
    const observer=new MutationObserver(attach);
    observer.observe(document.body,{subtree:true,childList:true,attributes:true,attributeFilter:['open']});
    window.addEventListener('resize',position);window.addEventListener('scroll',position,true);window.visualViewport?.addEventListener('resize',position);window.visualViewport?.addEventListener('scroll',position);
    return()=>{mounted=false;observer.disconnect();window.removeEventListener('resize',position);window.removeEventListener('scroll',position,true);window.visualViewport?.removeEventListener('resize',position);window.visualViewport?.removeEventListener('scroll',position);container.remove();};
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
  return createPortal(<div ref={element} popover={supportsPopover?'manual':undefined} className={`toast toast--compact${supportsPopover?'':' toast--fallback'}`} role="status" aria-live="polite" aria-atomic="true" onPointerEnter={()=>onPause?.(true)} onPointerLeave={e=>{if(!e.currentTarget.contains(document.activeElement))onPause?.(false);}} onFocusCapture={()=>onPause?.(true)} onBlurCapture={e=>{if(!e.currentTarget.contains(e.relatedTarget)&&!e.currentTarget.matches(':hover'))onPause?.(false);}}>
    <CheckCircle size={20}/><span>{message}</span>
    {action&&<button className="toast-action" onClick={()=>{action.run();onClose();}}>{action.label}</button>}
    <button aria-label="Đóng thông báo" onClick={onClose}><X size={16}/></button>
  </div>,host);
}
