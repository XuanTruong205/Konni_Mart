import { formatAdminCell } from './admin-format';
import React,{useEffect,useState} from 'react';

const paths:Record<string,string>={'Khách hàng':'customers','Lô và hạn sử dụng':'batches','Phiếu kho':'documents','Nhà cung cấp':'suppliers','Giao dịch':'payments','Phiếu hoàn tiền':'refunds','Đánh giá sản phẩm':'reviews','Nhật ký hoạt động':'logs','Đơn hàng':'orders','Giao vận':'shipments','Khuyến mại':'promotions','Hỗ trợ & đổi trả':'tickets','Đối soát COD':'reconciliations','Nội dung Mini App':'cms','Nhân viên & quyền':'staff'};
const labels:Record<string,string>={order_count:'Số đơn',last_order:'Đơn gần nhất',batch_code:'Mã lô',remaining_qty:'Còn lại',expires_at:'Hạn dùng',doc_type:'Loại phiếu',product_id:'Sản phẩm',name:'Tên',payment_terms:'Điều khoản',provider:'Kênh thu',amount_vnd:'Số tiền (₫)',paid_at:'Ngày thu',payout_method:'Cách hoàn',rating:'Số sao',comment:'Nhận xét',actor_label:'Nhân viên',action:'Thao tác',target_type:'Đối tượng',created_at:'Ngày tạo',id:'Mã',order_status:'Đơn hàng',fulfillment_status:'Soạn & giao',payment_status:'Thanh toán',order_id:'Mã đơn',shipment_type:'Loại chuyến',cod_expected_vnd:'COD dự kiến',code:'Mã',title:'Tên',promo_type:'Loại ưu đãi',category:'Loại',priority:'Ưu tiên',status:'Trạng thái',expected_total_vnd:'Phải nộp',handed_over_total_vnd:'Đã nộp',variance_vnd:'Chênh lệch',title_note:'Tiêu đề',published_at:'Ngày xuất bản',full_name:'Họ tên',role:'Vai trò'};

type ListRow = Record<string, string | number | null>;
type ListPage = { items: ListRow[]; nextOffset: number | null };

export function AdminList({
  page, token, branch, onExpired, canClaimOrders = false,
}: {
  page: string;
  token: string;
  branch: string;
  onExpired: () => void;
  canClaimOrders?: boolean;
}) {
  const [offset, setOffset] = useState(0);
  const [reload, setReload] = useState(0);
  const [result, setResult] = useState<ListPage>();
  const [error, setError] = useState('');
  const [claiming, setClaiming] = useState<string>();
  const [claimError, setClaimError] = useState('');
  const orders = paths[page] === 'orders';

  useEffect(() => {
    const controller = new AbortController();
    let fetching = false;
    setResult(undefined);
    setError('');
    async function load(background = false) {
      if (fetching || controller.signal.aborted || (background && document.hidden)) return;
      fetching = true;
      try {
        const params = new URLSearchParams({ branch_id: branch, offset: String(offset) });
        const res = await fetch('/api/v1/admin/' + paths[page] + '?' + params, {
          headers: { Authorization: 'Bearer ' + token },
          signal: controller.signal,
        });
        if (controller.signal.aborted) return;
        if (res.status === 401) {
          onExpired();
          return;
        }
        if (!res.ok) throw new Error(res.status === 403
          ? 'Bạn chưa có quyền xem mục này tại chi nhánh đã chọn.'
          : 'Không tải được danh sách.');
        const data = await res.json();
        if (!controller.signal.aborted) {
          setResult(data);
          setError('');
        }
      } catch (cause) {
        if (!controller.signal.aborted && !background) {
          setError(cause instanceof Error ? cause.message : 'Không tải được danh sách.');
        }
      } finally {
        fetching = false;
      }
    }
    void load();
    const refresh = () => void load(true);
    const watchOrders = orders && offset === 0;
    const timer = watchOrders ? window.setInterval(refresh, 15000) : undefined;
    if (watchOrders) document.addEventListener('visibilitychange', refresh);
    return () => {
      controller.abort();
      window.clearInterval(timer);
      if (watchOrders) document.removeEventListener('visibilitychange', refresh);
    };
  }, [page, branch, token, offset, reload, orders, onExpired]);

  async function claim(row: ListRow) {
    const id = String(row.id);
    if (claiming || !canClaimOrders || row.order_status !== 'pending') return;
    setClaiming(id);
    setClaimError('');
    try {
      const response = await fetch('/api/v1/admin/orders/' + encodeURIComponent(id) + '/claim', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ branch_id: branch, expectedVersion: row.version }),
      });
      if (response.status === 401) {
        onExpired();
        return;
      }
      const data = await response.json();
      const current: ListRow | undefined = response.ok ? data : data.error?.details?.current;
      if (current) setResult(previous => previous ? {
        ...previous,
        items: previous.items.map(item => item.id === id ? { ...item, ...current } : item),
      } : previous);
      if (!response.ok) setClaimError(data.error?.message || 'Chưa tiếp nhận được đơn.');
    } catch {
      setClaimError('Chưa xác nhận được kết quả. Hãy làm mới danh sách.');
    } finally {
      setClaiming(undefined);
    }
  }

  const showActions = orders && canClaimOrders;
  const columns = Object.keys(result?.items[0] ?? {}).filter(key => key !== 'version');
  return <section className="card">
    <div className="row"><h2>Danh sách</h2><button onClick={() => setReload(v => v + 1)}>Làm mới</button></div>
    {claimError && <p role="alert">{claimError}</p>}
    {error ? <p role="alert">{error}</p> : !result ? <p>Đang tải…</p> :
      !result.items.length ? <p>Chưa có bản ghi.</p> :
      <div className="table-scroll">
        <table>
          <thead><tr>
            {columns.map(key => <th key={key} scope="col">{labels[key] || key}</th>)}
            {showActions && <th scope="col">Thao tác</th>}
          </tr></thead>
          <tbody>{result.items.map((row, index) => <tr key={orders ? String(row.id) : index}>
            {columns.map(key => <td key={key}>{formatAdminCell(key, row[key])}</td>)}
            {showActions && <td>
              {row.order_status === 'pending' && typeof row.version === 'number' &&
                <button disabled={claiming !== undefined} onClick={() => claim(row)}>
                  {claiming === String(row.id) ? 'Đang nhận đơn…' : 'Nhận đơn'}
                </button>}
            </td>}
          </tr>)}</tbody>
        </table>
      </div>}
    <div className="row">
      {offset > 0 && <button onClick={() => setOffset(offset - 50)}>Trang trước</button>}
      {result?.nextOffset != null && <button onClick={() => setOffset(result.nextOffset!)}>Trang sau</button>}
    </div>
  </section>;
}
