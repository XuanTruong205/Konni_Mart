import { formatAdminCell } from './admin-format';
import React,{useEffect,useState} from 'react';

const labels:Record<string,string>={id:'Mã',order_id:'Đơn hàng',subject:'Nội dung',category:'Loại yêu cầu',priority:'Ưu tiên',status:'Trạng thái',actor_label:'Nhân viên',action:'Thao tác',target_type:'Đối tượng',created_at:'Thời gian',batch_code:'Lô',product_id:'Sản phẩm',remaining_qty:'Còn lại',expires_at:'Hạn dùng'};
export function OverviewRows({title,path,token,branch,open}:{title:string;path:string;token:string;branch:string;open:()=>void}) {
  const [rows,setRows]=useState<Record<string,unknown>[]>();
  const [error,setError]=useState(false);
  const [revision,setRevision]=useState(0);
  useEffect(()=>{
    const controller=new AbortController();
    setRows(undefined);setError(false);
    fetch('/api/v1/admin/'+path+'?branch_id='+encodeURIComponent(branch),{headers:{Authorization:'Bearer '+token},signal:controller.signal})
      .then(async response=>{if(!response.ok)throw new Error();const data=await response.json();if(!Array.isArray(data.items))throw new Error();if(!controller.signal.aborted)setRows(data.items.slice(0,4));})
      .catch(()=>{if(!controller.signal.aborted)setError(true);});
    return ()=>controller.abort();
  },[path,branch,token,revision]);
  return <section className="card"><div className="row"><h2>{title}</h2><button onClick={open}>Xem danh sách</button></div>
    {error?<p role="alert">Chưa tải được dữ liệu hoặc bạn chưa có quyền xem. <button onClick={()=>setRevision(v=>v+1)}>Thử lại</button></p>:!rows?<p>Đang tải…</p>:!rows.length?<div className="overview-empty">Chưa có bản ghi trong chi nhánh này.</div>:<div className="table-scroll"><table><thead><tr>{Object.keys(rows[0]).map(k=><th key={k}>{labels[k]??k}</th>)}</tr></thead><tbody>{rows.map((row,i)=><tr key={i}>{Object.entries(row).map(([k,v])=><td key={k}>{formatAdminCell(k,v)}</td>)}</tr>)}</tbody></table></div>}
  </section>;
}
