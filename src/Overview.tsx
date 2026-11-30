import { OverviewRows } from './OverviewRows';
import './overview.css';
import React,{useEffect,useState} from 'react';

interface Snapshot {
  daily:{date:string;value:number}[];
  previous:number[]; orders:number; recent:{id:string;order_status:string;agreed_payable_vnd:number}[]; top:{product_id:string;name:string;qty:number}[];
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
  const previous=snapshot?.previous??[];
  const last=previous.reduce((a,b)=>a+b,0);
  const peak=Math.max(1,...daily.map(d=>d.value),...previous);
  const money=(value:number)=>value.toLocaleString('vi-VN')+' ₫';
  const points=(values:number[])=>values.map((v,i)=>(12+i*596/(values.length-1))+','+(150-132*v/peak)).join(' ');
  const states:Record<string,string>={pending:'Chờ xác nhận',confirmed:'Đã nhận',completed:'Hoàn thành',cancelled:'Đã hủy',cancel_requested:'Yêu cầu hủy'};
  const tasks=[['Đơn quá 10 phút',snapshot?.overdue,'Đơn hàng'],['Chờ khách xác nhận',snapshot?.waiting,'Đơn hàng'],['Đổi trả chờ duyệt',snapshot?.approvals,'Hỗ trợ & đổi trả'],['Sản phẩm sắp hết',snapshot?.low,'Sản phẩm & kho']] as const;
  function exportReport(){
    const csv='\uFEFFNgày,Thực thu (VND),Kỳ trước (VND)\r\n'+daily.map((d,i)=>[d.date,d.value,previous[i]].join(',')).join('\r\n');
    const url=URL.createObjectURL(new Blob([csv],{type:'text/csv;charset=utf-8'}));
    const link=document.createElement('a');link.href=url;link.download='thuc-thu-'+daily[0].date+'.csv';link.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
  }
  return <div className="business retail-overview">
    <div className="report-tools"><span>Hiệu quả bán hàng và vận hành chi nhánh</span><select aria-label="Kỳ báo cáo" value={days} onChange={e=>setDays(+e.target.value)}><option value={7}>7 ngày qua</option><option value={30}>30 ngày qua</option></select><button disabled={!snapshot||!!error} onClick={exportReport}>Xuất báo cáo CSV</button></div>
    {error&&<p role="alert">{error}</p>}
    <div className="overview-section-title"><h2>Việc cần xử lý</h2><p>Các mục cần kiểm tra và hoàn tất trong ca</p></div>
    <div className="tasks">{tasks.map(([label,count,dest])=><button key={label} onClick={()=>open(dest)}><div><strong>{label}</strong><small>{count===undefined?'Đang tải dữ liệu':count+' mục cần kiểm tra'}</small></div><span>↗</span></button>)}</div>
    <div className="scoreboard">{[
      ['Thực thu trong kỳ',total===undefined?'—':money(total),'Giao dịch thu tiền thành công','Đối soát COD'],
      ['Đơn hàng trong kỳ',snapshot?.orders??'—','Đơn được tạo trong kỳ báo cáo','Đơn hàng'],
      ['Đơn đang giao',snapshot?.delivering??'—','Tại thời điểm cập nhật','Giao vận'],
      ['Đơn chờ nhận',snapshot?.pending??'—','Chờ cửa hàng tiếp nhận','Đơn hàng'],
      ['Đơn đang soạn',snapshot?.picking??'—','Đang chuẩn bị hàng','Đơn hàng'],
      ['Đổi trả chờ duyệt',snapshot?.approvals??'—','Cần người có quyền phê duyệt','Hỗ trợ & đổi trả']
    ].map(([label,value,note,dest])=><section className="card score" key={label}><span>{label}</span><strong>{value}</strong><div className="score-footer"><small>{note}</small><button onClick={()=>open(String(dest))}>Xem chi tiết ↗</button></div></section>)}</div>    <div className="columns"><section className="card chart"><h2>Thực thu theo thời gian</h2><div className="legend"><span>● Kỳ này</span><span>┄ Kỳ trước</span></div>
    {daily.length>0?<><svg viewBox="0 0 620 164" role="img" aria-label="So sánh thực thu từng ngày với kỳ trước"><path d="M12 18H608 M12 84H608 M12 150H608" stroke="#e1e4ea" strokeDasharray="3 5"/><polyline points={points(previous)} fill="none" stroke="#818da0" strokeDasharray="6 4" strokeWidth="2"/><polyline points={points(daily.map(d=>d.value))} fill="none" stroke="#b5092d" strokeWidth="3"/>{daily.map((d,i)=><circle key={d.date} cx={12+i*596/(daily.length-1)} cy={150-132*d.value/peak} r="3" fill="#b5092d"><title>{d.date} · {money(d.value)}</title></circle>)}</svg><div className="row"><small>{daily[0].date}</small><small>{daily[daily.length-1].date}</small></div>{total===0&&<p>Chưa ghi nhận giao dịch thu tiền trong kỳ.</p>}</>:<p>{error?'Không có số liệu để hiển thị.':'Đang tải…'}</p>}</section>
    <section className="card"><h2>Việc cần xử lý</h2>{tasks.map(([label,count,dest])=><button className="queue" key={label} onClick={()=>open(dest)}>{label}<b>{count??'—'}　›</b></button>)}</section></div>
    <section className="card"><div className="row"><h2>Đối chiếu chi nhánh đang xem</h2><span>{days} ngày gần nhất</span></div>
      <div className="table-scroll"><table><thead><tr><th>Chi nhánh</th><th>Đơn tạo trong kỳ</th><th>Thực thu</th></tr></thead><tbody><tr><td>{branch}</td><td>{snapshot?.orders??'—'}</td><td>{total===undefined?'—':money(total)}</td></tr></tbody></table></div>
    </section>    <div className="columns"><section className="card"><div className="row"><h2>Đơn hàng gần đây</h2><button onClick={()=>open('Đơn hàng')}>Xem đơn hàng ↗</button></div>
    {snapshot?.recent.length?<table><thead><tr><th>Mã đơn</th><th>Giá trị đặt</th><th>Trạng thái</th></tr></thead><tbody>{snapshot.recent.map(r=><tr key={r.id}><td>{r.id}</td><td>{money(r.agreed_payable_vnd)}</td><td>{states[r.order_status]??r.order_status}</td></tr>)}</tbody></table>:<p>{snapshot?'Chi nhánh chưa có đơn hàng.':'Chưa tải được danh sách.'}</p>}</section>
    <section className="card"><h2>Sản phẩm bán chạy</h2>{snapshot?.top.length?<ol>{snapshot.top.map(p=><li key={p.product_id}>{p.name} · <strong>{p.qty}</strong></li>)}</ol>:<p>{snapshot?'Chưa có sản phẩm từ đơn hoàn thành trong kỳ.':'Chưa tải được xếp hạng.'}</p>}</section></div>
    <div className="columns">
      <OverviewRows title="Lô hàng và hạn sử dụng" path="batches" token={token} branch={branch} open={()=>open('Lô và hạn sử dụng')}/>
      <OverviewRows title="Chăm sóc khách hàng" path="tickets" token={token} branch={branch} open={()=>open('Hỗ trợ & đổi trả')}/>
    </div>
    <OverviewRows title="Hoạt động gần đây" path="logs" token={token} branch={branch} open={()=>open('Nhật ký hoạt động')}/>
    <footer className="overview-footer"><span>KONNI MART · Tổng quan vận hành</span><span>Tự cập nhật chỉ số mỗi 15 giây</span></footer>  </div>;
}


