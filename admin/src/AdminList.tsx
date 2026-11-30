import React,{useEffect,useState} from 'react';

const paths:Record<string,string>={'Đơn hàng':'orders','Giao vận':'shipments','Khuyến mại':'promotions','Hỗ trợ & đổi trả':'tickets','Đối soát COD':'reconciliations','Nội dung Mini App':'cms','Nhân viên & quyền':'staff'};
const labels:Record<string,string>={id:'Mã',order_status:'Đơn hàng',fulfillment_status:'Soạn & giao',payment_status:'Thanh toán',order_id:'Mã đơn',shipment_type:'Loại chuyến',cod_expected_vnd:'COD dự kiến',code:'Mã',title:'Tên',promo_type:'Loại ưu đãi',category:'Loại',priority:'Ưu tiên',status:'Trạng thái',expected_total_vnd:'Phải nộp',handed_over_total_vnd:'Đã nộp',variance_vnd:'Chênh lệch',title_note:'Tiêu đề',published_at:'Ngày xuất bản',full_name:'Họ tên',role:'Vai trò'};

export function StaffLogin({onLogin}:{onLogin:(token:string)=>void}) {
  const [message,setMessage]=useState(''),[busy,setBusy]=useState(false);
  return <main><form className="card login" onSubmit={async e=>{
    e.preventDefault();
    const fields=new FormData(e.currentTarget);
    setBusy(true);setMessage('');
    try {
      const response=await fetch('/api/v1/admin/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(Object.fromEntries(fields))});
      if(!response.ok) throw new Error(response.status===401?'Email hoặc mật khẩu chưa đúng.':'Không thể kết nối máy chủ.');
      const data=await response.json();
      if(typeof data.token!=='string') throw new Error('Phiên đăng nhập không hợp lệ.');
      onLogin(data.token);
    } catch(error){setMessage(error instanceof Error?error.message:'Đăng nhập thất bại.');}
    finally{setBusy(false);}
  }}><div className="login-brand"><img src="/konni-mart-logo.jpg" width="44" height="44" alt=""/><h1>Quản trị Konni Mart</h1></div><label>Email nhân viên<input name="email" type="email" autoComplete="username" required/></label><label>Mật khẩu<input name="password" type="password" autoComplete="current-password" required/></label><button disabled={busy}>Đăng nhập</button>{message&&<p role="alert">{message}</p>}</form></main>;
}

export function AdminList({page,token,branch,onExpired}:{page:string;token:string;branch:string;onExpired:()=>void}) {
  const [offset,setOffset]=useState(0),[reload,setReload]=useState(0);
  const [result,setResult]=useState<{items:Record<string,string|number|null>[];nextOffset:number|null}>();
  const [error,setError]=useState('');
  useEffect(()=>{
    const controller=new AbortController();
    setResult(undefined);setError('');
    async function load(){
      try{
        const res=await fetch('/api/v1/admin/'+paths[page]+'?branch_id='+encodeURIComponent(branch)+'&offset='+offset,{headers:{Authorization:'Bearer '+token},signal:controller.signal});
        if(res.status===401){onExpired();return;}
        if(!res.ok)throw new Error(res.status===403?'Bạn chưa có quyền xem mục này tại chi nhánh đã chọn.':'Không tải được danh sách.');
        const data=await res.json();
        if(!controller.signal.aborted)setResult(data);
      }catch(e){if(!controller.signal.aborted)setError(e instanceof Error?e.message:'Không tải được.');}
    }
    void load();return ()=>controller.abort();
  },[page,branch,token,offset,reload,onExpired]);
  return <section className="card"><div className="row"><h2>Danh sách</h2><button onClick={()=>setReload(v=>v+1)}>Làm mới</button></div>
    {error?<p role="alert">{error}</p>:!result?<p>Đang tải…</p>:!result.items.length?<p>Chưa có bản ghi.</p>:<table><thead><tr>{Object.keys(result.items[0]).map(k=><th key={k}>{labels[k]||k}</th>)}</tr></thead><tbody>{result.items.map((row,i)=><tr key={i}>{Object.entries(row).map(([k,v])=><td key={k}>{v??'—'}</td>)}</tr>)}</tbody></table>}
    <div className="row">{offset>0&&<button onClick={()=>setOffset(offset-50)}>Trang trước</button>}{result?.nextOffset!=null&&<button onClick={()=>setOffset(result.nextOffset!)}>Trang sau</button>}</div></section>;
}

