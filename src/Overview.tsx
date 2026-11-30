import React,{useEffect,useState} from 'react';

interface Snapshot {
  daily:{date:string;value:number}[];
  pending:number; picking:number; delivering:number; low:number;
  approvals:number; overdue:number; waiting:number;
}
export function Overview({token,branch,open}:{token:string;branch:string;open:(name:string)=>void}) {
  const [days,setDays]=useState(7);
  const [snapshot,setSnapshot]=useState<Snapshot>();
  const [error,setError]=useState('');
  useEffect(()=>{
    const controller=new AbortController();
    let timer:number;
    setSnapshot(undefined);
    setError('');
    async function update() {
      try {
        const params=new URLSearchParams({branch_id:branch,days:String(days)});
        const res=await fetch('/api/v1/admin/overview?'+params,{headers:{Authorization:'Bearer '+token},signal:controller.signal});
        if(!res.ok) throw new Error(res.status===403?'Bạn chưa có quyền xem tổng quan chi nhánh.':'Chưa tải được số liệu.');
        const data=await res.json();
        if(!controller.signal.aborted){setSnapshot(data);setError('');}
      } catch(e) {
        if(!controller.signal.aborted)setError(e instanceof Error?e.message:'Lỗi kết nối.');
      } finally {
        if(!controller.signal.aborted)timer=window.setTimeout(update,15000);
      }
    }
    void update();
    return ()=>{controller.abort();window.clearTimeout(timer);};
  },[token,branch,days]);
  const daily=snapshot?.daily??[];
  const total=snapshot?daily.reduce((a,b)=>a+b.value,0):undefined;
  const max=Math.max(1,...daily.map(d=>d.value));
  const tasks=[
    ['Đơn quá 10 phút',snapshot?.overdue,'Đơn hàng'],['Chờ khách xác nhận',snapshot?.waiting,'Đơn hàng'],
    ['Đổi trả chờ duyệt',snapshot?.approvals,'Hỗ trợ & đổi trả'],['Sắp hết hàng',snapshot?.low,'Sản phẩm & kho']
  ] as const;
  const metrics=[
    ['Thực thu trong kỳ',total===undefined?undefined:total.toLocaleString('vi-VN')+' ₫','Đối soát COD'],
    ['Đơn chờ nhận',snapshot?.pending,'Đơn hàng'],['Đơn đang soạn',snapshot?.picking,'Đơn hàng'],
    ['Đơn đang giao',snapshot?.delivering,'Giao vận'],['Sản phẩm sắp hết',snapshot?.low,'Sản phẩm & kho'],
    ['Đổi trả chờ duyệt',snapshot?.approvals,'Hỗ trợ & đổi trả']
  ] as const;
  return <>
    <div className="scopebar"><strong>Phạm vi báo cáo</strong><span>{branch}</span><select aria-label="Kỳ báo cáo" value={days} onChange={e=>setDays(+e.target.value)}><option value={7}>7 ngày gần nhất</option><option value={30}>30 ngày gần nhất</option></select></div>
    {error&&<p role="alert">{error}</p>}
    <h2>Việc cần xử lý</h2><div className="tasks">{tasks.map(([label,count,dest])=><button key={label} onClick={()=>open(dest)}><b>{count??'—'}</b>{label}<span>↗</span></button>)}</div>
    <div className="cards">{metrics.map(([label,value,dest])=><button key={label} className="card metric" onClick={()=>open(dest)}><span>{label}</span><b>{value??'—'}</b><small>Xem {dest.toLocaleLowerCase('vi')}　↗</small></button>)}</div>
    <div className="columns"><section className="card chart"><h2>Thực thu theo ngày</h2><p>Giao dịch thu tiền thành công · VND</p>
    {daily.length>0&&<><svg viewBox="0 0 640 160" role="img" aria-label="Thực thu theo ngày"><path d="M10 10H630 M10 75H630 M10 145H630" stroke="#e7dacb" strokeDasharray="4 4" fill="none"/><polyline points={daily.map((d,i)=>(10+620*i/(daily.length-1))+','+(145-130*d.value/max)).join(' ')} fill="none" stroke="#a35420" strokeWidth="3"/></svg><div className="row"><small>{daily[0].date}</small><small>{daily[daily.length-1].date}</small></div></>}</section>
    <section className="card"><h2>Trung tâm tác vụ</h2>{tasks.slice(0,3).map(([label,n,dest])=><button className="queue" key={label} onClick={()=>open(dest)}>{label}<b>{n??'—'}</b></button>)}</section></div>
  </>;
}
