import { useState } from 'react';
import { ArrowRight, MapPin } from '@phosphor-icons/react';
export default function DeliveryArea({areas,area,onSelect,online,onRetry,failed,scheduled=false}:{areas:string[];area:string;onSelect:(v:string)=>void;online:boolean;onRetry:()=>void;failed:boolean;scheduled?:boolean}){
 const [search,setSearch]=useState('');
 const norm=(v:string)=>v.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/đ/g,'d');
 const matches=areas.filter(v=>norm(v).includes(norm(search)));
 return <div className="storefront-delivery-picker"><p>Chọn khu vực trước khi đi chợ. Địa chỉ người nhận sẽ được nhập khi đặt hàng.</p>
 {!online&&<p className="error" role="alert">Bạn đang ngoại tuyến. Kết nối lại để kiểm tra khu vực phục vụ.</p>}
 {failed?<div className="error" role="alert"><p>Chưa kiểm tra được danh sách khu vực mới nhất.</p><button disabled={!online} onClick={onRetry}>Thử tải lại khu vực</button></div>:areas.length? <><label htmlFor="area-search">Tìm khu vực<input id="area-search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="Nhập tên khu vực"/></label><div className="storefront-area-options">{matches.map(v=><button key={v} disabled={!online} aria-pressed={area===v} onClick={()=>onSelect(v)}><MapPin size={18}/><span>{v}</span><ArrowRight size={17}/></button>)}</div>{!matches.length&&<p role="status">Chưa tìm thấy khu vực phù hợp. Thử tên khác; nếu địa chỉ của bạn không nằm trong danh sách, vui lòng liên hệ cửa hàng trước khi đặt.</p>}<small>Chọn khu vực không tự xác minh vị trí của địa chỉ. Vui lòng nhập đúng địa chỉ thuộc khu vực đã chọn.</small></>:<p className="delivery-disclaimer">Cửa hàng chưa công bố danh sách khu vực giao trên ứng dụng. Bạn vẫn có thể nhập địa chỉ khi đặt; cửa hàng sẽ xác nhận phạm vi và thời gian giao trước khi giao hàng.</p>}
 <p className="storefront-order-explainer">{scheduled?'Kiểm tra địa chỉ và chọn khung giờ ở bước nhận hàng để xem phí giao theo khu vực từ máy chủ.':'Phí giao và ưu đãi được máy chủ tính trong giỏ. Hiện chưa có báo giá riêng theo khu vực hoặc lịch giao theo khung giờ.'}</p></div>;
}
