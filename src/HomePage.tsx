import {ArrowRight,ArrowUpRight,Leaf,Truck,ShieldCheck,Phone} from '@phosphor-icons/react';
import {Image,ProductCard,SectionTitle,money} from './components';
import {readContent,promoLabel,promoTerms} from './storefront-content';
import type useShop from './useShop';
import type {Product} from './types';
import './cms.css';
export default function HomePage({shop:s}:{shop:ReturnType<typeof useShop>}){
  const c=readContent(s.catalog);const offer=c.promotions[0];const banners=c.banners.filter(b=>b.active);const hero=banners.find(b=>b.id==='hero-main')||banners[0];const others=banners.filter(b=>b!==hero);
  const target=(value:string)=>{const p=value.startsWith('product:')?s.products.find(p=>p.id===value.slice(8)):null;if(p){s.setSelected(p);return;}if(value==='sale'){s.browse('all',true);return;}s.browse(s.catalog?.categories.some(cat=>cat.id===value)?value:'all');};
  const cards=(products:Product[])=><div className="product-grid">{products.map(p=><ProductCard key={p.id} product={p} quantity={s.quantity(p.id)} favorite={s.favorites.includes(p.id)} onFavorite={()=>s.toggleFavorite(p.id)} onOpen={()=>s.setSelected(p)} onQuantity={n=>s.changeQuantity(p,n)}/>)}</div>;
  const shipping=s.delivery.mode==='legacy'?c.freeShipThreshold===0?'Miễn phí giao hàng':`Miễn phí giao đơn từ ${money(c.freeShipThreshold)}`:'Xem phí giao trước khi đặt hàng';
  return <>{[...c.blocks].filter(b=>b.visible).sort((a,b)=>a.order-b.order).map(block=>{
    switch(block.id){
      case 'hero':return <section className={`hero-grid cms-hero${!others.length&&!offer?' cms-hero-single':''}`} key={block.id}><div className="hero-main">{hero&&<Image eager src={hero.image} alt={hero.title}/>}<div className="hero-content"><span className="hero-eyebrow"><span/>{c.heroEyebrow}</span><h1>{c.heroTitle}</h1><p>{c.heroSubtitle}</p><button className="primary-button light" onClick={()=>target(hero?.target||'all')}>Đi chợ ngay <ArrowUpRight size={19}/></button><span className="hero-note"><Truck size={17}/>{shipping}</span></div></div>{(others.length>0||offer)&&<div className="hero-side">{others.map(b=><div className="side-promo" key={b.id}><div><span className="eyebrow">KONNI MART</span><h2>{b.title}</h2><button className="text-button" onClick={()=>target(b.target)}>Khám phá ngay <ArrowRight size={17}/></button></div><Image src={b.image} alt={b.title}/></div>)}{offer&&<div className="coupon-banner"><span className="coupon-stamp cms-coupon-value">{promoLabel(offer)}</span><div><span>ƯU ĐÃI TỪ CỬA HÀNG</span><h3>{offer.title}</h3><p>{promoTerms(offer)}</p><button onClick={()=>s.saveCoupon(offer.code)}>Lưu mã ưu đãi <ArrowRight size={15}/></button></div></div>}</div>}</section>;
      case 'benefits':return <section key={block.id} className="benefits" aria-label="Cam kết cửa hàng">{[{icon:Leaf,title:'Tươi ngon mỗi ngày',text:'Chọn lọc từ nguồn chất lượng'},{icon:Truck,title:'Giao đến tận nhà',text:shipping},{icon:ShieldCheck,title:'An tâm mua sắm',text:'Thanh toán khi nhận hàng'},{icon:Phone,title:'Luôn sẵn sàng hỗ trợ',text:s.catalog?.delivery?.supportPhone||'Chăm chút từng đơn hàng'}].map(({icon:Icon,title,text})=><div key={title}><Icon size={30} weight="light"/><span><strong>{title}</strong><small>{text}</small></span></div>)}</section>;
      case 'categories':return <section key={block.id} className="section categories-section"><SectionTitle label="BẾP NHÀ CẦN GÌ?" title="Đi chợ theo danh mục" action={()=>s.browse()}/><div className="category-grid">{s.catalog?.categories.map(cat=><button className="category-card" key={cat.id} onClick={()=>s.browse(cat.id)}><div className={`category-photo ${cat.id}`}><Image src={cat.image} alt={cat.name}/><span><ArrowUpRight size={20}/></span></div><h3>{cat.name}</h3><p>{cat.subtitle}</p></button>)}</div></section>;
      case 'sale':return <section key={block.id} className="section sale-section"><SectionTitle label="GIÁ TỐT, CHỌN NGAY" title="Tươi ngon đang ưu đãi" action={()=>s.browse('all',true)}/>{cards(s.products.filter(p=>p.originalPrice>p.price).slice(0,4))}</section>;
      case 'featured':return <section key={block.id} className="section cms-featured"><SectionTitle label="THÊM VÀO GIỎ HÔM NAY" title="Gợi ý cho bếp nhà" action={()=>s.browse()}/>{cards(c.featuredProductIds.flatMap(id=>{const p=s.products.find(p=>p.id===id);return p?[p]:[];}))}</section>;
      default:return null;
    }
  })}</>;
}
