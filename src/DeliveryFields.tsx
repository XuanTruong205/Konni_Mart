import {CheckCircle,MapPin,Truck} from '@phosphor-icons/react';
import {deliveryDate} from './services/delivery';
import type useDelivery from './useDelivery';

export default function DeliveryFields({delivery:d,online,address}:{delivery:ReturnType<typeof useDelivery>;online:boolean;address:string}){
  if(d.mode==='legacy')return null;
  if(d.mode==='unsupported')return <p className="error" role="alert">Cửa hàng vừa cập nhật dịch vụ giao hàng. Vui lòng liên hệ cửa hàng hoặc thử lại sau; thông tin đã nhập vẫn được giữ.</p>;
  const candidate=d.candidate;
  const time=(value:string)=>new Date(value).toLocaleTimeString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh',hour:'2-digit',minute:'2-digit'});
  return <section className="delivery-planner" aria-label="Lựa chọn giao hàng">
    <div className="delivery-planner-heading"><Truck size={24}/><div><h3>Giao đến đúng nơi, đúng giờ</h3><p>Kiểm tra địa chỉ, chọn giờ rồi xem phí giao từ cửa hàng.</p></div></div>
    {d.error&&<div role="alert" className="error">{d.error} <button type="button" disabled={!online||d.busy} onClick={d.retry}>Tải lại lựa chọn giao hàng</button></div>}
    <label htmlFor="delivery-v1-area">Khu vực giao hàng</label><select id="delivery-v1-area" name="area" value={d.areaId} disabled={d.areasLoading||d.busy||!online} onChange={e=>d.setArea(e.target.value)}><option value="">{d.areasLoading?'Đang tải khu vực…':'Chọn khu vực được phục vụ'}</option>{d.areas.map(a=><option key={a.id} value={a.id}>{a.name}</option>)}</select>
    {!d.areasLoading&&!d.areas.length&&!d.error&&<p role="status">Hiện chưa có khu vực giao hàng đang mở.</p>}
    <div className="delivery-address-review"><MapPin size={20}/><div><strong>Kiểm tra địa chỉ nhận hàng</strong><p>Địa chỉ được gửi tới cửa hàng để kiểm tra phạm vi giao. Bạn vẫn có thể nhập thủ công, không cần cấp quyền vị trí.</p><button type="button" className="text-button" disabled={!online||d.busy||!d.areaId||address.trim().length<10} onClick={()=>d.verify()}>{d.busy?'Đang kiểm tra địa chỉ…':'Kiểm tra địa chỉ'}</button></div></div>
    {candidate?.status==='ambiguous'&&<div className="delivery-candidates" role="group" aria-label="Chọn địa chỉ phù hợp"><strong>Bạn muốn nhận ở địa chỉ nào?</strong>{candidate.candidates.map(c=><button type="button" key={c.id} disabled={d.busy||!online} onClick={()=>d.verify(c.id)}>{c.label}</button>)}<p>Không có địa chỉ đúng? Sửa ô địa chỉ nhận hàng ở trên rồi kiểm tra lại.</p></div>}
    {candidate?.status==='unsupported'&&<p className="error" role="alert">{candidate.message} Vui lòng sửa địa chỉ hoặc chọn khu vực khác.</p>}
    {candidate?.status==='verified'&&!d.verified&&!d.expired&&<div className="delivery-candidates"><strong>Địa chỉ cửa hàng tìm thấy</strong><p>{candidate.address}</p><button type="button" className="primary-button" disabled={!online} onClick={d.accept}>Sử dụng địa chỉ này</button></div>}
    {d.expired&&<p className="error" role="alert">Xác minh địa chỉ đã hết hạn. Kiểm tra lại để tiếp tục; thông tin người nhận vẫn được giữ.</p>}
    {d.verified&&<><p className="delivery-verified"><CheckCircle size={18}/><span>Đã xác minh: <strong>{d.verified.address}</strong></span></p><label htmlFor="delivery-date">Ngày giao hàng</label><input id="delivery-date" type="date" min={deliveryDate()} value={d.date} disabled={!online} onChange={e=>d.setDate(e.target.value)}/><label htmlFor="delivery-slot">Khung giờ giao hàng</label><select id="delivery-slot" value={d.selection?.slotId||''} disabled={!online||d.slotsLoading} onChange={e=>d.setSlot(e.target.value)}><option value="">{d.slotsLoading?'Đang kiểm tra khung giờ…':'Chọn khung giờ'}</option>{d.slots.filter(s=>deliveryDate(new Date(s.startsAt))===d.date).map(s=>{const unavailable=!s.available||Date.parse(s.cutoffAt)<=d.now||Date.parse(s.startsAt)<=d.now;return <option key={s.id} value={s.id} disabled={unavailable}>{time(s.startsAt)} – {time(s.endsAt)}{unavailable?' · Không còn nhận đơn':''}</option>;})}</select>{!d.slotsLoading&&!d.slots.length&&<p role="status">Chưa có khung giờ cho ngày này. Chọn ngày khác hoặc tải lại lựa chọn giao hàng.</p>}{d.slotId&&!d.selection&&!d.slotsLoading&&<p className="error" role="alert">Khung giờ không còn nhận đơn. Vui lòng chọn lại.</p>}</>}
    <p className="delivery-planner-note">Khung giờ chỉ được giữ khi đặt đơn thành công. Đổi địa chỉ hoặc khu vực sẽ cần kiểm tra lại.</p>
  </section>;
}
