import { Overview } from './Overview';
import { AdminList, StaffLogin } from './AdminList';
import React, { useState } from 'react';
import './admin.css';
import { CatalogPanel } from './CatalogPanel';

const groups = [
  ['Điều hành', 'Tổng quan', 'Đơn hàng', 'Giao vận'],
  ['Hàng hóa', 'Sản phẩm & kho', 'Khuyến mại'],
  ['Chăm sóc khách hàng', 'Hỗ trợ & đổi trả'],
  ['Hệ thống', 'Đối soát COD', 'Nội dung Mini App', 'Nhân viên & quyền'],
];
export function App() {
  const [token,setToken]=useState('');
  const [branch,setBranch]=useState('konni-main');
  const expired=React.useCallback(()=>setToken(''),[]);
  const [page, setPage] = useState('Tổng quan');
  const [mobile, setMobile] = useState(false);

  function open(name: string) {
    setPage(name);
    setMobile(false);
  }
  if (!token) return <StaffLogin onLogin={setToken}/>;
  return <div className="shell">
    {mobile&&<button className="scrim" aria-label="Đóng menu" onClick={()=>setMobile(false)}/>}
    <aside className={mobile?'shown':''}><div className="brand"><img src="/konni-mart-logo.jpg" width="40" height="40" alt=""/> KONNI MART</div><nav>{groups.map(([label,...links])=><section key={label}><small>{label}</small>{links.map(link=><button key={link} aria-current={page===link?'page':undefined} onClick={()=>open(link)}>{link}</button>)}</section>)}</nav></aside>
    <div className="workspace"><header><button className="menu" onClick={()=>setMobile(true)} aria-label="Mở menu">☰</button><span>Quản trị　/　<strong>{page}</strong></span><label>Chi nhánh <input value={branch} onChange={e=>setBranch(e.target.value)}/></label><button onClick={async()=>{try{await fetch('/api/v1/admin/auth/logout',{method:'POST',headers:{Authorization:'Bearer '+token}});}finally{expired();}}}>Đăng xuất</button></header>
    <main>
      <div className="heading"><h1>{page === 'Tổng quan' ? 'Tổng quan vận hành' : page}</h1></div>
      {page === 'Tổng quan' ? <Overview key={branch} token={token} branch={branch} open={open}/> : page === 'Sản phẩm & kho' ? <CatalogPanel /> : <AdminList key={page+branch} page={page} token={token} branch={branch} onExpired={expired}/>}
    </main></div></div>;
}




