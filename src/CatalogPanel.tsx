import React, { useState, useEffect } from 'react';

interface Product { id:string; name:string; stock:number; price_vnd:number }
interface Catalog { products:Product[]; branch:{name:string} }

export function CatalogPanel({branch}:{branch:string}) {
  const [data,setData] = useState<Catalog>();
  const [error,setError] = useState(false);
  const [revision,setRevision] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    const refresh = () => setRevision(v => v + 1);
    fetch('/api/v1/catalog?branch_id='+encodeURIComponent(branch),{signal:controller.signal,cache:'no-store'})
      .then(async response => {
        if (!response.ok) throw new Error();
        const result = await response.json();
        if (!Array.isArray(result.products) || !result.branch?.name) throw new Error();
        if (!controller.signal.aborted) {setData(result);setError(false);}
      }).catch(() => {if (!controller.signal.aborted) setError(true);});
    window.addEventListener('focus',refresh);
    return () => {controller.abort();window.removeEventListener('focus',refresh);};
  },[revision,branch]);
  return <section className="card"><div className="row"><h2>{data?.branch.name || 'Danh mục sản phẩm'}</h2>
    <button onClick={()=>setRevision(v=>v+1)}>Làm mới</button></div>
    {error && <p role="alert">Chưa cập nhật được danh mục.</p>}
    {!data && !error && <p>Đang tải danh mục…</p>}
    {data && (data.products.length ? <div className="table-scroll"><table><thead><tr><th>Sản phẩm</th><th>Giá bán</th><th>Có thể bán</th></tr></thead>
    <tbody>{data.products.map(p=><tr key={p.id}><td>{p.name}</td><td>{Number(p.price_vnd).toLocaleString('vi-VN')} ₫</td><td>{p.stock}</td></tr>)}</tbody></table></div> : <p>Chi nhánh chưa có sản phẩm đang bán.</p>)}</section>;
}
