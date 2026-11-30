import { Overview } from './Overview';
import { AdminList } from './AdminList';
import { StaffLogin } from './StaffLogin';
import React, { useState } from 'react';
import './admin.css';
import { CatalogPanel } from './CatalogPanel';

const groups = [
  ['Điều hành', 'Tổng quan', 'Đơn hàng', 'Giao vận'],
  ['Hàng hóa', 'Sản phẩm & kho','Lô và hạn sử dụng','Phiếu kho','Nhà cung cấp'],
  ['Khách hàng & marketing','Khách hàng','Đánh giá sản phẩm', 'Hỗ trợ & đổi trả', 'Khuyến mại'],
  ['Tài chính', 'Giao dịch','Đối soát COD','Phiếu hoàn tiền'], ['Quản trị Mini App','Nội dung Mini App'], ['Hệ thống','Nhân viên & quyền','Nhật ký hoạt động'],
];
export function App() {
  const key='konni.staff.session';
  const [token,setToken]=useState(()=>sessionStorage.getItem(key)||localStorage.getItem(key)||'');
  const [verified,setVerified]=useState(false);
  const [retry,setRetry]=useState(0);
  const [offline,setOffline]=useState(false);
  const [branch,setBranch]=useState('konni-main');
  const expired=React.useCallback(()=>{
    sessionStorage.removeItem(key);localStorage.removeItem(key);
    setToken('');setVerified(false);setOffline(false);
  },[]);
  React.useEffect(()=>{
    if(!token)return;
    const controller=new AbortController();
    setOffline(false);
    fetch('/api/v1/admin/me',{headers:{Authorization:'Bearer '+token},signal:controller.signal})
      .then(response=>{
        if(controller.signal.aborted)return;
        if(response.status===401){expired();return;}
        if(!response.ok)throw new Error();
        setVerified(true);
      }).catch(()=>{if(!controller.signal.aborted)setOffline(true);});
    return ()=>controller.abort();
  },[token,retry,expired]);
  const [page, setPage] = useState('Tổng quan');
  const [mobile, setMobile] = useState(false);

  function open(name: string) {
    setPage(name);
    setMobile(false);
  }
  if (!token) return <StaffLogin onLogin={(value,remember)=>{
    (remember?localStorage:sessionStorage).setItem(key,value);
    setVerified(true);setToken(value);
  }}/>;
  if(!verified) return <main><p role="status">{offline?'Chưa kết nối được máy chủ.':'Đang khôi phục phiên đăng nhập…'}</p>{offline&&<button onClick={()=>setRetry(v=>v+1)}>Thử lại</button>}</main>;
  return <div className="shell">
    {mobile&&<button className="scrim" aria-label="Đóng menu" onClick={()=>setMobile(false)}/>}
    <aside className={mobile?'shown':''}><div className="brand"><img src="/konni-mart-logo.jpg" width="40" height="40" alt=""/> KONNI MART</div><p className="nav-caption">KHÔNG GIAN QUẢN TRỊ</p><nav>{groups.map(([label,...links])=><details key={label} open><summary>{label}</summary>{links.map(link=><button key={link} aria-current={page===link?'page':undefined} onClick={()=>open(link)}>{link}</button>)}</details>)}</nav></aside>
    <div className="workspace"><header><button className="menu" onClick={()=>setMobile(true)} aria-label="Mở menu">☰</button><span>Quản trị　/　<strong>{page}</strong></span><label>Chi nhánh <input value={branch} onChange={e=>setBranch(e.target.value)}/></label><button onClick={async()=>{try{await fetch('/api/v1/admin/auth/logout',{method:'POST',headers:{Authorization:'Bearer '+token}});}finally{expired();}}}>Đăng xuất</button></header>
    <main>
      <div className="heading"><div><h1>{page === 'Tổng quan' ? 'Tổng quan vận hành' : page}</h1>{page === 'Tổng quan' && <p className="heading-subtitle">Theo dõi bán hàng, giao nhận và hoạt động cửa hàng</p>}</div></div>
      {page === 'Tổng quan' ? <Overview key={branch} token={token} branch={branch} open={open}/> : page === 'Sản phẩm & kho' ? <CatalogPanel key={branch} branch={branch}/> : <AdminList key={page+branch} page={page} token={token} branch={branch} onExpired={expired}/>}
    </main></div></div>;
}








