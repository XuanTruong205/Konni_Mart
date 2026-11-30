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
const metrics = [
  ['Thực thu hôm nay', 'Đối soát COD'],
  ['Đơn chờ nhận', 'Đơn hàng'],
  ['Đơn đang soạn', 'Đơn hàng'],
  ['Chuyến đang giao', 'Giao vận'],
  ['Sản phẩm sắp hết', 'Sản phẩm & kho'],
  ['Yêu cầu chờ duyệt', 'Hỗ trợ & đổi trả'],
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
    <aside className={mobile?'shown':''}><div className="brand"><b>◉</b> KONNI MART</div><nav>{groups.map(([label,...links])=><section key={label}><small>{label}</small>{links.map(link=><button key={link} aria-current={page===link?'page':undefined} onClick={()=>open(link)}>{link}</button>)}</section>)}</nav></aside>
    <div className="workspace"><header><button className="menu" onClick={()=>setMobile(true)} aria-label="Mở menu">☰</button><span>Quản trị　/　<strong>{page}</strong></span><label>Chi nhánh <input value={branch} onChange={e=>setBranch(e.target.value)}/></label><button onClick={async()=>{try{await fetch('/api/v1/admin/auth/logout',{method:'POST',headers:{Authorization:'Bearer '+token}});}finally{expired();}}}>Đăng xuất</button></header>
    <main>
      <div className="heading"><h1>{page === 'Tổng quan' ? 'Tổng quan vận hành' : page}</h1></div>
      {page === 'Tổng quan' ? <>
        <p>Chưa kết nối dữ liệu vận hành.</p>
        <div className="cards">
          {metrics.map(([label, destination]) => (
            <button className="card metric" key={label} onClick={() => open(destination)}>
              <span>{label}</span><b aria-label="Chưa có số liệu">—</b>
              <small>Xem {destination.toLocaleLowerCase('vi')} ↗</small>
            </button>
          ))}
        </div>
        <div className="columns">
          <section className="card"><h2>Thực thu theo ngày</h2><p>Chưa có dữ liệu để vẽ biểu đồ.</p></section>
          <section className="card"><h2>Việc cần xử lý</h2><p>Chưa kết nối hàng đợi vận hành.</p></section>
        </div>
        <section className="card"><h2>Đối chiếu chi nhánh</h2><p>Chưa kết nối báo cáo chi nhánh.</p></section>
      </> : page === 'Sản phẩm & kho' ? <CatalogPanel /> : <AdminList key={page+branch} page={page} token={token} branch={branch} onExpired={expired}/>}
    </main></div></div>;
}


