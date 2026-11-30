import React,{useState} from 'react';
import './login.css';

export function StaffLogin({onLogin}:{onLogin:(token:string,remember:boolean)=>void}) {
  const [visible,setVisible]=useState(false);
  const [remember,setRemember]=useState(false);
  const [busy,setBusy]=useState(false);
  const [message,setMessage]=useState('');
  const [help,setHelp]=useState(false);
  return <main className="signin"><div className="signin-art" role="img" aria-label="Konni Mart — Hệ thống quản trị Mini App bán hàng"/>
    <form className="signin-card" onSubmit={async event=>{
      event.preventDefault();
      if(busy)return;
      setBusy(true);setMessage('');
      const fields=new FormData(event.currentTarget);
      try{
        const response=await fetch('/api/v1/admin/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(Object.fromEntries(fields))});
        if(!response.ok)throw new Error(response.status===401?'Email hoặc mật khẩu chưa đúng.':'Không thể kết nối máy chủ.');
        const data=await response.json();
        if(typeof data.token!=='string')throw new Error('Phiên không hợp lệ.');
        onLogin(data.token,remember);
      }catch(error){setMessage(error instanceof Error?error.message:'Đăng nhập thất bại.');}
      finally{setBusy(false);}
    }}>
    <div className="signin-word"><svg aria-hidden="true" viewBox="0 0 48 40" fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"><path d="M2 3h7l6 27h25M11 9h33l-4 15H14"/><circle cx="18" cy="36" r="2.5"/><circle cx="37" cy="36" r="2.5"/></svg>KONNI MART</div>
    <h1>Đăng nhập hệ thống</h1><p>Vui lòng đăng nhập để truy cập trang quản trị</p>
    <label htmlFor="account"><span aria-hidden="true">✉</span> Tên đăng nhập</label>
    <input id="account" name="email" type="email" placeholder="Nhập tên đăng nhập" autoComplete="username" required/>
    <label htmlFor="password"><svg aria-hidden="true" viewBox="0 0 24 24"><rect x="4" y="10" width="16" height="12" rx="2"/><path d="M7 10V7a5 5 0 0 1 10 0v3"/></svg> Mật khẩu</label>
    <div className="password-box"><input id="password" name="password" type={visible?'text':'password'} placeholder="Nhập mật khẩu" autoComplete="current-password" required/><button type="button" aria-label={visible?'Ẩn mật khẩu':'Hiện mật khẩu'} aria-pressed={visible} onClick={()=>setVisible(!visible)}><svg viewBox="0 0 24 24"><path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>{!visible&&<path d="m3 3 18 18"/>}</svg></button></div>
    <div className="signin-options"><label><input type="checkbox" checked={remember} onChange={e=>setRemember(e.target.checked)}/> Ghi nhớ đăng nhập</label><button type="button" aria-expanded={help} onClick={()=>setHelp(!help)}>Quên mật khẩu?</button></div>
    {help&&<p role="status">Liên hệ quản trị viên cửa hàng để đặt lại mật khẩu nhân viên.</p>}
    {message&&<p role="alert">{message}</p>}<button className="signin-submit" disabled={busy}>{busy?'Đang đăng nhập…':'Đăng nhập　→'}</button>
    </form></main>;
}
