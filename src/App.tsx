import React, { useState } from 'react';
import './admin.css';

const groups = [
  ['Điều hành', 'Tổng quan', 'Đơn hàng', 'Giao vận'],
  ['Hàng hóa', 'Sản phẩm & kho', 'Khuyến mại'],
  ['Chăm sóc khách hàng', 'Hỗ trợ & đổi trả'],
  ['Hệ thống', 'Đối soát COD', 'Nội dung Mini App', 'Nhân viên & quyền'],
];
const records: Record<string,string[][]> = {
  'Đơn hàng': [['KM261201-001','Chờ nhận','86.000 ₫'],['KM261201-002','Chờ khách xác nhận','154.000 ₫'],['KM261201-003','Đang soạn','212.000 ₫']],
  'Giao vận': [['Chuyến G01','Đang giao','4 đơn'],['Chuyến G02','Chờ bàn giao','2 đơn']],
  'Sản phẩm & kho': [['Cà rốt hữu cơ','Sắp hết','4 phần'],['Cà chua Đà Lạt','Đang bán','32 phần']],
  'Khuyến mại': [['VUON10','Đang áp dụng','Giảm 10%']],
  'Hỗ trợ & đổi trả': [['YC-001','Chờ duyệt','Đổi sản phẩm']],
  'Đối soát COD': [['Ca sáng','Chờ đối soát','780.000 ₫']],
  'Nội dung Mini App': [['Trang chủ','Đã xuất bản','Banner chính']],
  'Nhân viên & quyền': [['Trưởng ca','Đang hoạt động','Konni Main']],
};
const days = ['25/11','26/11','27/11','28/11','29/11','30/11','01/12'];
const revenue = [2.4,3.6,3.1,4.7,3.9,5.2,4.3];
const money = (n:number) => Math.round(n).toLocaleString('vi-VN')+' ₫';
export function App() {
  const [page,setPage]=useState('Tổng quan'), [mobile,setMobile]=useState(false);
  const [query,setQuery]=useState(''), [period,setPeriod]=useState(7), [point,setPoint]=useState(6);
  function open(name:string, filter='') {setPage(name);setQuery(filter);setMobile(false);}
  const start=7-period, values=revenue.slice(start);
  const x=(i:number)=>60+i*500/(period-1), y=(v:number)=>180-v*27;
  const line=values.map((v,i)=>x(i)+','+y(v)).join(' ');
  const cards=[['Thực thu hôm nay',money(4300000),'Đối soát COD',''],['Đơn chờ nhận','1','Đơn hàng','Chờ nhận'],['Đơn đang soạn','1','Đơn hàng','Đang soạn'],['Chuyến đang giao','1','Giao vận','Đang giao'],['Sản phẩm sắp hết','1','Sản phẩm & kho','Sắp hết'],['Yêu cầu chờ duyệt','1','Hỗ trợ & đổi trả','Chờ duyệt']];
  return <div className="shell">
    {mobile&&<button className="scrim" aria-label="Đóng menu" onClick={()=>setMobile(false)}/>}
    <aside className={mobile?'shown':''}><div className="brand"><b>◉</b> KONNI MART</div><nav>{groups.map(([label,...links])=><section key={label}><small>{label}</small>{links.map(link=><button key={link} aria-current={page===link?'page':undefined} onClick={()=>open(link)}>{link}</button>)}</section>)}</nav></aside>
    <div className="workspace"><header><button className="menu" onClick={()=>setMobile(true)} aria-label="Mở menu">☰</button><span>Quản trị　/　<strong>{page}</strong></span><span className="branch">Chi nhánh · Konni Main</span></header>
    <main><div className="heading"><h1>{page==='Tổng quan'?'Tổng quan vận hành':page}</h1><span className="demo">Dữ liệu minh họa</span></div>
    {page==='Tổng quan'?<><div className="cards">{cards.map(([label,value,dest,filter])=><button className="card metric" key={label} onClick={()=>open(dest,filter)}><span>{label}</span><b>{value}</b><small>Xem {dest.toLocaleLowerCase('vi')}　↗</small></button>)}</div>
    <div className="columns"><section className="card chart"><div className="row"><h2>Thực thu theo ngày</h2><select aria-label="Khoảng thời gian" value={period} onChange={e=>{setPeriod(Number(e.target.value));setPoint(6)}}><option value={7}>7 ngày</option><option value={3}>3 ngày</option></select></div><p>Konni Main · Triệu đồng</p>
    <svg viewBox="0 0 600 210" role="img" aria-label={'Biểu đồ thực thu từ '+days[start]+' đến 01/12'}>{[0,2,4,6].map(v=><g key={v}><line x1="50" x2="575" y1={y(v)} y2={y(v)} stroke="#eee3df" strokeDasharray="4 4"/><text x="20" y={y(v)+4}>{v}</text></g>)}<polygon points={'60,180 '+line+' 560,180'} fill="#f8e8eb"/><polyline points={line} fill="none" stroke="#c8102e" strokeWidth="3"/>{values.map((v,i)=><g key={i}><circle cx={x(i)} cy={y(v)} r={point===start+i?6:4} fill="#c8102e"/><text x={x(i)} y="205" textAnchor="middle">{days[start+i]}</text></g>)}</svg>
    <div className="row"><select aria-label="Xem thực thu theo ngày" value={point} onChange={e=>setPoint(Number(e.target.value))}>{days.slice(start).map((d,i)=><option key={d} value={start+i}>{d}</option>)}</select><strong>{money(revenue[point]*1e6)}</strong></div></section>
    <section className="card"><h2>Việc cần xử lý</h2>{[['Cần nhận ngay','Đơn hàng','Chờ nhận'],['Chờ khách xác nhận','Đơn hàng','Chờ khách xác nhận'],['Cần trưởng ca duyệt','Hỗ trợ & đổi trả','Chờ duyệt']].map(([label,dest,filter])=><button className="queue" key={label} onClick={()=>open(dest,filter)}>{label}<b>1　›</b></button>)}</section></div>
    <section className="card"><h2>Đối chiếu chi nhánh</h2><table><thead><tr><th>Chi nhánh</th><th>Đơn chờ nhận</th><th>Thực thu hôm nay</th></tr></thead><tbody><tr><td>Konni Main</td><td>1</td><td>{money(4300000)}</td></tr></tbody></table></section></>:<section className="card"><div className="row"><h2>Danh sách</h2><input aria-label="Lọc danh sách" placeholder="Tìm trong danh sách…" value={query} onChange={e=>setQuery(e.target.value)}/></div><table><thead><tr><th>{page}</th><th>Trạng thái</th><th>Chi tiết</th></tr></thead><tbody>{records[page].filter(r=>r.join(' ').toLocaleLowerCase('vi').includes(query.trim().toLocaleLowerCase('vi'))).map(r=><tr key={r[0]}>{r.map(c=><td key={c}>{c}</td>)}</tr>)}</tbody></table>{!records[page].some(r=>r.join(' ').toLowerCase().includes(query.trim().toLowerCase()))&&<p>Không tìm thấy kết quả.</p>}</section>}</main></div></div>;
}
