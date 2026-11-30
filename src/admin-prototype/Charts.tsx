import { useState } from 'react';
export function RevenueChart({days=30,compact=false}:{days?:number;compact?:boolean}){
 const [point,setPoint]=useState<number|null>(null);
 const data=Array.from({length:days===7?7:15},(_,i)=>Math.round(3+Math.sin(i*1.6)*1.5+i*.43));
 const x=(i:number)=>48+i*(680/(data.length-1));const y=(n:number)=>208-n*14;
 const path=data.map((n,i)=>`${i?'L':'M'}${x(i)},${y(n)}`).join(' ');
 return <div className="ap-chart" onMouseLeave={()=>setPoint(null)}><svg viewBox="0 0 760 260" role="img" aria-label={`Biểu đồ đường giá trị đơn hoàn tất ${days} ngày, dữ liệu minh họa`}>
 <defs><linearGradient id="ap-fill" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#c8102e" stopOpacity=".14"/><stop offset="100%" stopColor="#c8102e" stopOpacity="0"/></linearGradient></defs>
 {[0,4,8,12].map(n=><g key={n}><line x1="48" x2="728" y1={y(n)} y2={y(n)} stroke="#eee8eb"/><text x="0" y={y(n)+4} fill="#94878c" fontSize="11">{n} tr</text></g>)}
 <path d={`${path} L728,208 L48,208Z`} fill="url(#ap-fill)"/>
 <path d={data.map((n,i)=>`${i?'L':'M'}${x(i)},${y(n*.77+Math.sin(i)*.8)}`).join(' ')} fill="none" stroke="#d4c9ce" strokeWidth="2" strokeDasharray="5 5"/>
 <path d={path} fill="none" stroke="#c8102e" strokeWidth="3" strokeLinejoin="round" strokeLinecap="round"/>
 {data.map((n,i)=><g key={i} onMouseEnter={()=>setPoint(i)} onClick={()=>setPoint(i)}><circle cx={x(i)} cy={y(n)} r="16" fill="transparent"/>{(i===point||i===data.length-1)&&<circle cx={x(i)} cy={y(n)} r="5" fill="#c8102e" stroke="white" strokeWidth="3"/>}</g>)}
 {[0,Math.floor(data.length/3),Math.floor(data.length*2/3),data.length-1].map((i,j)=><text key={i} x={x(i)} y="244" textAnchor={j===0?'start':j===3?'end':'middle'} fill="#94878c" fontSize="11">{Math.round(1+i*(days-1)/(data.length-1))}/11</text>)}
 {point!==null&&<g transform={`translate(${Math.min(x(point),594)},${Math.max(8,y(data[point])-53)})`}><rect width="130" height="40" rx="7" fill="#32232a"/><text x="12" y="17" fill="white" fontSize="10">Ngày {Math.round(1+point*(days-1)/(data.length-1))}/11</text><text x="12" y="31" fill="white" fontSize="12">{data[point]}.000.000đ</text></g>}
 </svg>{!compact&&<div className="ap-chart-legend"><span><i/>Kỳ đang chọn</span><span><i className="old"/>Kỳ trước</span><small>Đơn hoàn tất · Chưa phải tiền đã thu</small></div>}</div>;
}
export function Bars({values=[72,56,43,31,20],labels=['Rau củ','Trái cây','Sữa & trứng','Hải sản','Bánh mì']}:{values?:number[];labels?:string[]}){return <div className="ap-bars">{labels.map((l,i)=><div key={l}><span>{l}</span><div><b style={{width:`${values[i]}%`}}/></div><strong>{values[i]}%</strong></div>)}</div>;}
