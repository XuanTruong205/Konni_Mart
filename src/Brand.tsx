import logoUrl from './assets/konni-mart-logo.jpg';
export default function Brand() {
  return <><img className="brand-logo" src={logoUrl} alt="Logo KONNI MART" width={64} height={64}/><span className="brand-wordmark">KONNI MART<small>THỰC PHẨM & TIÊU DÙNG</small></span></>;
}
